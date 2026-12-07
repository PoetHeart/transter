import SwiftUI
import TransterCore

@MainActor
final class AppCoordinator: NSObject, ObservableObject {
    private lazy var status = StatusBarController(target: self)
    private let selector = RegionSelector()
    private let overlay: any OverlayPresenting
    private let hotkey = GlobalHotkeyManager()
    private let languages = LanguagePackDownloadWindow()
    let cache = TranslationCache()
    private lazy var apple = AppleTranslator { [languages] texts, source, target in
        try await languages.perform(source: source, target: target, texts: texts)
    }
    private let capturer = ScreenCapturer()
    private var region: ScreenRegion?
    private var blocks: [TranslatedBlock] = []
    private var worker: Task<Void, Never>?
    private var session = UUID()
    private let hover = HoverMonitor()
    private let hoverLanguages = LanguagePackDownloadWindow()
    private let hoverDownload = LanguagePackDownloadWindow()
    private var downloadTask: Task<Void, Never>?
    private var nextDownload = ContinuousClock.now
    private var selecting = false
    private lazy var hoverApple = AppleTranslator { [hoverLanguages] texts, source, target in
            try await hoverLanguages.perform(source: source, target: target, texts: texts)
        }
    private func selectedTranslator(_ local: AppleTranslator) -> any Translator {
        guard preferences.useLLM else { return local }
        let llm = LLMTranslator(baseURL: preferences.llmBaseURL, model: preferences.llmModel)
        return FallbackTranslator(primary: llm, fallback: local)
    }
    private func makeHoverEngine() -> HoverWordEngine {
        HoverWordEngine(capture: capturer, ocr: TextRecognizer(), translator: selectedTranslator(hoverApple),
                        cache: cache, dictionary: SystemDictionaryLookup(), axReader: AccessibilityWordReader())
    }
    private lazy var hoverEngine = makeHoverEngine()
    private let subtitles = AudioSubtitleSession()
    @objc func toggleSubtitles() {
        guard !sleepState.isSuspended else { return }
        if subtitles.active { subtitles.stop() }
        else if PermissionManager.ensurePermission() { startSubtitles() }
        refreshStatus()
    }
    private func startSubtitles() {
        subtitles.start(settings: preferences, translator: selectedTranslator(apple), cache: cache, translationError: { [weak self] error in
            self?.status.message(error.localizedDescription)
        }) { [weak self] error in
            self?.refreshStatus()
            self?.status.message(error?.localizedDescription)
        }
    }
    private var excludedWindows: Set<CGWindowID> { [overlay.windowID, hover.tooltip.windowID, subtitles.panel.windowID] }
    @Published private(set) var preferences = AppSettings.load()
    private var sleepState = SleepSuspendState()
    private var recentTranslation = RecentTranslation()
    private func remember(_ text: String) {
        recentTranslation.record(text)
    }
    @objc func copyRecentTranslation() {
        status.showCopyFeedback(recentTranslation.copy(to: .general))
    }

    private var settingsWindow: NSWindow?

    init(overlay: any OverlayPresenting = OverlayPanel()) {
        self.overlay = overlay
        super.init()
        observePower()
        hover.onTranslation = { [weak self] in self?.remember($0) }
        subtitles.onTranslation = hover.onTranslation
        configureHover()
        if !hotkey.register(region: { [weak self] in self?.toggle() }, hover: { [weak self] in self?.toggleHover() },
                            copy: { [weak self] in self?.copyRecentTranslation() }) {
            status.message("部分快捷键注册失败，请使用菜单。")
        }
    }
    private func observePower() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self, selector: #selector(workspaceChanged), name: name, object: nil)
        }
        let distributed = DistributedNotificationCenter.default()
        for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
            distributed.addObserver(self, selector: #selector(workspaceChanged), name: Notification.Name(name), object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(powerChanged), name: .NSProcessInfoPowerStateDidChange, object: nil)
    }

    @objc nonisolated private func workspaceChanged(_ notification: Notification) {
        let name = notification.name
        DispatchQueue.main.async { self.handleWorkspaceChange(name) }
    }

    private func handleWorkspaceChange(_ name: Notification.Name) {
        switch name {
        case NSWorkspace.screensDidSleepNotification: suspend(.display)
        case NSWorkspace.willSleepNotification: suspend(.system)
        case NSWorkspace.sessionDidResignActiveNotification: suspend(.session)
        case NSWorkspace.screensDidWakeNotification: resume(.display)
        case NSWorkspace.didWakeNotification: resume(.system)
        case NSWorkspace.sessionDidBecomeActiveNotification: resume(.session)
        case Notification.Name("com.apple.screenIsLocked"): suspend(.lock)
        case Notification.Name("com.apple.screenIsUnlocked"): resume(.lock)
        default: break
        }
    }

    private func suspend(_ reason: SleepSuspendState.Reason) {
        guard sleepState.suspend(reason, activity: .init(region: region, subtitles: subtitles.active)) else { return }
        stop()
        subtitles.stop()
        configureHover()
    }

    private func resume(_ reason: SleepSuspendState.Reason) {
        guard let activity = sleepState.resume(reason) else { return }
        configureHover()
        if let region = activity.region { start(region) }
        if activity.subtitles { startSubtitles() }
        refreshStatus()
    }

    @objc nonisolated private func powerChanged() {
        Task { @MainActor in
            if let region { start(region) }
        }
    }

    func flushCache() async {
        do { try await cache.flush() } catch { NSLog("Transter 缓存保存失败：%@", error.localizedDescription) }
    }
    private func toggle() {
        if selecting || region != nil { stop() } else { selectRegion() }
    }
    @objc func selectRegion() {
        guard !sleepState.isSuspended else { return }
        stop()
        guard PermissionManager.ensurePermission() else { return }
        selecting = true
        hover.stop()
        refreshStatus()
        selector.begin { [weak self] region in
            guard let self else { return }
            if let region { start(region) } else { stop() }
        }
    }
    private func start(_ region: ScreenRegion) {
        stop()
        self.region = region
        refreshStatus()
        overlay.show([], region: region, style: preferences.style)
        let token = session
        let capture = RegionStreamCapture(screenshots: capturer)
        let pipeline = LiveRegionPipeline(capture: capture, ocr: TextRecognizer(), translator: selectedTranslator(apple),
                                          language: LanguageDetector(), cache: cache)
        let interval = PowerPolicy.effectiveInterval(base: preferences.interval, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        worker = Task {
            let excluded = excludedWindows
            await withTaskCancellationHandler {
                await capture.start(region: region, excluding: excluded, interval: interval)
                await pipeline.run(region: region, excluding: excluded, target: preferences.target, interval: interval) { [weak self] result in
                    guard let self, token == session else { return }
                    blocks = result
                    remember(result.map(\.translatedText).joined(separator: "\n"))
                    status.message(nil)
                    overlay.show(result, region: region, style: preferences.style)
                } failure: { [weak self] error in
                    guard let self, token == session else { return }
                    refreshStatus()
                    status.message(error.localizedDescription)
                    if case TranslationFailure.languagePackNotInstalled(let source, let target) = error {
                        do { _ = try await languages.perform(source: source, target: target) }
                        catch { if token == session { status.message("语言包未就绪，请重新选区后重试。") } }
                    }
                }
            } onCancel: {
                Task { await capture.stop() }
            }
            await capture.stop()
        }
    }
    @objc func stop() {
        session = UUID()
        worker?.cancel()
        worker = nil
        languages.cancel()
        selector.cancel()
        if selecting {
            selecting = false
            configureHover()
        }
        region = nil
        blocks = []
        overlay.hide()
        refreshStatus()
        status.message(nil)
    }
    private lazy var permissionWindow = PermissionCheckWindow { [weak self] in self?.recheckHoverPermission() }
    @objc func checkPermissions() { permissionWindow.show() }

    @objc func settings() {
        if settingsWindow == nil {
            let view = SettingsView(coordinator: self)
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Transter 设置"
            window.styleMask = [.titled, .closable, .resizable]
            window.acceptsMouseMovedEvents = true
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
    @objc func toggleExclusion(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        var new = preferences
        if new.excludes(id) { new.hoverExcludedBundleIDs.removeAll { $0.caseInsensitiveCompare(id) == .orderedSame } }
        else { new.hoverExcludedBundleIDs.append(id) }
        apply(new)
    }
    @objc func toggleHover() {
        var new = preferences
        new.hoverEnabled.toggle()
        if new.hoverEnabled && !hoverPermitted {
            if preferences.hoverCaptureMode == .accessibilityOnly {
                _ = PermissionManager.requestAccessibilityPermission()
            } else { _ = PermissionManager.ensurePermission() }
        }
        apply(new)
    }

    private var hoverPermitted: Bool {
        preferences.hoverCaptureMode.permitsHover(screen: PermissionManager.hasScreenRecordingPermission(),
                                                  accessibility: PermissionManager.hasAccessibilityPermission())
    }
    private var permissionPoll: Task<Void, Never>?

    func recheckHoverPermission() {
        let permitted = hoverPermitted
        let shouldMonitor = !sleepState.isSuspended && preferences.hoverEnabled && permitted && !selecting && preferences.target != "en"
        if shouldMonitor != hover.isMonitoring { configureHover() }
        else { refreshStatus(permitted: permitted) }
        updatePermissionPoll()
    }

    private func updatePermissionPoll() {
        guard !sleepState.isSuspended, preferences.hoverEnabled, preferences.hoverCaptureMode != .ocrOnly,
              !PermissionManager.hasAccessibilityPermission() else {
            permissionPoll?.cancel()
            permissionPoll = nil
            return
        }
        guard permissionPoll == nil else { return }
        permissionPoll = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                guard let self else { return }
                self.recheckHoverPermission()
            }
        }
    }

    private func configureHover() {
        hover.tooltip.style = preferences.style
        updatePermissionPoll()
        hover.stop()
        hoverLanguages.cancel()
        downloadTask?.cancel()
        downloadTask = nil
        hoverDownload.cancel()
        let permitted = hoverPermitted
        defer { refreshStatus(permitted: permitted) }
        guard !sleepState.isSuspended, preferences.hoverEnabled, permitted, !selecting, preferences.target != "en" else { return }
        hover.start(settings: preferences, invalidate: { [hoverEngine] in
            Task { await hoverEngine.invalidateSpatialCache() }
        }) { [weak self] region, point, granularity in
            guard let self else { return nil }
            return try await hoverEngine.lookup(region: region, cursorInRegion: point, excluding: excludedWindows,
                                                target: preferences.target, useDictionary: preferences.hoverUseDictionary,
                                                mode: preferences.hoverCaptureMode == .hybrid && !PermissionManager.hasScreenRecordingPermission()
                                                    ? .accessibilityOnly : preferences.hoverCaptureMode, granularity: granularity)
        } failure: { [weak self] error in self?.hoverFailed(error) }
    }

    private func refreshStatus(permitted: Bool? = nil) {
        status.update(hoverEnabled: preferences.hoverEnabled, hoverActive: hover.isMonitoring,
                      regionActive: selecting || region != nil, subtitlesActive: subtitles.active, permitted: permitted ?? hoverPermitted)
    }

    private func hoverFailed(_ error: Error) {
        refreshStatus()
        status.message(error.localizedDescription)
        guard case TranslationFailure.languagePackNotInstalled(let source, let target) = error,
              downloadTask == nil, ContinuousClock.now >= nextDownload else { return }
        downloadTask = Task {
            do {
                _ = try await hoverDownload.perform(source: source, target: target)
                try Task.checkCancellation()
                status.message(nil)
            } catch {
                guard !Task.isCancelled else { return }
                status.message("语言包未就绪，请稍后再次悬停。")
            }
            nextDownload = ContinuousClock.now.advanced(by: .seconds(60))
            downloadTask = nil
        }
    }

    func apply(_ new: AppSettings) {
        let engineChanged = preferences.useLLM != new.useLLM || preferences.llmBaseURL != new.llmBaseURL || preferences.llmModel != new.llmModel
        let restartAudio = engineChanged || preferences.target != new.target || preferences.audioLanguage != new.audioLanguage
        let restart = engineChanged || preferences.target != new.target || preferences.interval != new.interval
        let hoverChanged = engineChanged || preferences.hoverEnabled != new.hoverEnabled || preferences.hoverDelay != new.hoverDelay ||
            preferences.hoverUseDictionary != new.hoverUseDictionary || preferences.hoverCaptureMode != new.hoverCaptureMode || preferences.hoverExcludedBundleIDs != new.hoverExcludedBundleIDs || preferences.hoverRequireOptionKey != new.hoverRequireOptionKey || preferences.target != new.target
        hover.tooltip.style = new.style
        preferences = new
        new.save()
        if engineChanged { hoverEngine = makeHoverEngine() }
        if subtitles.active && restartAudio { startSubtitles() }
        if hoverChanged || status.needsHoverPermission { configureHover() }
        guard let region else { return }
        if restart { start(region) }
        else { overlay.show(blocks, region: region, style: new.style) }
    }
}
