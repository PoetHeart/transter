import CoreText
import Foundation
import Testing
import TransterCore
import TransterPlatform

@Test func visionReadsRenderedText() async throws {
    let context = try #require(CGContext(data: nil, width: 700, height: 240, bitsPerComponent: 8, bytesPerRow: 0,
                                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 700, height: 240))
    for (index, string) in ["Hello World", "Screen Translation"].enumerated() {
        let attributed = NSAttributedString(string: string, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 42, nil)])
        context.textPosition = CGPoint(x: 24, y: 155 - 80 * index)
        CTLineDraw(CTLineCreateWithAttributedString(attributed), context)
    }
    let image = try #require(context.makeImage())
    let lines = try await TextRecognizer().recognize(SendableCGImage(image), regionSize: CGSize(width: 350, height: 120))
    for (index, text) in ["Hello World", "Screen Translation"].enumerated() {
        let line = try #require(lines.first { $0.text.localizedCaseInsensitiveContains(text) })
        #expect(abs(line.rectInRegion.minX - 12) < 6)
        #expect(abs(line.rectInRegion.midY - CGFloat(35 + 40 * index)) < 10)
    }
}
