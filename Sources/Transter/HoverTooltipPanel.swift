import SwiftUI
import TransterCore

@MainActor
final class HoverTooltipPanel {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    var windowID: CGWindowID { CGWindowID(panel.windowNumber) }

    init() {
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
        let label = Text(verbatim: result.word + "  " + result.translation)
            .font(.system(size: 13)).lineLimit(1).foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(.black.opacity(0.84), in: Capsule())
        let view = NSHostingView(rootView: label)
        let size = view.fittingSize
        let width = min(screen.width, size.width)
        let word = result.wordScreenRect
        let x = min(max(screen.minX, word.midX - width / 2), screen.maxX - width)
        let above = word.maxY + 6
        let y = above + size.height <= screen.maxY ? above : max(screen.minY, word.minY - 6 - size.height)
        panel.contentView = view
        panel.setFrame(CGRect(x: x, y: y, width: width, height: size.height), display: true)
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }
}
