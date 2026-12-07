import CoreGraphics

public struct ChangeDetector: Sendable {
    private var previous: UInt64?
    private var texts: [String]?
    public init() {}
    public mutating func reset() { self = ChangeDetector() }
    public static func hash(_ image: CGImage) -> UInt64 {
        var pixels = [UInt8](repeating: 0, count: 72)
        return pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: 9, height: 8, bitsPerComponent: 8,
                                          bytesPerRow: 9, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return 0 }
            context.draw(image, in: CGRect(x: 0, y: 0, width: 9, height: 8))
            var hash: UInt64 = 0
            for row in 0..<8 {
                for col in 0..<8 {
                    let i = row * 9 + col
                    hash = (hash << 1) | (buffer[i] > buffer[i + 1] ? 1 : 0)
                }
            }
            return hash
        }
    }
    public mutating func imageChanged(_ image: CGImage, threshold: Int = 4) -> Bool {
        let value = Self.hash(image)
        if let previous, (value ^ previous).nonzeroBitCount <= threshold { return false }
        previous = value
        return true
    }
    public mutating func textChanged(_ paragraphs: [TextParagraph]) -> Bool {
        let values = paragraphs.map { TranslationCache.normalize($0.text) }
        defer { texts = values }
        return values != texts
    }
}
