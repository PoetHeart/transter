import AppKit
import TransterCore

@MainActor
final class HoverTooltipPanel {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    var windowID: CGWindowID { CGWindowID(panel.windowNumber) }

    private let label = NSTextField(wrappingLabelWithString: "")
    init() {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.84).cgColor
        label.maximumNumberOfLines = TooltipLayout.maximumLines
        label.lineBreakMode = .byWordWrapping
        view.layer?.cornerRadius = 10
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
        let font = NSFont.systemFont(ofSize: 13)
        let text = NSAttributedString(string: result.word + "  " + result.translation,
                                      attributes: [.font: font, .foregroundColor: NSColor.white])
        label.attributedStringValue = text
        let layout = TooltipLayout(text: text, word: result.wordScreenRect, screen: screen)
        label.preferredMaxLayoutWidth = layout.labelFrame.width
        panel.setFrame(layout.frame, display: true)
        label.frame = layout.labelFrame
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }
}
