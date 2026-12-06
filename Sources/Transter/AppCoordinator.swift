import SwiftUI
import TransterCore

@MainActor
final class AppCoordinator: NSObject {
    private lazy var status = StatusBarController(target: self)
    private let selector = RegionSelector()
    private let overlay: any OverlayPresenting
    private let hotkey = GlobalHotkeyManager()
    private let languages = LanguagePackDownloadWindow()
    private let cache = TranslationCache()
    private var region: ScreenRegion?
    private var blocks: [TranslatedBlock] = []
    private var worker: Task<Void, Never>?
    private var session = UUID()
    private var preferences = AppSettings.load()
    private var settingsWindow: NSWindow?

    init(overlay: any OverlayPresenting = OverlayPanel()) {
        self.overlay = overlay
        super.init()
        _ = status
        if !hotkey.register(action: { [weak self] in self?.toggle() }) {
            status.message("快捷键已被占用，请使用菜单选区。")
        }
    }
    private func toggle() {
        if status.stopItem.isEnabled { stop() } else { selectRegion() }
    }
    @objc func selectRegion() {
        stop()
        guard PermissionManager.ensurePermission() else { return }
        status.stopItem.isEnabled = true
        selector.begin { [weak self] region in
            guard let self else { return }
            if let region { start(region) } else { stop() }
        }
    }
    private func start(_ region: ScreenRegion) {
        stop()
        self.region = region
        status.stopItem.isEnabled = true
        overlay.show([], region: region, style: preferences.style)
        let token = session
        let translator = AppleTranslator { [languages] texts, source, target in
            try await languages.perform(source: source, target: target, texts: texts)
        }
        let pipeline = LiveRegionPipeline(capture: ScreenCapturer(), ocr: TextRecognizer(), translator: translator,
                                          language: LanguageDetector(), cache: cache)
        worker = Task {
            await pipeline.run(region: region, excluding: [overlay.windowID], target: preferences.target, interval: preferences.interval) { [weak self] result in
                guard let self, token == session else { return }
                blocks = result
                status.message(nil)
                overlay.show(result, region: region, style: preferences.style)
            } failure: { [weak self] error in
                guard let self, token == session else { return }
                status.message(error.localizedDescription)
                if case TranslationFailure.languagePackNotInstalled(let source, let target) = error {
                    do { _ = try await languages.perform(source: source, target: target) }
                    catch { if token == session { status.message("语言包未就绪，请重新选区后重试。") } }
                }
            }
        }
    }
    @objc func stop() {
        session = UUID()
        worker?.cancel()
        worker = nil
        languages.cancel()
        selector.cancel()
        region = nil
        blocks = []
        overlay.hide()
        status.stopItem.isEnabled = false
        status.message(nil)
    }
    @objc func settings() {
        if settingsWindow == nil {
            let view = SettingsView(values: preferences) { [weak self] new in self?.apply(new) }
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Transter 设置"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
    private func apply(_ new: AppSettings) {
        let restart = preferences.target != new.target || preferences.interval != new.interval
        preferences = new
        new.save()
        guard let region else { return }
        if restart { start(region) }
        else { overlay.show(blocks, region: region, style: new.style) }
    }
}
