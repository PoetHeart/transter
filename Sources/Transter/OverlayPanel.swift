import SwiftUI
import TransterCore

@MainActor
final class OverlayPanel: OverlayPresenting {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    var windowID: CGWindowID { CGWindowID(panel.windowNumber) }
    private let state = OverlayState()
    private lazy var view = NSHostingView(rootView: OverlayContent(state: state))
    init() {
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
    func show(_ blocks: [TranslatedBlock], region: ScreenRegion, style: OverlayStyle) {
        let rect = region.appKitRect
        let screen = NSScreen.screens.first { $0.frame.contains(CGPoint(x: rect.midX, y: rect.midY)) }?.visibleFrame ?? rect
        let width = style.mode == .panel ? min(screen.width, max(220, rect.width)) : rect.width
        state.content = OverlayView(blocks: blocks, style: style, width: width)
        var frame = rect
        if style.mode == .panel {
            let height = min(screen.height, view.fittingSize.height)
            let y = rect.minY - height >= screen.minY ? rect.minY - height : min(rect.maxY, screen.maxY - height)
            frame = CGRect(x: min(max(rect.minX, screen.minX), screen.maxX - width), y: y, width: width, height: height)
        }
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
    }
    func hide() {
        panel.orderOut(nil)
        state.content = nil
    }
}
@MainActor
private final class OverlayState: ObservableObject {
    @Published var content: OverlayView?
}
private struct OverlayContent: View {
    @ObservedObject var state: OverlayState
    var body: some View { state.content }
}
private struct OverlayView: View {
    let blocks: [TranslatedBlock]
    let style: OverlayStyle
    let width: CGFloat
    var body: some View {
        Group {
            if style.mode == .overlay {
                ZStack(alignment: .topLeading) {
                    Color.clear
                    ForEach(blocks) { block in
                        let rect = block.rectInRegion
                        Text(verbatim: block.translatedText)
                            .font(.system(size: min(style.fontSize, max(8, rect.height))))
                            .minimumScaleFactor(0.55)
                            .frame(width: rect.width, height: rect.height, alignment: .leading)
                            .background(.black.opacity(style.opacity), in: RoundedRectangle(cornerRadius: 3))
                            .offset(x: rect.minX, y: rect.minY)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(blocks) { Text(verbatim: $0.translatedText) }
                }
                .font(.system(size: style.fontSize)).padding(8)
                .frame(width: width, alignment: .leading)
                .background(.black.opacity(style.opacity), in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .foregroundStyle(.white)
        .overlay { Rectangle().strokeBorder(.white.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 4])) }
    }
}
