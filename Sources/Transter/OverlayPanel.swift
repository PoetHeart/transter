import SwiftUI
import TransterCore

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
    func hide() { panel.orderOut(nil) }
}

private struct BlockLayout: Layout {
    let rects: [CGRect]
    let width: CGFloat

    func makeCache(subviews: Subviews) -> [CGRect] {
        OverlayLayout.blockFrames(rects: rects, width: width) { index in
            subviews[index].sizeThatFits(.unspecified).width
        } heightAtWidth: { index, width in
            subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGRect]) -> CGSize {
        CGSize(width: width, height: cache.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGRect]) {
        for (view, rect) in zip(subviews, cache) {
            view.place(at: CGPoint(x: bounds.minX + rect.minX, y: bounds.minY + rect.minY),
                       anchor: .topLeading, proposal: ProposedViewSize(rect.size))
        }
    }
}

struct OverlayView: View {
    let blocks: [TranslatedBlock]
    let style: OverlayStyle
    let width: CGFloat
    let minimumHeight: CGFloat
    var body: some View {
        Group {
            if style.mode == .overlay {
                BlockLayout(rects: blocks.map(\.rectInRegion), width: width) {
                    ForEach(blocks) { block in
                        Text(verbatim: block.translatedText)
                            .font(.system(size: min(style.fontSize, max(8, block.rectInRegion.height))))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 5).padding(.vertical, 3)
                            .frame(maxWidth: .infinity, minHeight: block.rectInRegion.height, alignment: .leading)
                            .background(.black.opacity(style.opacity), in: RoundedRectangle(cornerRadius: 3))
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(blocks) { block in
                        Text(verbatim: block.translatedText).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .font(.system(size: style.fontSize)).padding(12)
                .frame(width: width, alignment: .leading)
                .background(.black.opacity(style.opacity), in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .frame(minHeight: minimumHeight, alignment: .top)
        .foregroundStyle(.white)
        .overlay { Rectangle().strokeBorder(.white.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 4])) }
    }
}
