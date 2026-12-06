import CoreGraphics
import Testing
import TransterCore

@Test func multipleDisplaysAndClipping() throws {
    for origin in [CGPoint.zero, CGPoint(x: -800, y: 100), CGPoint(x: 1440, y: -40), CGPoint(x: 30, y: 900)] {
        let screen = CGRect(origin: origin, size: CGSize(width: 800, height: 600))
        let selection = CGRect(x: origin.x - 10, y: origin.y + 500, width: 50, height: 130)
        let region = try #require(CoordinateConverter.region(selection: selection, screen: screen, displayID: 7, scale: 2))
        #expect(region.displayLocalCGRect == CGRect(x: 0, y: 0, width: 40, height: 100))
        #expect(region.pixelSize == CGSize(width: 80, height: 200))
    }
    #expect(CoordinateConverter.visionRect(CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25), size: CGSize(width: 120, height: 80)) == CGRect(x: 30, y: 20, width: 60, height: 20))
}
