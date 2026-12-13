import AppKit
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
