import SwiftUI
import TransterCore

public struct WordCardLayout {
    public let width: CGFloat
    public let maximumHeight: CGFloat
    private let word: CGRect
    private let screen: CGRect

    public init(word: CGRect, screen: CGRect, stage: HoverCardStage, fontSize: CGFloat) {
        self.word = word
        self.screen = screen
        let ideal: CGFloat = stage == .compact ? 324 : 436
        width = min(max(1, screen.width - 16), ideal + max(0, fontSize - 16) * 6)
        let room = max(screen.maxY - word.maxY, word.minY - screen.minY) - 12
        let limit: CGFloat = stage == .pinned ? 660 : 516
        maximumHeight = max(1, min(screen.height - 12, limit, max(240, room)))
    }

    /// All dimensions here are in global AppKit points (bottom-left origin).
    public func frame(measuredHeight: CGFloat) -> CGRect {
        let height = min(ceil(measuredHeight), maximumHeight)
        let x = max(screen.minX, min(word.midX - width / 2, screen.maxX - width))
        let above = word.maxY + 8
        let y = above + height <= screen.maxY ? above : word.minY - height - 8
        return CGRect(x: x, y: max(screen.minY, min(y, screen.maxY - height)), width: width, height: height)
    }
}

/// Reuse one host. Cache only an unconstrained height so a different display
/// or available space can still apply its own scrolling limit.
@MainActor
package final class WordCardHost<Content: View, Key: Equatable>: NSHostingView<Content?> {
    private var measurement: (key: Key, height: CGFloat)?

    package override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    package func resetMeasurement() { measurement = nil }

    package func display(key: Key?, maximumHeight: CGFloat, content: (CGFloat?) -> Content) -> CGFloat {
        if let key, let measurement, measurement.key == key {
            rootView = content(measurement.height > maximumHeight ? maximumHeight : nil)
            return measurement.height
        }
        // Without intrinsic sizing, a reused NSHostingView reports zero fitting height.
        if sizingOptions != [.intrinsicContentSize] { sizingOptions = [.intrinsicContentSize] }
        rootView = content(nil)
        let ideal = fittingSize.height
        if let key { measurement = (key, ideal) }
        if ideal > maximumHeight { rootView = content(maximumHeight) }
        return ideal
    }
}
