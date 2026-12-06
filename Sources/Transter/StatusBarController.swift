import AppKit

@MainActor
final class StatusBarController {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let stopItem: NSMenuItem

    private let feedback = NSMenuItem()
    func message(_ text: String?) {
        feedback.title = text ?? ""
        feedback.isHidden = text == nil
        item.button?.toolTip = text ?? "Transter"
    }

    init(target: AppCoordinator) {
        item.button?.image = NSImage(systemSymbolName: "character.bubble", accessibilityDescription: "Transter")
        let menu = NSMenu()
        menu.autoenablesItems = false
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
