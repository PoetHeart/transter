import AppKit
import TransterCore

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private weak var coordinator: AppCoordinator?
    private let exclusion = NSMenuItem()
    func menuWillOpen(_ menu: NSMenu) {
        coordinator?.recheckHoverPermission()
        let app = NSWorkspace.shared.frontmostApplication
        exclusion.representedObject = app?.bundleIdentifier
        exclusion.isEnabled = app?.bundleIdentifier != nil
        let action = coordinator?.preferences.excludes(app?.bundleIdentifier) == true ? "取消忽略当前应用" : "忽略当前应用"
        exclusion.title = "\(action)（\(app?.localizedName ?? "未知应用")）"
    }
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var hoverItem = NSMenuItem()
    private let permissionHint = NSMenuItem()
    var needsHoverPermission: Bool { !permissionHint.isHidden }

    func update(hoverEnabled: Bool, hoverActive: Bool, regionActive: Bool, subtitlesActive: Bool, permitted: Bool) {
        hoverItem.state = hoverEnabled ? .on : .off
        permissionHint.isHidden = !hoverEnabled || permitted
        stopItem.isEnabled = regionActive
        setSubtitles(active: subtitlesActive)
        item.button?.alphaValue = Self.iconAlpha(hover: permitted && hoverActive, region: regionActive, subtitles: subtitlesActive)
    }

    static func iconAlpha(hover: Bool, region: Bool, subtitles: Bool) -> CGFloat {
        StatusBarAppearance.iconAlpha(hover: hover, region: region, subtitles: subtitles)
    }

    private let subtitleItem = NSMenuItem()
    func setSubtitles(active: Bool) { subtitleItem.title = active ? "停止系统音频字幕" : "开启系统音频字幕" }
    private var stopItem = NSMenuItem()

    private var notice: Task<Void, Never>?
    func showCopyFeedback(_ text: String) {
        notice?.cancel()
        item.button?.title = " " + text
        notice = Task {
            do { try await Task.sleep(for: .seconds(1.2)) } catch { return }
            item.button?.title = ""
        }
    }

    private let feedback = NSMenuItem()
    func message(_ text: String?) {
        feedback.title = text ?? ""
        feedback.isHidden = text == nil
        item.button?.toolTip = text ?? "Transter"
    }

    init(target: AppCoordinator) {
        super.init()
        coordinator = target
        item.button?.image = StatusBarIcon.makeImage()
        let menu = NSMenu()
        menu.autoenablesItems = false
        hoverItem = menu.addItem(withTitle: "悬停翻译英文单词", action: #selector(target.toggleHover), keyEquivalent: "")
        hoverItem.target = target
        hoverItem.keyEquivalent = "h"
        hoverItem.keyEquivalentModifierMask = [.command, .shift]
        menu.addItem(withTitle: "我的单词本…", action: #selector(target.showWordBook), keyEquivalent: "").target = target
        exclusion.action = #selector(target.toggleExclusion(_:))
        exclusion.target = target
        menu.addItem(exclusion)
        menu.delegate = self
        permissionHint.title = "请在设置中授权当前悬停取词方式"
        permissionHint.isEnabled = false
        menu.addItem(permissionHint)
        menu.addItem(.separator())
        let select = menu.addItem(withTitle: "选择区域翻译", action: #selector(target.selectRegion), keyEquivalent: "t")
        select.keyEquivalentModifierMask = [.command, .shift]
        select.target = target
        stopItem = menu.addItem(withTitle: "停止翻译", action: #selector(target.stop), keyEquivalent: "")
        stopItem.target = target
        stopItem.isEnabled = false
        setSubtitles(active: false)
        subtitleItem.target = target
        subtitleItem.action = #selector(target.toggleSubtitles)
        menu.addItem(subtitleItem)
        let copy = menu.addItem(withTitle: "复制最近译文", action: #selector(target.copyRecentTranslation), keyEquivalent: "c")
        copy.keyEquivalentModifierMask = [.command, .shift]
        copy.target = target
        feedback.isEnabled = false
        feedback.isHidden = true
        menu.addItem(feedback)
        menu.addItem(.separator())
        menu.addItem(withTitle: "设置…", action: #selector(target.settings), keyEquivalent: ",").target = target
        menu.addItem(withTitle: "权限检测…", action: #selector(target.checkPermissions), keyEquivalent: "").target = target
        menu.addItem(withTitle: "退出 Transter", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
        menu.addItem(.separator())
        menu.addItem(withTitle: "制作者：evan wei", action: nil, keyEquivalent: "").isEnabled = false
        item.menu = menu
    }
}
