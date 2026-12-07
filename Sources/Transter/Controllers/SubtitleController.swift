import CoreGraphics
import TransterCore
import TransterPlatform

@MainActor
final class SubtitleController {
    var onTranslation: ((String) -> Void)? {
        didSet { session.onTranslation = onTranslation }
    }
    var onMessage: ((String?) -> Void)?
    var onStatusChanged: (() -> Void)?

    var windowID: CGWindowID { session.panel.windowID }
    var isActive: Bool { session.active }

    private let session = AudioSubtitleSession()
    private let cache: TranslationCache

    init(cache: TranslationCache) {
        self.cache = cache
    }

    func toggle(settings: AppSettings, translator: any Translator) {
        if session.active {
            stop()
        } else if PermissionManager.ensurePermission() {
            start(settings: settings, translator: translator)
        }
        onStatusChanged?()
    }

    func start(settings: AppSettings, translator: any Translator) {
        session.start(
            settings: settings,
            translator: translator,
            cache: cache,
            translationError: { [weak self] error in
                self?.onMessage?(error.localizedDescription)
            },
            ended: { [weak self] error in
                self?.onStatusChanged?()
                self?.onMessage?(error?.localizedDescription)
            }
        )
    }

    func stop() {
        session.stop()
    }
}
