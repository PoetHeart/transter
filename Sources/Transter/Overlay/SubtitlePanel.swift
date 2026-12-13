import AppKit
import TransterCore

@MainActor
final class SubtitlePanel {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private let label = NSTextField(wrappingLabelWithString: "")
    var windowID: CGWindowID { CGWindowID(panel.windowNumber) }
    init() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.contentView?.wantsLayer = true
        panel.contentView?.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.82).cgColor
        panel.contentView?.layer?.cornerRadius = 10
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.sharingType = .none
        panel.contentView?.addSubview(label)
    }
    func show(_ entries: [SubtitleEntry]) {
        guard let screen = NSScreen.main?.visibleFrame else { return }
        let text = NSMutableAttributedString()
        func append(_ line: String, color: NSColor) {
            text.append(NSAttributedString(string: (text.length == 0 ? "" : "\n") + line,
                attributes: [.foregroundColor: color, .font: NSFont.systemFont(ofSize: 16)]))
        }
        for row in entries {
            append(row.original, color: row.isFinal ? .white : .lightGray)
            if let translation = row.translation { append(translation, color: .systemYellow) }
        }
        label.attributedStringValue = text
        let width = min(920, screen.width - 48)
        let labelWidth = width - 36
        label.preferredMaxLayoutWidth = labelWidth
        let bounds = CGRect(x: 0, y: 0, width: labelWidth, height: CGFloat.greatestFiniteMagnitude)
        let labelHeight = ceil(label.cell?.cellSize(forBounds: bounds).height ?? 24) + 8
        let height = min(screen.height - 28, labelHeight + 20)
        panel.setFrame(CGRect(x: screen.midX - width / 2, y: screen.minY + 28, width: width, height: height), display: true)
        label.frame = CGRect(x: 18, y: 10, width: labelWidth, height: height - 20)
        panel.orderFrontRegardless()
    }
    func hide() {
        panel.orderOut(nil)
        label.stringValue = ""
    }
}
