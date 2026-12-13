import CoreGraphics
import CryptoKit
import Foundation

public struct RecognizedWord: Equatable, Sendable {
    public let text: String
    public let rectInRegion: CGRect
    public let confidence: Float
    public let context: WordContext?

    public init(text: String, rectInRegion: CGRect, confidence: Float, context: WordContext? = nil) {
        self.text = text
        self.rectInRegion = rectInRegion
        self.confidence = confidence
        self.context = context
    }
}

public protocol WordRecognizing: Sendable {
    func recognizeWords(_ image: SendableCGImage, regionSize: CGSize, granularity: HoverLookupGranularity) async throws -> [RecognizedWord]
}

public enum EnglishWordExtractor {
    private static let pattern = try! NSRegularExpression(pattern: "[A-Za-z]+(?:[_'’-][A-Za-z]+)*")

    public static func ranges(in text: String) -> [Range<String.Index>] {
        pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            guard $0.range.length >= 2 else { return nil }
            return Range($0.range, in: text)
        }
    }
}

extension CoordinateConverter {
    /// Clip in global bottom-left points first, then measure from the clipped top-left.
    public static func hoverRegion(cursor: CGPoint, screen: CGRect, displayID: CGDirectDisplayID, scale: CGFloat,
                                   boxSize: CGSize = CGSize(width: 420, height: 104), granularity: HoverLookupGranularity = .word) -> (region: ScreenRegion, cursorInRegion: CGPoint)? {
        guard screen.contains(cursor) else { return nil }
        let width = granularity == .line ? screen.width : boxSize.width
        let box = CGRect(x: granularity == .line ? screen.minX : cursor.x - width / 2, y: cursor.y - boxSize.height / 2,
                         width: width, height: boxSize.height)
        guard let region = region(selection: box, screen: screen, displayID: displayID, scale: scale) else { return nil }
        return (region, CGPoint(x: cursor.x - region.appKitRect.minX, y: region.appKitRect.maxY - cursor.y))
    }
}

public enum HoverWordHitTester {
    public static func hit(_ cursor: CGPoint, in words: [RecognizedWord]) -> RecognizedWord? {
        hit(cursor, in: words, rect: \.rectInRegion)
    }

    fileprivate static func hit<Word>(_ cursor: CGPoint, in words: [Word], rect: KeyPath<Word, CGRect>) -> Word? {
        if let exact = words.lazy.filter({ $0[keyPath: rect].contains(cursor) }).min(by: {
            let a = $0[keyPath: rect], b = $1[keyPath: rect]
            return a.width * a.height < b.width * b.height
        }) {
            return exact
        }
        return words.lazy.filter { $0[keyPath: rect].insetBy(dx: -3, dy: -3).contains(cursor) }.min {
            distance(to: $0[keyPath: rect], from: cursor) < distance(to: $1[keyPath: rect], from: cursor)
        }
    }

    private static func distance(to rect: CGRect, from point: CGPoint) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return hypot(dx, dy)
    }
}

public struct HoverWordResult: Sendable {
    public let word: String
    public let translation: String
    public let wordScreenRect: CGRect
    public var granularity: HoverLookupGranularity = .word
    public var entry: DictionaryEntry?
}

public enum HoverWordCacheKey {
    public static func normalize(_ word: String) -> String {
        word == word.uppercased() ? word : word.lowercased()
    }
}

public actor HoverWordEngine {
    private let axReader: (any AccessibilityWordReading)?
    private let dictionary: (any DictionaryLookingUp)?
    private let capture: any ScreenCapturing
    private let ocr: any WordRecognizing
    private let translator: any Translator
    private let cache: TranslationCache

    private struct ScreenWord {
        let text: String
        let bounds: CGRect
        let context: WordContext?
    }
    private struct CachedRecognition {
        let region: ScreenRegion
        let excluding: Set<CGWindowID>
        let granularity: HoverLookupGranularity
        let signature: ImageSignature?
        let words: [ScreenWord]
        var expires: ContinuousClock.Instant
    }

    /// Hash the complete bitmap, not a perceptual thumbnail. A single changed glyph
    /// matters. Keep only the digest and OCR boxes, never a screenshot.
    private struct ImageSignature: Equatable {
        let width: Int
        let height: Int
        let rowBytes: Int
        let bitmap: UInt32
        let bits: Int
        let colorSpace: String
        let digest: SHA256.Digest

        init?(_ image: CGImage) {
            guard let name = image.colorSpace?.name, let pixels = image.dataProvider?.data,
                  CFDataGetLength(pixels) >= image.bytesPerRow * image.height else { return nil }
            width = image.width
            height = image.height
            rowBytes = image.bytesPerRow
            bitmap = image.bitmapInfo.rawValue
            bits = image.bitsPerComponent
            colorSpace = name as String
            digest = SHA256.hash(data: pixels as Data)
        }
    }

    private var spatial: CachedRecognition?
    private var revision: UInt64 = 0

    public func invalidateSpatialCache() {
        revision &+= 1
        spatial = nil
    }

    public func releaseCachedRecognition() {
        // Pressure relief must not discard a lookup still in progress.
        spatial = nil
    }

    public init(capture: any ScreenCapturing, ocr: any WordRecognizing, translator: any Translator, cache: TranslationCache, dictionary: (any DictionaryLookingUp)? = nil, axReader: (any AccessibilityWordReading)? = nil) {
        self.axReader = axReader
        self.dictionary = dictionary
        self.capture = capture
        self.ocr = ocr
        self.translator = translator
        self.cache = cache
    }

    public func lookup(region: ScreenRegion, cursorInRegion: CGPoint, excluding: Set<CGWindowID>, target: String, useDictionary: Bool = true, mode: HoverCaptureMode = .hybrid, granularity: HoverLookupGranularity = .word) async throws -> HoverWordResult? {
        let language = Locale.Language(identifier: target)
        let english = Locale.Language(identifier: "en")
        guard !LanguageMatcher.matches(english, language) else { return nil }
        try Task.checkCancellation()
        let cursor = CGPoint(x: region.appKitRect.minX + cursorInRegion.x, y: region.appKitRect.maxY - cursorInRegion.y)
        let word: ScreenWord
        let axHit = mode == .ocrOnly ? nil : await axReader?.locate(at: cursor, granularity: granularity)
        try Task.checkCancellation()
        if let hit = axHit {
            word = ScreenWord(text: hit.text, bounds: hit.bounds, context: hit.context)
        } else if mode == .accessibilityOnly {
            return nil
        } else if let spatial, spatial.region.displayID == region.displayID, spatial.region.scaleFactor == region.scaleFactor,
           spatial.excluding == excluding, spatial.granularity == granularity, spatial.expires > .now,
           let hit = HoverWordHitTester.hit(cursor, in: spatial.words, rect: \.bounds) {
            word = hit
        } else {
            revision &+= 1
            let generation = revision
            let image = try await capture.capture(region: region, excludingWindowIDs: excluding)
            try Task.checkCancellation()
            guard generation == revision else { return nil }
            let size = region.appKitRect.size
            guard HoverImagePrecheck.hasContrast(image.cgImage, regionSize: size, cursor: cursorInRegion) else {
                spatial = nil
                return nil
            }
            let signature = ImageSignature(image.cgImage)
            if let previous = spatial, previous.region == region, previous.excluding == excluding,
               previous.granularity == granularity, let signature, previous.signature == signature {
                spatial?.expires = .now.advanced(by: .milliseconds(900))
            } else {
                spatial = nil
                try Task.checkCancellation()
                let words = try await ocr.recognizeWords(image, regionSize: size, granularity: granularity)
                try Task.checkCancellation()
                guard revision == generation else { return nil }
                // Convert local top-left boxes to global bottom-left points once per OCR pass.
                let globalWords = words.map { item in
                    let r = item.rectInRegion
                    let rect = CGRect(x: region.appKitRect.minX + r.minX, y: region.appKitRect.maxY - r.maxY,
                                      width: r.width, height: r.height)
                    return ScreenWord(text: item.text, bounds: rect, context: item.context)
                }
                spatial = CachedRecognition(region: region, excluding: excluding, granularity: granularity,
                                            signature: signature, words: globalWords, expires: .now.advanced(by: .milliseconds(900)))
            }
            guard let spatial, let hit = HoverWordHitTester.hit(cursor, in: spatial.words, rect: \.bounds) else { return nil }
            word = hit
        }
        try Task.checkCancellation()
        let phrase = granularity == .line ? word.text : IdentifierWordSplitter.phrase(word.text)
        if granularity == .word, useDictionary, target == "zh-Hans", let dictionary {
            let term = word.text.contains("-") || StudyLexicon.name(word.text) != nil ? word.text : phrase
            let entry = await dictionary.lookup(term, context: term == word.text ? word.context : nil)
            try Task.checkCancellation()
            if let entry, !entry.translation.isEmpty {
                return HoverWordResult(word: word.text, translation: entry.translation, wordScreenRect: word.bounds, entry: entry)
            }
        }
        let namespace = translator.id == "apple" ? target : translator.id + "/" + target
        let key = granularity == .line ? phrase : HoverWordCacheKey.normalize(phrase)
        let translation: String
        if let cached = await cache.get(key, target: namespace) {
            translation = cached
        } else {
            try Task.checkCancellation()
            let values = try await translator.translate([phrase], from: english, to: language)
            try Task.checkCancellation()
            guard let value = values.first else { throw TranslationFailure.invalidResponse }
            translation = TranslationCache.normalize(value)
            guard !translation.isEmpty else { return nil }
            await cache.set(translation, for: key, target: namespace)
        }
        return HoverWordResult(word: word.text, translation: TranslationCache.normalize(translation), wordScreenRect: word.bounds, granularity: granularity)
    }
}
