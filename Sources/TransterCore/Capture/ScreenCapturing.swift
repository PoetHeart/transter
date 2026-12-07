import CoreGraphics

public struct SendableCGImage: @unchecked Sendable {
    public let cgImage: CGImage
    package let frameSequence: UInt64?

    public init(_ image: CGImage) {
        self.init(image, frameSequence: nil)
    }

    package init(_ image: CGImage, frameSequence: UInt64?) {
        cgImage = image
        self.frameSequence = frameSequence
    }
}

public protocol ScreenCapturing: Sendable {
    func capture(region: ScreenRegion, excludingWindowIDs: Set<CGWindowID>) async throws -> SendableCGImage
}
