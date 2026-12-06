import CoreGraphics

public enum HoverImagePrecheck {
    /// Both the cursor and CGImage crop coordinates use a top-left origin.
    public static func hasContrast(_ image: CGImage, regionSize: CGSize, cursor: CGPoint) -> Bool {
        guard regionSize.width > 0, regionSize.height > 0 else { return true }
        let sx = CGFloat(image.width) / regionSize.width
        let sy = CGFloat(image.height) / regionSize.height
        let rect = CGRect(x: (cursor.x - 24) * sx, y: (cursor.y - 14) * sy,
                          width: 48 * sx, height: 28 * sy).integral
        guard let crop = image.cropping(to: rect.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))),
              let context = CGContext(data: nil, width: 48, height: 28, bitsPerComponent: 8, bytesPerRow: 48,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0),
              let data = context.data else { return true }
        context.draw(crop, in: CGRect(x: 0, y: 0, width: 48, height: 28))
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        var low = bytes[0], high = low
        for i in 1..<(48 * 28) {
            low = min(low, bytes[i])
            high = max(high, bytes[i])
            if high - low >= 14 { return true }
        }
        return false
    }
}
