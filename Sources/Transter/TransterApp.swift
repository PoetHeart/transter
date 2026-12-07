import AppKit

@main
@MainActor
enum TransterApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var coordinator: AppCoordinator?
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task { await coordinator?.flushCache(); sender.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }
    func applicationDidBecomeActive(_ notification: Notification) { coordinator?.recheckHoverPermission() }
    func applicationDidFinishLaunching(_ notification: Notification) {
        coordinator = AppCoordinator()
    }
}
