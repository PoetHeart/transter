import AppKit
import CoreText
import Foundation
import Testing
@testable import TransterCore
@testable import TransterPlatform

@Test func extractsEnglishWords() {
    let text = "（中文） “Hello,” well-known dog's don’t. 123 I a"
    #expect(EnglishWordExtractor.ranges(in: text).map { String(text[$0]) } == ["Hello", "well-known", "dog's", "don’t"])
}

@Test func clippedHoverCoordinates() throws {
    let screen = CGRect(x: -800, y: 100, width: 800, height: 600)
    for (cursor, expected) in [
        (CGPoint(x: -400, y: 400), CGPoint(x: 210, y: 52)),
        (CGPoint(x: -797, y: 697), CGPoint(x: 3, y: 3)),
        (CGPoint(x: -2, y: 102), CGPoint(x: 210, y: 52))
    ] {
        let area = try #require(CoordinateConverter.hoverRegion(cursor: cursor, screen: screen, displayID: 2, scale: 2))
        #expect(area.cursorInRegion == expected)
        if cursor == CGPoint(x: screen.midX, y: screen.midY) {
            #expect(area.region.appKitRect.size == CGSize(width: 420, height: 104))
        }
        #expect(screen.contains(area.region.appKitRect))
        #expect(area.region.pixelSize.width == area.region.appKitRect.width * 2)
        #expect(area.region.appKitRect.minX + expected.x == cursor.x)
        #expect(area.region.appKitRect.maxY - expected.y == cursor.y)
    }
}

private let example = RecognizedWord(text: "example", rectInRegion: CGRect(x: 12, y: 10, width: 40, height: 16), confidence: 1)

@Test func hitsClosestWordWithinTolerance() {
    let next = RecognizedWord(text: "next", rectInRegion: CGRect(x: 55, y: 10, width: 12, height: 16), confidence: 1)
    let words = [example, next]
    #expect(HoverWordHitTester.hit(CGPoint(x: 30, y: 20), in: words) == example)
    #expect(HoverWordHitTester.hit(CGPoint(x: 54, y: 20), in: words) == next)
    #expect(HoverWordHitTester.hit(CGPoint(x: 30, y: 32), in: words) == nil)
}

private func bitmap() throws -> CGContext {
    try #require(CGContext(data: nil, width: 640, height: 168, bitsPerComponent: 8, bytesPerRow: 0,
                           space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
}

@Test func visionHitsRenderedArchitecture() async throws {
    let context = try bitmap()
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 640, height: 168))
    context.textPosition = CGPoint(x: 24, y: 70)
    let text = NSAttributedString(string: "Hello Architecture World", attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 40, nil)])
    let line = CTLineCreateWithAttributedString(text)
    CTLineDraw(line, context)
    let image = SendableCGImage(try #require(context.makeImage()))
    let words = try await TextRecognizer().recognizeWords(image, regionSize: CGSize(width: 320, height: 84))
    // Ground truth from glyph layout at 2x, independent of the OCR boxes.
    for (index, expected) in [(2, "Hello"), (11, "Architecture"), (21, "World")] {
        let x = (24 + CTLineGetOffsetForStringIndex(line, index, nil)) / 2
        let hit = HoverWordHitTester.hit(CGPoint(x: x, y: 42), in: words)
        #expect(hit?.text == expected)
        if expected == "Architecture" {
            #expect(hit?.context?.before == ["Hello"])
            #expect(hit?.context?.after == ["World"])
        }
    }
}

private struct HoverCapture: ScreenCapturing {
    let image: SendableCGImage
    func capture(region: ScreenRegion, excludingWindowIDs: Set<CGWindowID>) -> SendableCGImage {
        #expect(excludingWindowIDs == [3, 4])
        return image
    }
}

private struct WordOCR: WordRecognizing {
    func recognizeWords(_ image: SendableCGImage, regionSize: CGSize, granularity: HoverLookupGranularity) -> [RecognizedWord] { [example] }
}

private actor WordTranslator: Translator {
    let id = "mock"
    var calls = 0
    func translate(_ texts: [String], from source: Locale.Language?, to target: Locale.Language) -> [String] {
        #expect(source == Locale.Language(identifier: "en"))
        #expect(target == Locale.Language(identifier: "zh-Hans"))
        #expect(texts == ["example"])
        calls += 1
        return ["  示范\n  例子  "]
    }
}

@Test func hoverEngineCachesAndPositionsWord() async throws {
    let context = try bitmap()
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 110, y: 100, width: 20, height: 16))
    let capture = HoverCapture(image: SendableCGImage(try #require(context.makeImage())))
    let translator = WordTranslator()
    let engine = HoverWordEngine(capture: capture, ocr: WordOCR(), translator: translator, cache: TranslationCache(storageURL: nil))
    let rect = CGRect(x: -250, y: 150, width: 100, height: 60)
    let region = try #require(CoordinateConverter.region(selection: rect, screen: rect, displayID: 2, scale: 2))
    let cursor = CGPoint(x: 20, y: 20)
    for _ in 0..<2 {
        let hit = try await engine.lookup(region: region, cursorInRegion: cursor, excluding: [3, 4], target: "zh-Hans")
        #expect(hit?.word == "example")
        #expect(hit?.translation == "示范 例子")
        #expect(hit?.wordScreenRect == CGRect(x: -238, y: 184, width: 40, height: 16))
    }
    let skipped = try await engine.lookup(region: region, cursorInRegion: cursor, excluding: [], target: "en")
    #expect(skipped == nil)
    #expect(await translator.calls == 1)
}

@Test func legacySettingsPreservePreferences() throws {
    let json = #"{"target":"ja","interval":0.8,"mode":"panel","fontSize":20,"opacity":0.6}"#
    let old = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
    #expect(old.target == "ja" && old.mode == .panel)
    #expect(old.interval == 0.8 && old.fontSize == 20 && old.opacity == 0.6)
    #expect(old.hoverEnabled && !old.hoverRequireOptionKey && old.hoverDelay == 0.22)
}

@Test func axUsesUTF16AndPrimaryDisplayCoordinates() {
    let text = "😀 max_retry_count!"
    #expect(AXWordLocator.range(in: text, at: 3) == NSRange(location: 3, length: 15))
    #expect(AXWordLocator.range(in: text, at: 17) == NSRange(location: 3, length: 15))
    #expect(AXWordLocator.range(in: text, at: 18) == nil)
    #expect(AXWordLocator.range(in: text, at: 1) == nil)
    let rect = CGRect(x: -300, y: 930, width: 80, height: 20)
    #expect(AXWordLocator.flip(rect, primaryHeight: 900) == CGRect(x: -300, y: -50, width: 80, height: 20))
}

private struct MockAX: AccessibilityWordReading {
    let hit: Bool
    func locate(at point: CGPoint, granularity: HoverLookupGranularity) -> LocatedWord? {
        hit ? LocatedWord(text: "example", bounds: CGRect(origin: point, size: CGSize(width: 40, height: 16))) : nil
    }
}

private actor BlankCapture: ScreenCapturing {
    var calls = 0
    func capture(region: ScreenRegion, excludingWindowIDs: Set<CGWindowID>) throws -> SendableCGImage {
        calls += 1
        return SendableCGImage(try #require(try bitmap().makeImage()))
    }
}

@Test func accessibilityRouting() async throws {
    let rect = CGRect(x: 0, y: 0, width: 100, height: 60)
    let region = try #require(CoordinateConverter.region(selection: rect, screen: rect, displayID: 1, scale: 1))
    for (mode, hit, expectedCaptures) in [(HoverCaptureMode.hybrid,true,0),(.hybrid,false,1),(.accessibilityOnly,false,0),(.ocrOnly,true,1)] {
        let capture = BlankCapture()
        let engine = HoverWordEngine(capture: capture, ocr: WordOCR(), translator: WordTranslator(),
                                     cache: TranslationCache(storageURL: nil), axReader: MockAX(hit: hit))
        let result = try await engine.lookup(region: region, cursorInRegion: CGPoint(x: 20,y: 20), excluding: [], target: "zh-Hans", mode: mode)
        #expect((result != nil) == (hit && mode != .ocrOnly))
        #expect(await capture.calls == expectedCaptures)
    }
}

@Test func dictionaryToggleKeepsMachineTranslationCacheIndependent() async throws {
    struct Dictionary: DictionaryLookingUp {
        func lookup(_ word: String, context: WordContext?) async -> DictionaryEntry? {
            guard word == "example" else { return nil }
            var value = DictionaryEntry(word: word)
            value.add(.other, "词典释义")
            return value
        }
    }
    let cache = TranslationCache(storageURL: nil)
    let translator = WordTranslator()
    let engine = HoverWordEngine(capture: BlankCapture(), ocr: WordOCR(), translator: translator,
                                 cache: cache, dictionary: Dictionary(), axReader: MockAX(hit: true))
    let rect = CGRect(x: 0, y: 0, width: 100, height: 60)
    let region = try #require(CoordinateConverter.region(selection: rect, screen: rect, displayID: 1, scale: 1))
    for (enabled, calls) in [(true, 0), (false, 1), (true, 1), (false, 1)] {
        let result = try await engine.lookup(region: region, cursorInRegion: CGPoint(x: 20, y: 20),
                                             excluding: [], target: "zh-Hans", useDictionary: enabled)
        #expect(result?.translation == (enabled ? "词典释义" : "示范 例子"))
        #expect(await translator.calls == calls)
        #expect(await cache.get("example", target: "mock/zh-Hans") == (calls == 0 ? nil : "示范 例子"))
    }
}

@Test func adjacentShortWordCannotStealLongWord() {
    let short = RecognizedWord(text: "to", rectInRegion: CGRect(x: 10, y: 12, width: 9, height: 14), confidence: 1)
    let long = RecognizedWord(text: "architecture", rectInRegion: CGRect(x: 21, y: 12, width: 80, height: 14), confidence: 1)
    for words in [[short, long], [long, short]] {
        #expect(HoverWordHitTester.hit(CGPoint(x: 21.1, y: 18), in: words) == long)
        #expect(HoverWordHitTester.hit(CGPoint(x: 20.5, y: 18), in: words) == long)
        #expect(HoverWordHitTester.hit(CGPoint(x: 19.5, y: 18), in: words) == short)
        #expect(HoverWordHitTester.hit(CGPoint(x: 25, y: 8), in: words) == nil)
    }
}

@Test func filtersHoverNoiseAndAppliesConfidenceThresholds() {
    for noise: Substring in ["ll", "ii", "II", "lL"] {
        #expect(!TextRecognizer.acceptsWord(noise, confidence: 1))
    }
    #expect(!TextRecognizer.acceptsWord("client", confidence: 0.449))
    #expect(TextRecognizer.acceptsWord("client", confidence: 0.45))
    #expect(!TextRecognizer.acceptsWord("to", confidence: 0.649))
    #expect(TextRecognizer.acceptsWord("to", confidence: 0.65))
}

@Test func visionHitsSmallBilingualTextAtOnePixelPerPoint() async throws {
    let size = CGSize(width: 280, height: 68)
    let context = try #require(CGContext(data: nil, width: 280, height: 68, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(origin: .zero, size: size))
    let phrase = "设置 Settings client modern 翻译"
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: phrase, attributes: [
        .font: NSFont.systemFont(ofSize: 14)
    ]))
    context.textPosition = CGPoint(x: 12, y: 28)
    CTLineDraw(line, context)
    let image = try #require(context.makeImage())
    let scaled = TextRecognizer.hoverImage(image, regionSize: size)
    #expect(scaled.width == 560 && scaled.height == 136)
    #expect(TextRecognizer.hoverImage(scaled, regionSize: size) === scaled)
    let words = try await TextRecognizer().recognizeWords(SendableCGImage(image), regionSize: size)
    #expect(words.map(\.text).sorted() == ["Settings", "client", "modern"])
    for token in phrase.components(separatedBy: " ") {
        let range = (phrase as NSString).range(of: token)
        let start = CTLineGetOffsetForStringIndex(line, range.location, nil)
        let end = CTLineGetOffsetForStringIndex(line, NSMaxRange(range), nil)
        let cursor = CGPoint(x: 12 + (start + end) / 2, y: size.height - 28 - 5)
        #expect(HoverWordHitTester.hit(cursor, in: words)?.text == (token == "设置" || token == "翻译" ? nil : token))
    }
}

@Test func lineRangesUseUTF16AndExcludeLineEndings() {
    let text = "中文\r\n😀 Use HTTPRequest!\nNext."
    let expected = (text as NSString).range(of: "😀 Use HTTPRequest!")
    #expect(AXWordLocator.lineRange(in: text, at: 1) == nil)
    #expect(AXWordLocator.lineRange(in: text, at: expected.location + 2) == expected)
    #expect(AXWordLocator.lineRange(in: text, at: NSMaxRange(expected)) == nil)
    #expect(AXWordLocator.lineRange(in: text, at: text.utf16.count) == nil)
    #expect(AXWordLocator.lineRange(in: text, at: text.utf16.count - 1) == (text as NSString).range(of: "Next."))
}

@Test(arguments: [HoverCaptureMode.accessibilityOnly, .ocrOnly])
func wholeLineUsesEngineAndCache(mode: HoverCaptureMode) async throws {
    struct AX: AccessibilityWordReading {
        func locate(at point: CGPoint, granularity: HoverLookupGranularity) -> LocatedWord? {
            #expect(granularity == .line)
            return LocatedWord(text: "Use HTTPRequest!", bounds: CGRect(x: 0, y: 0, width: 100, height: 30))
        }
    }
    actor Engine: Translator {
        let id = "line-test"
        var calls = 0
        func translate(_ texts: [String], from: Locale.Language?, to: Locale.Language) -> [String] {
            #expect(texts == ["Use HTTPRequest!"])
            calls += 1
            return ["使用 HTTP 请求！"]
        }
    }
    let context = try bitmap()
    context.textPosition = CGPoint(x: 24, y: 70)
    let text = NSAttributedString(string: "Use HTTPRequest!", attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 40, nil),
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)])
    CTLineDraw(CTLineCreateWithAttributedString(text), context)
    let capture = HoverCapture(image: SendableCGImage(try #require(context.makeImage())))
    let translator = Engine()
    let engine = HoverWordEngine(capture: capture, ocr: TextRecognizer(), translator: translator,
                                 cache: TranslationCache(storageURL: nil), axReader: AX())
    let rect = CGRect(x: 0, y: 0, width: 320, height: 84)
    let region = try #require(CoordinateConverter.region(selection: rect, screen: rect, displayID: 1, scale: 2))
    for _ in 0..<2 {
        let result = try await engine.lookup(region: region, cursorInRegion: CGPoint(x: 36, y: 42),
                                             excluding: [3, 4], target: "zh-Hans", mode: mode, granularity: .line)
        #expect(result?.word == "Use HTTPRequest!")
        #expect(result?.translation == "使用 HTTP 请求！")
        await engine.invalidateSpatialCache()
    }
    #expect(await translator.calls == 1)
}
