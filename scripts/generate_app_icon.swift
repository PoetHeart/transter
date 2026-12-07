// Run from any directory with swift scripts/generate_app_icon.swift.
import AppKit
import CoreText
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let temporary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
let iconset = temporary.appending(path: "AppIcon.iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: temporary) }

func render(pixels: Int, to url: URL) throws {
    let rgb = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                              bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw CocoaError(.fileWriteUnknown) }
    ctx.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
        CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }
    let tile = CGRect(x: 64, y: 64, width: 896, height: 896)
    ctx.addPath(rounded(tile, 200))
    ctx.clip()
    let gradient = CGGradient(colorSpace: rgb, colorComponents: [0.31, 0.33, 0.68, 1, 0.09, 0.10, 0.26, 1],
                              locations: [0, 1], count: 2)!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 180, y: 940), end: CGPoint(x: 840, y: 70), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    func card(_ rect: CGRect, glyph: String, font: String) {
        ctx.setFillColor(red: 0.16, green: 0.18, blue: 0.42, alpha: 1)
        ctx.setStrokeColor(gray: 1, alpha: 1)
        ctx.setLineWidth(22)
        ctx.addPath(rounded(rect, 48))
        ctx.drawPath(using: .fillStroke)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: glyph, attributes: [
            .font: CTFontCreateWithName(font as CFString, 232, nil),
            .foregroundColor: NSColor.white
        ]))
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        ctx.textPosition = CGPoint(x: rect.midX - bounds.midX, y: rect.midY - bounds.midY)
        CTLineDraw(line, ctx)
    }
    card(CGRect(x: 191, y: 429, width: 365, height: 345), glyph: "A", font: "HelveticaNeue-Medium")
    card(CGRect(x: 468, y: 250, width: 365, height: 345), glyph: "文", font: "PingFangSC-Medium")
    guard let image = ctx.makeImage(), let dst = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(dst, image, nil)
    guard CGImageDestinationFinalize(dst) else { throw CocoaError(.fileWriteUnknown) }
}
for size in [16, 32, 128, 256, 512] {
    for scale in 1...2 {
        let suffix = scale == 2 ? "@2x" : ""
        try render(pixels: size * scale, to: iconset.appending(path: "icon_\(size)x\(size)\(suffix).png"))
    }
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
let output = temporary.appending(path: "AppIcon.icns")
tool.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try tool.run()
tool.waitUntilExit()
guard tool.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
try Data(contentsOf: output).write(to: root.appending(path: "Resources/AppIcon.icns"), options: .atomic)
