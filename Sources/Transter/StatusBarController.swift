import AppKit

@MainActor
final class StatusBarController {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let hoverItem: NSMenuItem
    private let permissionHint = NSMenuItem()
    var needsHoverPermission: Bool { !permissionHint.isHidden }

    func update(hoverEnabled: Bool, hoverActive: Bool, regionActive: Bool, permitted: Bool) {
        hoverItem.state = hoverEnabled ? .on : .off
        permissionHint.isHidden = !hoverEnabled || permitted
        stopItem.isEnabled = regionActive
        item.button?.alphaValue = permitted && (hoverActive || regionActive) ? 1.0 : 0.45
    }

    private let stopItem: NSMenuItem

    private let feedback = NSMenuItem()
    func message(_ text: String?) {
        feedback.title = text ?? ""
        feedback.isHidden = text == nil
        item.button?.toolTip = text ?? "Transter"
    }

    init(target: AppCoordinator) {
        item.button?.image = StatusBarIcon.makeImage()
        let menu = NSMenu()
        menu.autoenablesItems = false
        hoverItem = menu.addItem(withTitle: "悬停翻译英文单词", action: #selector(target.toggleHover), keyEquivalent: "")
        hoverItem.target = target
        permissionHint.title = "点击悬停翻译开关以授权屏幕录制"
        permissionHint.isEnabled = false
        menu.addItem(permissionHint)
        menu.addItem(.separator())
        let select = menu.addItem(withTitle: "选择区域翻译", action: #selector(target.selectRegion), keyEquivalent: "t")
        select.keyEquivalentModifierMask = [.command, .shift]
        select.target = target
        stopItem = menu.addItem(withTitle: "停止翻译", action: #selector(target.stop), keyEquivalent: "")
        stopItem.target = target
        stopItem.isEnabled = false
        feedback.isEnabled = false
        feedback.isHidden = true
        menu.addItem(feedback)
        menu.addItem(.separator())
        menu.addItem(withTitle: "设置…", action: #selector(target.settings), keyEquivalent: ",").target = target
        menu.addItem(withTitle: "退出 Transter", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
        item.menu = menu
    }
}
