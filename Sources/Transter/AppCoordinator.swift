import AppKit
import TransterCore

@MainActor
final class AppCoordinator: NSObject {
    private let selector = RegionSelector()
    private var region: ScreenRegion?
    private lazy var status = StatusBarController(target: self)
    override init() {
        super.init()
        _ = status
    }
    @objc func selectRegion() {
        guard PermissionManager.ensurePermission() else { return }
        selector.begin { [weak self] in self?.region = $0 }
    }
    @objc func stop() {}
    @objc func settings() {}
}
