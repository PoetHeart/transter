import ScreenCaptureKit
import CoreImage
import TransterCore

/// Each selection owns its stream. Only the latest complete, independently rendered image is retained.
final class RegionFrames: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var image: SendableCGImage?
    private var stopped = false
    private var frameSequence: UInt64 = 0

    func latest() -> SendableCGImage? { lock.withLock { stopped ? nil : image } }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        lock.withLock { stopped = true; image = nil }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int else { return }
        if raw == SCFrameStatus.idle.rawValue { return }
        guard raw == SCFrameStatus.complete.rawValue, let buffer = sampleBuffer.imageBuffer else {
            lock.withLock { image = nil }
            return
        }
        let frame = CIImage(cvPixelBuffer: buffer)
        let copy = context.createCGImage(frame, from: frame.extent, format: .BGRA8,
                                         colorSpace: frame.colorSpace ?? CGColorSpaceCreateDeviceRGB(), deferred: false)
        publish(copy)
    }

    func publish(_ copy: CGImage?) {
        lock.withLock {
            frameSequence += 1
            image = copy.map { SendableCGImage($0, frameSequence: frameSequence) }
        }
    }
}

protocol RegionStreaming: ScreenCapturing {
    func startStream(region: ScreenRegion, excluding ids: Set<CGWindowID>, interval: Double, output: RegionFrames) async throws -> UUID
    func stopStream(_ token: UUID) async
}

extension ScreenCapturer: RegionStreaming {}

public actor RegionStreamCapture: ScreenCapturing {
    private let screenshots: any RegionStreaming
    private var started = false
    private var stopped = false
    private var stream: UUID?
    private var frames: RegionFrames?
    private var selection: ScreenRegion?
    private var excluded: Set<CGWindowID> = []

    public init(screenshots: ScreenCapturer) { self.screenshots = screenshots }

    init(backend: any RegionStreaming) { screenshots = backend }

    public func start(region: ScreenRegion, excluding ids: Set<CGWindowID>, interval: Double) async {
        guard !started, !stopped else { return }
        started = true
        do {
            let output = RegionFrames()
            let stream = try await screenshots.startStream(region: region, excluding: ids, interval: interval, output: output)
            guard !stopped, !Task.isCancelled else {
                await screenshots.stopStream(stream)
                return
            }
            self.stream = stream
            frames = output
            selection = region
            excluded = ids
        } catch {
            // Screenshots also cover startup failures and the interval before the first complete frame.
        }
    }

    public func capture(region: ScreenRegion, excludingWindowIDs ids: Set<CGWindowID>) async throws -> SendableCGImage {
        guard !stopped else { throw CancellationError() }
        if selection == region, excluded == ids, let image = frames?.latest() { return image }
        return try await screenshots.capture(region: region, excludingWindowIDs: ids)
    }

    public func stop() async {
        stopped = true
        let active = stream
        stream = nil
        frames = nil
        if let active { await screenshots.stopStream(active) }
    }
}
