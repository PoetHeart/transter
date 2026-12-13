import SwiftUI
import TransterCore
import TransterPlatform

@MainActor
final class AppCoordinator: NSObject, ObservableObject {
    let cache = TranslationCache()
    @Published private(set) var preferences = AppSettings.load()

    private lazy var status = StatusBarController(target: self)
    private let hotkey = GlobalHotkeyManager()
    private let capturer = ScreenCapturer()
    private let languages = LanguagePackDownloadWindow()
    private lazy var apple = AppleTranslator { [languages] texts, source, target in
        try await languages.perform(source: source, target: target, texts: texts)
    }
    private let hoverController: HoverController
    private let regionController: RegionController
    private let subtitleController: SubtitleController
    private var sleepState = SleepSuspendState()
    private let pressure = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
    private var recentTranslation = RecentTranslation()
    private var settingsWindow: NSWindow?
    private let book = WordBook()
    private var bookWindow: NSWindow?
    private lazy var permissionWindow = PermissionCheckWindow { [weak self] in self?.recheckHoverPermission() }

    private var excludedWindows: Set<CGWindowID> {
        [regionController.windowID, hoverController.windowID, subtitleController.windowID]
    }

    init(overlay: any OverlayPresenting = OverlayPanel()) {
        hoverController = HoverController(capturer: capturer, cache: cache, book: book)
        regionController = RegionController(overlay: overlay, capturer: capturer, cache: cache, languages: languages)
        subtitleController = SubtitleController(cache: cache)
        super.init()
        wireControllers()
        observePower()
        configureHover()
        if !hotkey.register(
            region: { [weak self] in self?.toggleRegion() },
            hover: { [weak self] in self?.toggleHover() },
            copy: { [weak self] in self?.copyRecentTranslation() }
        ) {
            status.message("部分快捷键注册失败，请使用菜单。")
        }
    }

    private func wireControllers() {
        let remember: (String) -> Void = { [weak self] in self?.recentTranslation.record($0) }
        let message: (String?) -> Void = { [weak self] in self?.status.message($0) }
        let refresh: () -> Void = { [weak self] in self?.refreshStatus() }

        hoverController.onTranslation = remember
        hoverController.onMessage = message
        hoverController.onStatusChanged = refresh

        regionController.onTranslation = remember
        regionController.onMessage = message
        regionController.onStatusChanged = refresh
        regionController.onSelectionEnded = { [weak self] in self?.configureHover() }

        subtitleController.onTranslation = remember
        subtitleController.onMessage = message
        subtitleController.onStatusChanged = refresh
    }

    private func sharedTranslator() -> any Translator {
        guard preferences.useLLM else { return apple }
        let llm = LLMTranslator(baseURL: preferences.llmBaseURL, model: preferences.llmModel)
        return FallbackTranslator(primary: llm, fallback: apple)
    }

    func flushCache() async {
        do { try await cache.flush() } catch { NSLog("Transter 缓存保存失败：%@", error.localizedDescription) }
    }

    @objc func selectRegion() {
        guard !sleepState.isSuspended else { return }
        hoverController.stop()
        regionController.beginSelection(
            settings: preferences,
            translator: { [weak self] in self?.sharedTranslator() },
            excludedWindows: { [weak self] in self?.excludedWindows ?? [] }
        )
        if !regionController.isSelecting { configureHover() }
    }

    @objc func stop() { regionController.stop() }

    @objc func toggleSubtitles() {
        guard !sleepState.isSuspended else { return }
        subtitleController.toggle(settings: preferences, translator: sharedTranslator())
    }

    @objc func copyRecentTranslation() {
        status.showCopyFeedback(recentTranslation.copy(to: .general))
    }

    @objc func checkPermissions() { permissionWindow.show() }

    @objc func showWordBook() {
        if bookWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: WordBookView(book: book)))
            window.title = "我的单词本"
            window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
            window.sharingType = .none
            window.isReleasedWhenClosed = false
            window.center()
            bookWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        bookWindow?.makeKeyAndOrderFront(nil)
    }

    @objc func settings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(coordinator: self)))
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
        if new.hoverEnabled && !hoverController.isPermitted(for: preferences) {
            if preferences.hoverCaptureMode == .accessibilityOnly { _ = PermissionManager.requestAccessibilityPermission() }
            else { _ = PermissionManager.ensurePermission() }
        }
        apply(new)
    }

    func recheckHoverPermission() {
        hoverController.recheckPermission(
            settings: preferences,
            suspended: sleepState.isSuspended,
            selecting: regionController.isSelecting,
            excludedWindows: { [weak self] in self?.excludedWindows ?? [] }
        )
    }

    func apply(_ new: AppSettings) {
        let engineChanged = preferences.useLLM != new.useLLM || preferences.llmBaseURL != new.llmBaseURL || preferences.llmModel != new.llmModel
        let restartAudio = engineChanged || preferences.target != new.target || preferences.audioLanguage != new.audioLanguage
        let restartRegion = engineChanged || preferences.target != new.target || preferences.interval != new.interval
        let hoverChanged = engineChanged || preferences.hoverEnabled != new.hoverEnabled || preferences.hoverDelay != new.hoverDelay ||
            preferences.hoverUseDictionary != new.hoverUseDictionary || preferences.hoverCaptureMode != new.hoverCaptureMode ||
            preferences.hoverExcludedBundleIDs != new.hoverExcludedBundleIDs || preferences.hoverRequireOptionKey != new.hoverRequireOptionKey ||
            preferences.target != new.target
        hoverController.applyStyle(new.style)
        preferences = new
        new.save()
        if engineChanged { hoverController.rebuildEngine(translator: hoverController.makeTranslator(for: new)) }
        if subtitleController.isActive && restartAudio { subtitleController.start(settings: new, translator: sharedTranslator()) }
        if hoverChanged || status.needsHoverPermission { configureHover() }
        guard let region = regionController.currentRegion else { return }
        if restartRegion {
            regionController.start(region: region, settings: new, translator: sharedTranslator(), excludedWindows: excludedWindows)
        } else {
            regionController.updateStyle(new.style)
        }
    }

    private func toggleRegion() {
        if regionController.isActive { stop() } else { selectRegion() }
    }

    private func configureHover() {
        hoverController.configure(
            settings: preferences,
            suspended: sleepState.isSuspended,
            selecting: regionController.isSelecting,
            excludedWindows: { [weak self] in self?.excludedWindows ?? [] }
        )
    }

    private func refreshStatus() {
        status.update(
            hoverEnabled: preferences.hoverEnabled,
            hoverActive: hoverController.isMonitoring,
            regionActive: regionController.isActive,
            subtitlesActive: subtitleController.isActive,
            permitted: hoverController.isPermitted(for: preferences)
        )
    }

    private func observePower() {
        pressure.setEventHandler { [weak self] in
            guard let self else { return }
            let critical = pressure.data.contains(.critical)
            Task {
                await hoverController.releaseCaches(critical: critical)
                await capturer.releaseCachedFilters()
                if critical { await apple.releaseIdleSessions() }
            }
        }
        pressure.activate()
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
        guard sleepState.suspend(reason, activity: .init(region: regionController.currentRegion, subtitles: subtitleController.isActive)) else { return }
        regionController.stop()
        subtitleController.stop()
        configureHover()
    }

    private func resume(_ reason: SleepSuspendState.Reason) {
        guard let activity = sleepState.resume(reason) else { return }
        configureHover()
        if let region = activity.region {
            regionController.start(region: region, settings: preferences, translator: sharedTranslator(), excludedWindows: excludedWindows)
        }
        if activity.subtitles { subtitleController.start(settings: preferences, translator: sharedTranslator()) }
        refreshStatus()
    }

    @objc nonisolated private func powerChanged() {
        Task { @MainActor in
            if let region = regionController.currentRegion {
                regionController.start(region: region, settings: preferences, translator: sharedTranslator(), excludedWindows: excludedWindows)
            }
        }
    }
}
