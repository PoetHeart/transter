import SwiftUI
import TransterCore

@MainActor
final class PermissionCheckWindow: NSObject, NSWindowDelegate, ObservableObject {
    @Published private(set) var snapshot: PermissionSnapshot
    private let readSnapshot: @MainActor () -> PermissionSnapshot
    private let permissionsChanged: () -> Void
    private var window: NSWindow?
    private var poll: Task<Void, Never>?

    init(readSnapshot: @escaping @MainActor () -> PermissionSnapshot = PermissionManager.snapshot,
         permissionsChanged: @escaping () -> Void) {
        self.readSnapshot = readSnapshot
        self.snapshot = readSnapshot()
        self.permissionsChanged = permissionsChanged
    }

    func show() {
        refresh()
        if window == nil {
            let view = PermissionCheckView(checker: self)
            let panel = NSWindow(contentViewController: NSHostingController(rootView: view))
            panel.title = "权限检测"
            panel.styleMask = [.titled, .closable]
            panel.isReleasedWhenClosed = false
            panel.delegate = self
            panel.center()
            window = panel
            poll = Task { [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(2)) } catch { return }
                    self?.refresh()
                }
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func refresh() {
        let latest = readSnapshot()
        if latest != snapshot {
            snapshot = latest
            permissionsChanged()
        }
    }

    func windowWillClose(_ notification: Notification) {
        poll?.cancel()
        poll = nil
        window = nil
    }
}

private struct PermissionCheckView: View {
    @ObservedObject var checker: PermissionCheckWindow

    var body: some View {
        VStack(alignment: .trailing, spacing: 16) {
            ForEach(CheckedPermission.allCases, id: \.self) { permission in
                let state = checker.snapshot[permission]
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(permission.rawValue).font(.headline)
                            Text(state.rawValue)
                                .font(.caption)
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background((state == .authorized ? Color.green : .secondary).opacity(0.16),
                                            in: Capsule())
                        }
                        Text(permission.purpose).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(state == .authorized || (permission == .speech && state == .unauthorized)
                           ? "打开系统设置" : "申请授权") {
                        Task {
                            await PermissionManager.performAction(for: permission)
                            checker.refresh()
                        }
                    }
                }
                Divider()
            }
            Button("重新检测") { checker.refresh() }
        }
        .padding(22)
        .frame(width: 490)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            checker.refresh()
        }
    }
}
