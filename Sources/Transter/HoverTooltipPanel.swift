import AppKit
import TransterCore

@MainActor
final class HoverTooltipPanel {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    var windowID: CGWindowID { CGWindowID(panel.windowNumber) }

    private let label = NSTextField(labelWithString: "")
    init() {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.84).cgColor
        label.font = .systemFont(ofSize: 13)
        label.textColor = .white
        label.usesSingleLineMode = true
        label.lineBreakMode = .byTruncatingTail
        view.addSubview(label)
        panel.contentView = view
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.sharingType = .none
    }

    func show(_ result: HoverWordResult, in screen: CGRect) {
        label.stringValue = result.word + "  " + result.translation
        let size = label.intrinsicContentSize
        let width = min(screen.width, ceil(size.width) + 20)
        let height = ceil(size.height) + 8
        let word = result.wordScreenRect
        let x = min(max(screen.minX, word.midX - width / 2), screen.maxX - width)
        let above = word.maxY + 6
        let y = above + height <= screen.maxY ? above : max(screen.minY, word.minY - 6 - height)
        panel.contentView?.layer?.cornerRadius = height / 2
        label.frame = CGRect(x: 10, y: 4, width: max(0, width - 20), height: height - 8)
        panel.setFrame(CGRect(x: x, y: y, width: width, height: height), display: true)
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }
}
