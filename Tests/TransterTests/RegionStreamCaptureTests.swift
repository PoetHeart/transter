import Foundation
import ScreenCaptureKit
import Testing
@testable import TransterCore
@testable import TransterPlatform

private actor StreamBackend: RegionStreaming {
    let token = UUID()
    let fails: Bool
    var starts = 0
    var stops: [UUID] = []
    var screenshots = 0
    var frames: RegionFrames?
    init(fails: Bool) { self.fails = fails }

    func startStream(region: ScreenRegion, excluding ids: Set<CGWindowID>, interval: Double, output: RegionFrames) throws -> UUID {
        #expect(interval == 0.3 && ids == [7, 8])
        starts += 1
        if fails { throw CocoaError(.fileReadUnknown) }
        frames = output
        return token
    }
    func stopStream(_ token: UUID) { stops.append(token) }
    func capture(region: ScreenRegion, excludingWindowIDs ids: Set<CGWindowID>) throws -> SendableCGImage {
        #expect(ids == [7, 8])
        screenshots += 1
        let context = try #require(CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 32,
                                             space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
        return SendableCGImage(try #require(context.makeImage()))
    }
}

@Test(arguments: [true, false]) func regionStreamFallbackAndTeardown(startFails: Bool) async throws {
    let backend = StreamBackend(fails: startFails)
    let capture = RegionStreamCapture(backend: backend)
    let rect = CGRect(x: 0, y: 0, width: 32, height: 32)
    let region = try #require(CoordinateConverter.region(selection: rect, screen: rect, displayID: 1, scale: 1))
    for _ in 0..<2 {
        await capture.start(region: region, excluding: [7, 8], interval: 0.3)
        _ = try await capture.capture(region: region, excludingWindowIDs: [7, 8])
    }
    #expect(await backend.starts == 1)
    #expect(await backend.screenshots == 2)
    await capture.stop()
    await capture.stop()
    #expect(await backend.stops == (startFails ? [] : [backend.token]))
    await #expect(throws: CancellationError.self) { try await capture.capture(region: region, excludingWindowIDs: []) }
}

@Test func streamRetainsSequenceUntilAnotherFrameArrives() async throws {
    let backend = StreamBackend(fails: false)
    let capture = RegionStreamCapture(backend: backend)
    let rect = CGRect(x: 0, y: 0, width: 32, height: 32)
    let region = try #require(CoordinateConverter.region(selection: rect, screen: rect, displayID: 1, scale: 1))
    await capture.start(region: region, excluding: [7, 8], interval: 0.3)
    let fallback = try await capture.capture(region: region, excludingWindowIDs: [7, 8])
    #expect(fallback.frameSequence == nil)
    let frames = try #require(await backend.frames)
    for sequence: UInt64 in [1, 2] {
        frames.publish(fallback.cgImage)
        for _ in 0..<2 {
            let latest = try await capture.capture(region: region, excludingWindowIDs: [7, 8])
            #expect(latest.frameSequence == sequence)
        }
    }
    #expect(await backend.screenshots == 1)
    await capture.stop()
}

@Test func frameEventsOnlyBufferLatestAndStopReleasesWaiter() async throws {
    let backend = StreamBackend(fails: false)
    let capture = RegionStreamCapture(backend: backend)
    let rect = CGRect(x: 0, y: 0, width: 32, height: 32)
    let region = try #require(CoordinateConverter.region(selection: rect, screen: rect, displayID: 1, scale: 1))
    await capture.start(region: region, excluding: [7, 8], interval: 0.3)
    #expect(await capture.frameEvents(region: region, excluding: [7]) == nil)
    let events = try #require(await capture.frameEvents(region: region, excluding: [7, 8]))
    let frames = try #require(await backend.frames)
    let image = try await capture.capture(region: region, excludingWindowIDs: [7, 8])
    for _ in 1...100 { frames.publish(image.cgImage) }
    var iterator = events.makeAsyncIterator()
    #expect(await iterator.next() == 100)
    frames.publish(nil)
    #expect(await iterator.next() == 101)
    let fallback = try await capture.capture(region: region, excludingWindowIDs: [7, 8])
    #expect(fallback.frameSequence == nil)
    await capture.stop()
    #expect(await iterator.next() == nil)
    frames.publish(image.cgImage)
    #expect(frames.latest() == nil)
}
