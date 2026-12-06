import AppKit

@MainActor
final class AppCoordinator: NSObject {
    private lazy var status = StatusBarController(target: self)
    override init() {
        super.init()
        _ = status
    }
    @objc func selectRegion() {
        guard PermissionManager.ensurePermission() else { return }
    }
    @objc func stop() {}
    @objc func settings() {}
}
