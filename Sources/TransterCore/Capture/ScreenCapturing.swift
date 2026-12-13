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

/// A region stream already throttles frames at the requested interval.
/// Signals carry no images. The consumer pulls just the newest frame.
package protocol FrameEventSource: ScreenCapturing {
    func frameEvents(region: ScreenRegion, excluding: Set<CGWindowID>) async -> AsyncStream<UInt64>?
    func stop() async
}
