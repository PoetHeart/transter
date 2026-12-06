import AppKit

@MainActor
final class AppCoordinator: NSObject {
    private lazy var status = StatusBarController(target: self)
    override init() {
        super.init()
        _ = status
    }
    @objc func selectRegion() {}
    @objc func stop() {}
    @objc func settings() {}
}
