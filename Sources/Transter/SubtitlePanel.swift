import AppKit
import TransterCore

@MainActor
final class SubtitlePanel {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private let label = NSTextField(wrappingLabelWithString: "")
    var windowID: CGWindowID { CGWindowID(panel.windowNumber) }
    init() {
        panel.isOpaque = false
        panel.backgroundColor = .black.withAlphaComponent(0.82)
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
        let width = min(740, screen.width - 32)
        let height = min(screen.height / 2, ceil(label.cell?.cellSize(forBounds: CGRect(x: 0,y: 0,width: width-32,height: 10000)).height ?? 24) + 20)
        panel.setFrame(CGRect(x: screen.midX-width/2, y: screen.minY+28, width: width, height: height), display: true)
        label.frame = CGRect(x: 16,y: 10,width: width-32,height: height-20)
        panel.orderFrontRegardless()
    }
    func hide() { panel.orderOut(nil) }
}
