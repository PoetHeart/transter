import SwiftUI
import ServiceManagement

@MainActor
final class LaunchAtLoginManager: ObservableObject {
    @Published private(set) var enabled = false
    @Published private(set) var message: String?
    func refresh() {
        let status = SMAppService.mainApp.status
        enabled = status == .enabled || status == .requiresApproval
        message = status == .requiresApproval ? "请在系统设置 → 通用 → 登录项中批准 Transter。" : nil
    }
    func set(_ value: Bool) {
        do {
            if value { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            refresh()
        } catch {
            refresh()
            message = "无法更新登录项：\(error.localizedDescription)"
        }
    }
}
