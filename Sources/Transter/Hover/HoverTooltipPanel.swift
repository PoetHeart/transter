import AppKit
import TransterCore
import TransterPlatform

@MainActor
final class HoverTooltipPanel {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    var windowID: CGWindowID { CGWindowID(panel.windowNumber) }

    private let label = NSTextField(wrappingLabelWithString: "")
    private var displayed: (HoverWordResult, CGRect)?
    var style = OverlayStyle() {
        didSet {
            if style != oldValue, let (result, screen) = displayed { show(result, in: screen) }
        }
    }

    init() {
        let view = NSView()
        view.wantsLayer = true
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
        displayed = (result, screen)
        panel.contentView?.layer?.backgroundColor = NSColor.black.withAlphaComponent(style.opacity).cgColor
        let text = TooltipTextFormatter.attributedText(word: result.word, translation: result.translation, style: style)
        label.attributedStringValue = text
        label.maximumNumberOfLines = result.granularity == .line ? 0 : TooltipLayout.maximumLines
        let layout = TooltipLayout(text: text, word: result.wordScreenRect, screen: screen, maximumLines: label.maximumNumberOfLines)
        label.preferredMaxLayoutWidth = layout.labelFrame.width
        panel.setFrame(layout.frame, display: true)
        label.frame = layout.labelFrame
        if !panel.isVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.09
                panel.animator().alphaValue = 1
            }
        }
    }

    func hide() {
        displayed = nil
        panel.orderOut(nil)
    }
}
