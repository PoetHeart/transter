import CoreGraphics
import Foundation
import Testing
@testable import TransterCore
@testable import TransterPlatform

private func pattern(reverse: Bool, perturb: Bool = false) throws -> SendableCGImage {
    let context = try #require(CGContext(data: nil, width: 9, height: 8, bitsPerComponent: 8, bytesPerRow: 9,
                                         space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
    for x in 0..<9 {
        context.setFillColor(gray: CGFloat(reverse ? 8 - x : x) / 8, alpha: 1)
        context.fill(CGRect(x: x, y: 0, width: 1, height: 8))
    }
    if perturb { context.setFillColor(gray: 0, alpha: 1); context.fill(CGRect(x: 4, y: 4, width: 1, height: 1)) }
    return SendableCGImage(try #require(context.makeImage()))
}
@Test func detectsFrameAndTextChanges() throws {
    let a = try pattern(reverse: false), b = try pattern(reverse: true)
    var detector = ChangeDetector()
    let initial = detector.imageChanged(a.cgImage)
    #expect(initial)
    let unchanged = detector.imageChanged(a.cgImage)
    #expect(!unchanged)
    let similar = try pattern(reverse: false, perturb: true)
    let minor = detector.imageChanged(similar.cgImage)
    #expect(!minor)
    let major = detector.imageChanged(b.cgImage)
    #expect(major)
    let firstText = detector.textChanged([TextParagraph(text: " Hello  there ", rectInRegion: .zero)])
    #expect(firstText)
    let sameText = detector.textChanged([TextParagraph(text: "Hello there", rectInRegion: .zero)])
    #expect(!sameText)
    detector.reset()
    let afterReset = detector.imageChanged(b.cgImage)
    #expect(afterReset)
}
private actor Capture: ScreenCapturing {
    let frames: [SendableCGImage]
    var count = 0
    init(_ frames: [SendableCGImage]) { self.frames = frames }
    func capture(region: ScreenRegion, excludingWindowIDs: Set<CGWindowID>) -> SendableCGImage {
        defer { count += 1 }
        return frames[min(count, frames.count - 1)]
    }
}
private actor OCR: TextRecognizing {
    var count = 0
    func recognize(_ image: SendableCGImage, regionSize: CGSize) -> [RecognizedLine] {
        count += 1
        return [RecognizedLine(text: "Hello there", rectInRegion: CGRect(x: count, y: 0, width: 90, height: 20), confidence: 1)]
    }
}
private actor StubTranslator: Translator {
    let id = "stub"
    var count = 0
    func translate(_ texts: [String], from source: Locale.Language?, to target: Locale.Language) -> [String] {
        count += 1
        return texts.map { _ in "你好" }
    }
}
@Test func pipelineDeduplicatesAndStops() async throws {
    let a = try pattern(reverse: false)
    let capture = Capture([a, a, a, try pattern(reverse: true)])
    let ocr = OCR(), translator = StubTranslator(), cache = TranslationCache(storageURL: nil)
    let pipeline = LiveRegionPipeline(capture: capture, ocr: ocr, translator: translator, language: LanguageDetector(), cache: cache)
    let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
    let region = try #require(CoordinateConverter.region(selection: rect, screen: rect, displayID: 1, scale: 1))
    for _ in 0..<3 { _ = try await pipeline.frame(region: region, excluding: [], target: "zh-Hans") }
    #expect(await ocr.count == 1)
    #expect(await translator.count == 1)
    let moved = try await pipeline.frame(region: region, excluding: [], target: "zh-Hans")
    #expect(moved?.first?.rectInRegion.minX == 2)
    #expect(await ocr.count == 2)
    #expect(await translator.count == 1)
    let next = LiveRegionPipeline(capture: capture, ocr: ocr, translator: translator, language: LanguageDetector(), cache: cache)
    let cached = try await next.frame(region: region, excluding: [], target: "zh-Hans")
    #expect(cached?.first?.translatedText == "你好")
    #expect(await translator.count == 1)
    await next.stop()
    await #expect(throws: CancellationError.self) { try await next.frame(region: region, excluding: [], target: "zh-Hans") }
    #expect(await capture.count == 5)
}

private actor SuspendedCapture: ScreenCapturing {
    private var resumeCapture: CheckedContinuation<SendableCGImage, Never>?
    private var entered: CheckedContinuation<Void, Never>?
    private(set) var count = 0

    func waitUntilCapturing() async {
        if resumeCapture == nil { await withCheckedContinuation { entered = $0 } }
    }
    func capture(region: ScreenRegion, excludingWindowIDs: Set<CGWindowID>) async -> SendableCGImage {
        count += 1
        return await withCheckedContinuation {
            resumeCapture = $0
            entered?.resume()
            entered = nil
        }
    }
    func release(_ image: SendableCGImage) {
        resumeCapture?.resume(returning: image)
        resumeCapture = nil
    }
}

@Test func overlappingFrameAndStopDuringCapture() async throws {
    let capture = SuspendedCapture(), ocr = OCR()
    let pipeline = LiveRegionPipeline(capture: capture, ocr: ocr, translator: StubTranslator(),
                                      language: LanguageDetector(), cache: TranslationCache(storageURL: nil))
    let rect = CGRect(x: 0, y: 0, width: 80, height: 80)
    let region = try #require(CoordinateConverter.region(selection: rect, screen: rect, displayID: 1, scale: 1))
    let image = try pattern(reverse: false)
    let first = Task { try await pipeline.frame(region: region, excluding: [], target: "ja") }
    await capture.waitUntilCapturing()
    let second = try await pipeline.frame(region: region, excluding: [], target: "ja")
    #expect(second == nil)
    #expect(await capture.count == 1)
    await pipeline.stop()
    await capture.release(image)
    await #expect(throws: CancellationError.self) { try await first.value }
    #expect(await ocr.count == 0)
}

@Test func repeatedFrameSequenceSkipsEvenHashComparison() async throws {
    let first = try pattern(reverse: false).cgImage
    let second = try pattern(reverse: true).cgImage
    // Different pixels under the same sequence distinguish this shortcut from dHash deduplication.
    let capture = Capture([SendableCGImage(first, frameSequence: 1), SendableCGImage(second, frameSequence: 1),
                           SendableCGImage(second, frameSequence: 2)])
    let ocr = OCR()
    let pipeline = LiveRegionPipeline(capture: capture, ocr: ocr, translator: StubTranslator(),
                                      language: LanguageDetector(), cache: TranslationCache(storageURL: nil))
    let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
    let region = try #require(CoordinateConverter.region(selection: rect, screen: rect, displayID: 1, scale: 1))
    for expected in [1, 1, 2] {
        _ = try await pipeline.frame(region: region, excluding: [], target: "zh-Hans")
        #expect(await ocr.count == expected)
    }
}

private actor EventCapture: FrameEventSource {
    private let (events, signal) = AsyncStream<UInt64>.makeStream(bufferingPolicy: .bufferingNewest(1))
    private var image: SendableCGImage
    private(set) var count = 0

    init(_ frame: SendableCGImage) {
        image = .init(frame.cgImage, frameSequence: 1)
        signal.yield(1)
    }

    func frameEvents(region: ScreenRegion, excluding: Set<CGWindowID>) -> AsyncStream<UInt64>? { events }
    func capture(region: ScreenRegion, excludingWindowIDs: Set<CGWindowID>) -> SendableCGImage {
        count += 1
        return image
    }
    func change(_ frame: SendableCGImage) {
        image = .init(frame.cgImage, frameSequence: 2)
        signal.yield(2)
    }
    func stop() { signal.finish() }

    func waitFor(_ captures: Int) async throws {
        let end = ContinuousClock.now.advanced(by: .seconds(2))
        while count < captures && ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(5)) }
        try #require(count >= captures)
    }
}

@Test func eventPipelineSleepsOnStaticFramesAndResumesOnChangeOrFailure() async throws {
    let source = EventCapture(try pattern(reverse: false))
    let ocr = OCR()
    let pipeline = LiveRegionPipeline(capture: source, ocr: ocr, translator: StubTranslator(),
                                      language: LanguageDetector(), cache: TranslationCache(storageURL: nil))
    let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
    let region = try #require(CoordinateConverter.region(selection: rect, screen: rect, displayID: 1, scale: 1))
    let runner = Task {
        await pipeline.run(region: region, excluding: [], target: "zh-Hans", interval: 0.01,
                           update: { _ in }, failure: { error in Issue.record(error) })
    }
    defer { runner.cancel() }
    try await source.waitFor(1)
    try await Task.sleep(for: .milliseconds(90))
    #expect(await source.count == 1)
    await source.change(try pattern(reverse: true))
    try await source.waitFor(2)
    try await Task.sleep(for: .milliseconds(65))
    #expect(await source.count == 2)
    #expect(await ocr.count == 2)
    // Stream closure must return to screenshot polling even if the last frame was static.
    await source.stop()
    try await source.waitFor(4)
    await pipeline.stop()
    await runner.value
    #expect(await ocr.count == 2)
}
