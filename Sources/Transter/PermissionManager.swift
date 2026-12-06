import AppKit

@MainActor
enum PermissionManager {
    static func hasAccessibilityPermission() -> Bool { AXIsProcessTrusted() }
    @discardableResult static func requestAccessibilityPermission() -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }
    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
    static func hasScreenRecordingPermission() -> Bool { CGPreflightScreenCaptureAccess() }
    static func requestScreenRecordingPermission() -> Bool { CGRequestScreenCaptureAccess() }
    static func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    static func ensurePermission() -> Bool {
        if hasScreenRecordingPermission() || requestScreenRecordingPermission() { return true }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "需要屏幕录制权限"
        alert.informativeText = "请在「系统设置 → 隐私与安全性 → 屏幕录制」中启用 Transter，然后退出并重新打开应用。"
        alert.addButton(withTitle: "打开系统设置")
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn { openScreenRecordingSettings() }
        return false
    }
}
