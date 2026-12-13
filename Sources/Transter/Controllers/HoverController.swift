import AppKit
import TransterCore
import TransterPlatform

@MainActor
final class HoverController {
    var onTranslation: ((String) -> Void)? {
        didSet { monitor.onTranslation = onTranslation }
    }
    var onMessage: ((String?) -> Void)?
    var onStatusChanged: (() -> Void)?

    var windowID: CGWindowID { monitor.tooltip.windowID }
    var isMonitoring: Bool { monitor.isMonitoring }

    private let monitor: HoverMonitor
    private let dictionary = OfflineDictionary()
    private let capturer: ScreenCapturer
    private let cache: TranslationCache
    private let legacyWindow = LanguagePackDownloadWindow()
    private let downloadWindow = LanguagePackDownloadWindow()
    private lazy var apple = AppleTranslator { [legacyWindow] texts, source, target in
        try await legacyWindow.perform(source: source, target: target, texts: texts)
    }
    private var engine: HoverWordEngine?
    private var downloadTask: Task<Void, Never>?
    private var nextDownload = ContinuousClock.now
    private var permissionPoll: Task<Void, Never>?

    init(capturer: ScreenCapturer, cache: TranslationCache, book: WordBook) {
        self.monitor = HoverMonitor(book: book)
        self.capturer = capturer
        self.cache = cache
    }

    func isPermitted(for settings: AppSettings) -> Bool {
        settings.hoverCaptureMode.permitsHover(
            screen: PermissionManager.hasScreenRecordingPermission(),
            accessibility: PermissionManager.hasAccessibilityPermission()
        )
    }

    func applyStyle(_ style: OverlayStyle) {
        monitor.tooltip.style = style
    }

    func releaseCaches(critical: Bool) async {
        monitor.tooltip.releaseCachedViews()
        await engine?.releaseCachedRecognition()
        await dictionary.releaseCaches(critical: critical)
        if critical, engine != nil { await apple.releaseIdleSessions() }
    }

    func rebuildEngine(translator: any Translator) {
        engine = HoverWordEngine(
            capture: capturer,
            ocr: TextRecognizer(),
            translator: translator,
            cache: cache,
            dictionary: dictionary,
            axReader: AccessibilityWordReader()
        )
    }

    func makeTranslator(for settings: AppSettings) -> any Translator {
        guard settings.useLLM else { return apple }
        let llm = LLMTranslator(baseURL: settings.llmBaseURL, model: settings.llmModel)
        return FallbackTranslator(primary: llm, fallback: apple)
    }

    func stop() {
        permissionPoll?.cancel()
        permissionPoll = nil
        monitor.stop()
        legacyWindow.cancel()
        downloadTask?.cancel()
        downloadTask = nil
        downloadWindow.cancel()
    }

    func recheckPermission(
        settings: AppSettings,
        suspended: Bool,
        selecting: Bool,
        excludedWindows: @escaping @MainActor () -> Set<CGWindowID>
    ) {
        let permitted = isPermitted(for: settings)
        let shouldMonitor = !suspended && settings.hoverEnabled && permitted && !selecting && settings.target != "en"
        if shouldMonitor != monitor.isMonitoring {
            configure(settings: settings, suspended: suspended, selecting: selecting, excludedWindows: excludedWindows)
        } else {
            onStatusChanged?()
        }
        updatePermissionPoll(settings: settings, suspended: suspended, selecting: selecting, excludedWindows: excludedWindows)
    }

    func configure(
        settings: AppSettings,
        suspended: Bool,
        selecting: Bool,
        excludedWindows: @escaping @MainActor () -> Set<CGWindowID>
    ) {
        monitor.tooltip.style = settings.style
        updatePermissionPoll(settings: settings, suspended: suspended, selecting: selecting, excludedWindows: excludedWindows)
        monitor.stop()
        legacyWindow.cancel()
        downloadTask?.cancel()
        downloadTask = nil
        downloadWindow.cancel()
        defer { onStatusChanged?() }
        let permitted = isPermitted(for: settings)
        guard !suspended, settings.hoverEnabled, permitted, !selecting, settings.target != "en" else { return }
        if engine == nil { rebuildEngine(translator: makeTranslator(for: settings)) }
        guard let activeEngine = engine else { return }
        monitor.start(settings: settings, invalidate: {
            Task { await activeEngine.invalidateSpatialCache() }
        }) { region, point, granularity in
            let mode = settings.hoverCaptureMode == .hybrid && !PermissionManager.hasScreenRecordingPermission()
                ? .accessibilityOnly : settings.hoverCaptureMode
            return try await activeEngine.lookup(
                region: region,
                cursorInRegion: point,
                excluding: excludedWindows(),
                target: settings.target,
                useDictionary: settings.hoverUseDictionary,
                mode: mode,
                granularity: granularity
            )
        } failure: { [weak self] error in
            self?.handleFailure(error)
        }
    }

    private func updatePermissionPoll(
        settings: AppSettings,
        suspended: Bool,
        selecting: Bool,
        excludedWindows: @escaping @MainActor () -> Set<CGWindowID>
    ) {
        guard !suspended, settings.hoverEnabled, settings.hoverCaptureMode != .ocrOnly,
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
                self.recheckPermission(settings: settings, suspended: suspended, selecting: selecting, excludedWindows: excludedWindows)
            }
        }
    }

    private func handleFailure(_ error: Error) {
        onStatusChanged?()
        onMessage?(error.localizedDescription)
        guard case TranslationFailure.languagePackNotInstalled(let source, let target) = error,
              downloadTask == nil, ContinuousClock.now >= nextDownload else { return }
        downloadTask = Task {
            do {
                _ = try await downloadWindow.perform(source: source, target: target)
                try Task.checkCancellation()
                onMessage?(nil)
            } catch {
                guard !Task.isCancelled else { return }
                onMessage?("语言包未就绪，请稍后再次悬停。")
            }
            nextDownload = ContinuousClock.now.advanced(by: .seconds(60))
            downloadTask = nil
        }
    }
}
