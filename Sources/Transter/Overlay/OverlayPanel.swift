import SwiftUI
import TransterCore
import TransterPlatform

@MainActor
final class OverlayPanel: OverlayPresenting {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    var windowID: CGWindowID { CGWindowID(panel.windowNumber) }
    private let host = NSHostingController(rootView: OverlayView(blocks: [], style: OverlayStyle(), width: 1, minimumHeight: 0))

    init() {
        host.sizingOptions = []
        panel.contentViewController = host
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.sharingType = .none
    }

    func show(_ blocks: [TranslatedBlock], region: ScreenRegion, style: OverlayStyle) {
        let rect = region.appKitRect
        let screen = NSScreen.screens.first { $0.frame.contains(CGPoint(x: rect.midX, y: rect.midY)) }?.visibleFrame ?? rect
        let isCard = style.mode == .panel
        let width = isCard ? OverlayLayout.cardWidth(region: rect, screen: screen) : min(rect.width, screen.width)
        host.rootView = OverlayView(blocks: blocks, style: style, width: width, minimumHeight: isCard ? 0 : min(rect.height, screen.height))
        let measured = host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        let frame = isCard ? OverlayLayout.cardFrame(region: rect, screen: screen, measuredHeight: measured.height)
                           : OverlayLayout.overlayFrame(region: rect, screen: screen, measuredHeight: measured.height)
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
        host.rootView = OverlayView(blocks: [], style: OverlayStyle(), width: 1, minimumHeight: 0)
    }
}
