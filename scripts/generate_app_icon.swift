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
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let outline = rounded(tile, 185)
    // Quartz shadows use device-space units even after scaling the drawing context.
    let scale = CGFloat(pixels) / 1024
    func shadow(offset: CGFloat, blur: CGFloat, opacity: CGFloat) {
        ctx.setShadow(offset: CGSize(width: 0, height: -offset * scale), blur: blur * scale,
                      color: CGColor(gray: 0, alpha: opacity))
    }
    ctx.saveGState()
    shadow(offset: 15, blur: 29, opacity: 0.32)
    ctx.setFillColor(gray: 0.1, alpha: 1)
    ctx.addPath(outline)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.addPath(outline)
    ctx.clip()
    let gradient = CGGradient(colorSpace: rgb, colorComponents: [
        0.04, 0.32, 0.48, 1, 0.10, 0.19, 0.42, 1, 0.31, 0.18, 0.56, 1
    ], locations: [0, 0.52, 1], count: 3)!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 230, y: 924), end: CGPoint(x: 810, y: 100),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.saveGState()
    ctx.addPath(outline)
    ctx.setLineWidth(9)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    let highlight = CGGradient(colorSpace: rgb, colorComponents: [1, 1, 1, 0.46, 1, 1, 1, 0],
                               locations: [0, 1], count: 2)!
    ctx.drawLinearGradient(highlight, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 655), options: [])
    ctx.restoreGState()

    func card(_ rect: CGRect, glyph: String, font: String, front: Bool) {
        ctx.saveGState()
        shadow(offset: front ? 12 : 7, blur: front ? 20 : 14, opacity: 0.30)
        ctx.setFillColor(red: front ? 0.97 : 0.65, green: front ? 0.98 : 0.80, blue: 1, alpha: 1)
        ctx.addPath(rounded(rect, 49))
        ctx.fillPath()
        ctx.restoreGState()
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: glyph, attributes: [
            .font: CTFontCreateWithName(font as CFString, 232, nil),
            .foregroundColor: NSColor(srgbRed: 0.12, green: 0.20, blue: 0.40, alpha: 1)
        ]))
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        ctx.textPosition = CGPoint(x: rect.midX - bounds.midX, y: rect.midY - bounds.midY)
        CTLineDraw(line, ctx)
    }
    card(CGRect(x: 205, y: 417, width: 365, height: 345), glyph: "A", font: "HelveticaNeue-Bold", front: false)
    card(CGRect(x: 454, y: 262, width: 365, height: 345), glyph: "文", font: "PingFangSC-Semibold", front: true)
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
