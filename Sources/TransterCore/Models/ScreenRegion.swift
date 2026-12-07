import CoreGraphics

public struct ScreenRegion: Sendable, Equatable {
    public let appKitRect: CGRect
    public let displayID: CGDirectDisplayID
    public let displayLocalCGRect: CGRect
    public let scaleFactor: CGFloat
    public var pixelSize: CGSize {
        CGSize(width: (appKitRect.width * scaleFactor).rounded(), height: (appKitRect.height * scaleFactor).rounded())
    }
}

public enum CoordinateConverter {
    /// Global AppKit points to display-local top-left points. Subtracting the two
    /// global top-left Y coordinates cancels the primary display height.
    public static func region(selection: CGRect, screen: CGRect, displayID: CGDirectDisplayID, scale: CGFloat) -> ScreenRegion? {
        let rect = screen.intersection(selection.standardized)
        guard rect.width >= 16, rect.height >= 16 else { return nil }
        let local = CGRect(x: rect.minX - screen.minX, y: screen.maxY - rect.maxY, width: rect.width, height: rect.height)
        return ScreenRegion(appKitRect: rect, displayID: displayID, displayLocalCGRect: local, scaleFactor: scale)
    }

    /// Vision normalized bottom-left box to region-local top-left points.
    public static func visionRect(_ box: CGRect, size: CGSize) -> CGRect {
        CGRect(x: box.minX * size.width, y: (1 - box.maxY) * size.height,
               width: box.width * size.width, height: box.height * size.height)
    }
}
