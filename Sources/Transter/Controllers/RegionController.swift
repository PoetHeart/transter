import AppKit
import TransterCore
import TransterPlatform

@MainActor
final class RegionController {
    var onTranslation: ((String) -> Void)?
    var onMessage: ((String?) -> Void)?
    var onStatusChanged: (() -> Void)?
    var onSelectionEnded: (() -> Void)?

    var windowID: CGWindowID { overlay.windowID }
    private(set) var currentRegion: ScreenRegion?
    private(set) var isSelecting = false
    var isActive: Bool { isSelecting || currentRegion != nil }

    private let selector = RegionSelector()
    private let overlay: any OverlayPresenting
    private let capturer: ScreenCapturer
    private let cache: TranslationCache
    private let languages: LanguagePackDownloadWindow
    private var blocks: [TranslatedBlock] = []
    private var worker: Task<Void, Never>?
    private var session = UUID()

    init(
        overlay: any OverlayPresenting,
        capturer: ScreenCapturer,
        cache: TranslationCache,
        languages: LanguagePackDownloadWindow
    ) {
        self.overlay = overlay
        self.capturer = capturer
        self.cache = cache
        self.languages = languages
    }

    func beginSelection(
        settings: AppSettings,
        translator: @escaping @MainActor () -> (any Translator)?,
        excludedWindows: @escaping @MainActor () -> Set<CGWindowID>
    ) {
        stop()
        guard PermissionManager.ensurePermission() else { return }
        isSelecting = true
        onStatusChanged?()
        selector.begin { [weak self] selected in
            guard let self else { return }
            if let selected, let translator = translator() {
                start(region: selected, settings: settings, translator: translator, excludedWindows: excludedWindows())
            } else {
                stop()
            }
        }
    }

    func start(
        region: ScreenRegion,
        settings: AppSettings,
        translator: any Translator,
        excludedWindows: Set<CGWindowID>
    ) {
        stop()
        currentRegion = region
        onStatusChanged?()
        overlay.show([], region: region, style: settings.style)
        let token = session
        let capture = RegionStreamCapture(screenshots: capturer)
        let pipeline = LiveRegionPipeline(
            capture: capture,
            ocr: TextRecognizer(),
            translator: translator,
            language: LanguageDetector(),
            cache: cache
        )
        let interval = PowerPolicy.effectiveInterval(
            base: settings.interval,
            lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled
        )
        worker = Task {
            await withTaskCancellationHandler {
                await capture.start(region: region, excluding: excludedWindows, interval: interval)
                await pipeline.run(region: region, excluding: excludedWindows, target: settings.target, interval: interval) { [weak self] result in
                    guard let self, token == session else { return }
                    blocks = result
                    onTranslation?(result.map(\.translatedText).joined(separator: "\n"))
                    onMessage?(nil)
                    overlay.show(result, region: region, style: settings.style)
                } failure: { [weak self] error in
                    guard let self, token == session else { return }
                    onStatusChanged?()
                    onMessage?(error.localizedDescription)
                    if case TranslationFailure.languagePackNotInstalled(let source, let target) = error {
                        do { _ = try await languages.perform(source: source, target: target) }
                        catch { if token == session { onMessage?("语言包未就绪，请重新选区后重试。") } }
                    }
                }
            } onCancel: {
                Task { await capture.stop() }
            }
            await capture.stop()
        }
    }

    func updateStyle(_ style: OverlayStyle) {
        guard let currentRegion else { return }
        overlay.show(blocks, region: currentRegion, style: style)
    }

    func stop() {
        session = UUID()
        worker?.cancel()
        worker = nil
        languages.cancel()
        selector.cancel()
        let wasSelecting = isSelecting
        isSelecting = false
        currentRegion = nil
        blocks = []
        overlay.hide()
        if wasSelecting { onSelectionEnded?() }
        onStatusChanged?()
        onMessage?(nil)
    }
}
