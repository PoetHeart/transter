import SwiftUI
import TransterCore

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

package struct OverlayView: View {
    package let blocks: [TranslatedBlock]
    package let style: OverlayStyle
    package let width: CGFloat
    package let minimumHeight: CGFloat

    package init(blocks: [TranslatedBlock], style: OverlayStyle, width: CGFloat, minimumHeight: CGFloat) {
        self.blocks = blocks
        self.style = style
        self.width = width
        self.minimumHeight = minimumHeight
    }

    package var body: some View {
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
