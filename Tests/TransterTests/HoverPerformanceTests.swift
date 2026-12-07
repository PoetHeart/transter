import Foundation
import CoreText
import Testing
@testable import TransterCore

private let size = CGSize(width: 420, height: 104)
private let cursor = CGPoint(x: 40, y: 24)

private func image(text: Bool) throws -> SendableCGImage {
    let context = try #require(CGContext(data: nil, width: 840, height: 208, bitsPerComponent: 8, bytesPerRow: 840,
                                         space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 840, height: 208))
    if text {
        context.textPosition = CGPoint(x: 52, y: 150)
        let line = NSAttributedString(string: "Hello World", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 28, nil)])
        CTLineDraw(CTLineCreateWithAttributedString(line), context)
    }
    return SendableCGImage(try #require(context.makeImage()))
}

private actor Capture: ScreenCapturing {
    let image: SendableCGImage
    var count = 0
    init(_ image: SendableCGImage) { self.image = image }
    func capture(region: ScreenRegion, excludingWindowIDs: Set<CGWindowID>) -> SendableCGImage {
        count += 1
        return image
    }
}

private actor OCR: WordRecognizing {
    let words: [RecognizedWord]
    var calls = 0
    init(_ strings: [String]) {
        words = strings.enumerated().map { i, text in
            RecognizedWord(text: text, rectInRegion: CGRect(x: 24 + i * 36, y: 15, width: 32, height: 16), confidence: 1)
        }
    }
    func recognizeWords(_ image: SendableCGImage, regionSize: CGSize, granularity: HoverLookupGranularity) -> [RecognizedWord] {
        calls += 1
        return words
    }
}

private actor TranslatorSpy: Translator {
    let id = "spy"
    var calls: [String] = []
    func translate(_ texts: [String], from: Locale.Language?, to: Locale.Language) -> [String] {
        calls += texts
        return texts
    }
}

private struct Lookup {
    let capture: Capture
    let ocr: OCR
    let translator = TranslatorSpy()
    let engine: HoverWordEngine
    init(words: [String] = ["Hello", "World"], text: Bool = true) throws {
        capture = Capture(try image(text: text))
        ocr = OCR(words)
        engine = HoverWordEngine(capture: capture, ocr: ocr, translator: translator, cache: TranslationCache(storageURL: nil))
    }

    func at(offset: CGFloat = 0, shift: CGFloat = 0) async throws -> String? {
        let rect = CGRect(origin: CGPoint(x: -300 + shift, y: 130), size: size)
        let region = try #require(CoordinateConverter.region(selection: rect, screen: rect, displayID: 7, scale: 2))
        let point = CGPoint(x: cursor.x + offset - shift, y: cursor.y)
        return try await engine.lookup(region: region, cursorInRegion: point, excluding: [], target: "zh-Hans")?.word
    }
}

@Test func precheckUsesOnlyCursorNeighborhood() throws {
    let blank = try image(text: false), text = try image(text: true)
    #expect(!HoverImagePrecheck.hasContrast(blank.cgImage, regionSize: size, cursor: cursor))
    #expect(HoverImagePrecheck.hasContrast(text.cgImage, regionSize: size, cursor: cursor))
    #expect(!HoverImagePrecheck.hasContrast(text.cgImage, regionSize: size, cursor: CGPoint(x: 275, y: 64)))
}

@Test func blankSkipsRecognition() async throws {
    let lookup = try Lookup(text: false)
    #expect(try await lookup.at() == nil)
    #expect(await lookup.ocr.calls == 0)
    #expect(await lookup.translator.calls.isEmpty)
}

@Test func spatialHitAcrossShiftedCapturesAndInvalidation() async throws {
    let lookup = try Lookup()
    #expect(try await lookup.at() == "Hello")
    #expect(try await lookup.at(offset: 36, shift: 36) == "World")
    #expect(await lookup.capture.count == 1)
    #expect(await lookup.ocr.calls == 1)
    await lookup.engine.invalidateSpatialCache()
    #expect(try await lookup.at() == "Hello")
    #expect(await lookup.capture.count == 2)
    #expect(await lookup.ocr.calls == 2)
}

@Test func recognitionMissDoesNotRepeatOCR() async throws {
    let lookup = try Lookup(words: [])
    #expect(try await lookup.at() == nil)
    #expect(await lookup.ocr.calls == 1)
    #expect(await lookup.capture.count == 1)
}

@Test func translationCacheSharesOrdinaryCaseAndPreservesAcronyms() async throws {
    #expect(HoverWordCacheKey.normalize("Example") == HoverWordCacheKey.normalize("example"))
    #expect(HoverWordCacheKey.normalize("API") != HoverWordCacheKey.normalize("api"))
    let words = ["Example", "example", "API", "api"]
    let lookup = try Lookup(words: words)
    for (i, word) in words.enumerated() {
        #expect(try await lookup.at(offset: CGFloat(i * 36)) == word)
    }
    #expect(await lookup.translator.calls == ["Example", "API", "api"])
}

@Test func spatialCacheExpiresAfterNineTenthsOfASecond() async throws {
    let lookup = try Lookup()
    #expect(try await lookup.at() == "Hello")
    try await Task.sleep(for: .milliseconds(950))
    #expect(try await lookup.at() == "Hello")
    #expect(await lookup.capture.count == 2)
    #expect(await lookup.ocr.calls == 2)
}
