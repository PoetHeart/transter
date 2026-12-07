import AppKit

@MainActor
enum StatusBarIcon {
    static func makeImage() -> NSImage {
        // The original artwork uses an 18 pt square with a top-left origin.
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            defer { context.restoreGState() }
            context.setStrokeColor(gray: 0, alpha: 1)
            context.setLineWidth(1.5)
            context.setLineCap(.round)
            context.setLineJoin(.round)

            func line(_ coordinates: (CGFloat, CGFloat)...) {
                context.addLines(between: coordinates.map { CGPoint(x: $0.0, y: $0.1) })
                context.strokePath()
            }

            line((2.25, 7), (2.25, 2.75), (9.5, 2.75))
            line((3.25, 11), (5.95, 5), (8.65, 11))
            line((4.5, 8.75), (7.4, 8.75))
            line((15.75, 10.75), (15.75, 15.25), (7.75, 15.25))
            line((11.85, 5.5), (11.85, 6.8))
            line((9.5, 7), (14.5, 7))
            context.move(to: CGPoint(x: 13.4, y: 7.1))
            context.addQuadCurve(to: CGPoint(x: 9.4, y: 12.6), control: CGPoint(x: 12.8, y: 10.7))
            context.strokePath()
            line((10.25, 9), (13.85, 12.45))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Transter"
        return image
    }
}
