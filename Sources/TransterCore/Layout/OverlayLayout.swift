import CoreGraphics

public enum OverlayLayout {
    public static func cardWidth(region: CGRect, screen: CGRect) -> CGFloat {
        min(max(1, screen.width - 32), max(360, region.width))
    }

    /// All screen and window rectangles use AppKit global bottom-left points.
    public static func cardFrame(region: CGRect, screen: CGRect, measuredHeight: CGFloat) -> CGRect {
        let width = cardWidth(region: region, screen: screen)
        let height = min(max(1, screen.height - 32), ceil(measuredHeight))
        // Reserve the side with the most space left after accommodating the card.
        let candidates: [(space: CGFloat, origin: CGPoint)] = [
            (region.minY - screen.minY - height, CGPoint(x: region.minX, y: region.minY - height)),
            (screen.maxY - region.maxY - height, CGPoint(x: region.minX, y: region.maxY)),
            (screen.maxX - region.maxX - width, CGPoint(x: region.maxX, y: region.maxY - height)),
            (region.minX - screen.minX - width, CGPoint(x: region.minX - width, y: region.maxY - height))
        ]
        let origin = candidates.max { $0.space < $1.space }!.origin
        return CGRect(x: min(max(origin.x, screen.minX), screen.maxX - width),
                      y: min(max(origin.y, screen.minY), screen.maxY - height), width: width, height: height)
    }

    /// Input and output blocks use region-local top-left points, in OCR reading order.
    public static func blockFrames(rects: [CGRect], width: CGFloat,
                                   idealWidth: (Int) -> CGFloat, heightAtWidth: (Int, CGFloat) -> CGFloat) -> [CGRect] {
        var frames: [CGRect] = []
        for (index, rect) in rects.enumerated() {
            let x = min(max(0, rect.minX), max(0, width - 1))
            let w = min(width - x, max(rect.width, 140, ceil(idealWidth(index))))
            var y = rect.minY
            for prior in frames where prior.minX < x + w && prior.maxX > x {
                y = max(y, prior.maxY)
            }
            frames.append(CGRect(x: x, y: y, width: w, height: max(rect.height, ceil(heightAtWidth(index, w)))))
        }
        return frames
    }

    public static func overlayFrame(region: CGRect, screen: CGRect, measuredHeight: CGFloat) -> CGRect {
        let height = min(screen.height, max(region.height, ceil(measuredHeight)))
        let width = min(region.width, screen.width)
        return CGRect(x: min(max(region.minX, screen.minX), screen.maxX - width),
                      y: min(max(region.maxY - height, screen.minY), screen.maxY - height),
                      width: width, height: height)
    }
}
