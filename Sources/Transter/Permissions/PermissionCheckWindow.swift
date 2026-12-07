import SwiftUI
import TransterCore
import TransterPlatform

@MainActor
final class PermissionCheckWindow: NSObject, NSWindowDelegate, ObservableObject {
    @Published private(set) var snapshot: PermissionSnapshot
    @Published private(set) var currentRequest: CheckedPermission?
    @Published private(set) var waitingForSettings = false
    private var requestTask: Task<Void, Never>?
    private let tracker: PermissionTracker
    private var window: NSWindow?
    private var poll: Task<Void, Never>?

    init(readSnapshot: @escaping @MainActor () -> PermissionSnapshot = PermissionManager.snapshot,
         permissionsChanged: @escaping @MainActor () -> Void) {
        let tracker = PermissionTracker(readSnapshot: readSnapshot, onChange: permissionsChanged)
        self.tracker = tracker
        self.snapshot = tracker.snapshot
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
        if tracker.refresh() {
            snapshot = tracker.snapshot
        }
    }

    func requestPermissions() {
        guard requestTask == nil else { return }
        // Screen recording comes last because macOS can require an app restart.
        let order: [CheckedPermission] = [.speech, .accessibility, .screen]
        requestTask = Task {
            for permission in order {
                guard !Task.isCancelled else { return }
                refresh()
                guard snapshot[permission] != .authorized else { continue }
                if permission == .speech && snapshot.speech == .restricted { continue }
                let wasPending = snapshot[permission] == .pending
                currentRequest = permission
                await PermissionManager.performAction(for: permission)
                guard !Task.isCancelled else { return }
                refresh()
                // A native speech prompt already collected the user's decision.
                guard !wasPending, snapshot[permission] != .authorized else { continue }
                waitingForSettings = true
                while waitingForSettings && snapshot[permission] != .authorized {
                    do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
                }
                waitingForSettings = false
            }
            currentRequest = nil
            requestTask = nil
        }
    }

    func skipCurrentPermission() { waitingForSettings = false }

    func windowWillClose(_ notification: Notification) {
        requestTask?.cancel()
        requestTask = nil
        currentRequest = nil
        waitingForSettings = false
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
                    .disabled(checker.currentRequest != nil)
                }
                Divider()
            }
            HStack {
                if let permission = checker.currentRequest {
                    Text("请在系统提示或设置中确认「\(permission.rawValue)」")
                        .font(.callout)
                    Spacer()
                    if checker.waitingForSettings {
                        Button("跳过此项") { checker.skipCurrentPermission() }
                    }
                } else {
                    Button("重新检测") { checker.refresh() }
                    Spacer()
                    Button("一键申请权限") { checker.requestPermissions() }
                        .buttonStyle(.borderedProminent)
                        .disabled(CheckedPermission.allCases.allSatisfy {
                            checker.snapshot[$0] == .authorized ||
                                ($0 == .speech && checker.snapshot.speech == .restricted)
                        })
                }
            }
        }
        .padding(22)
        .frame(width: 490)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            checker.refresh()
        }
    }
}
