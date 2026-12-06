import CoreGraphics
import Foundation

public struct RecognizedWord: Equatable, Sendable {
    public let text: String
    public let rectInRegion: CGRect
    public let confidence: Float
}

public protocol WordRecognizing: Sendable {
    func recognizeWords(_ image: SendableCGImage, regionSize: CGSize) async throws -> [RecognizedWord]
}

public enum EnglishWordExtractor {
    private static let pattern = try! NSRegularExpression(pattern: "[A-Za-z]+(?:['’-][A-Za-z]+)*")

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
                                   boxSize: CGSize = CGSize(width: 320, height: 84)) -> (region: ScreenRegion, cursorInRegion: CGPoint)? {
        guard screen.contains(cursor) else { return nil }
        let box = CGRect(x: cursor.x - boxSize.width / 2, y: cursor.y - boxSize.height / 2,
                         width: boxSize.width, height: boxSize.height)
        guard let region = region(selection: box, screen: screen, displayID: displayID, scale: scale) else { return nil }
        return (region, CGPoint(x: cursor.x - region.appKitRect.minX, y: region.appKitRect.maxY - cursor.y))
    }
}

public enum HoverWordHitTester {
    public static func hit(_ cursor: CGPoint, in words: [RecognizedWord]) -> RecognizedWord? {
        words.filter { $0.rectInRegion.insetBy(dx: -4, dy: -4).contains(cursor) }.min {
            distance(to: $0.rectInRegion, from: cursor) < distance(to: $1.rectInRegion, from: cursor)
        }
    }

    private static func distance(to rect: CGRect, from point: CGPoint) -> CGFloat {
        hypot(rect.midX - point.x, rect.midY - point.y)
    }
}

public struct HoverWordResult: Sendable {
    public let word: String
    public let translation: String
    public let wordScreenRect: CGRect
}

public actor HoverWordEngine {
    private let capture: any ScreenCapturing
    private let ocr: any WordRecognizing
    private let translator: any Translator
    private let cache: TranslationCache

    public init(capture: any ScreenCapturing, ocr: any WordRecognizing, translator: any Translator, cache: TranslationCache) {
        self.capture = capture
        self.ocr = ocr
        self.translator = translator
        self.cache = cache
    }

    public func lookup(region: ScreenRegion, cursorInRegion: CGPoint, excluding: Set<CGWindowID>, target: String) async throws -> HoverWordResult? {
        let language = Locale.Language(identifier: target)
        let english = Locale.Language(identifier: "en")
        guard !LanguageDetector.matches(english, language) else { return nil }
        try Task.checkCancellation()
        let image = try await capture.capture(region: region, excludingWindowIDs: excluding)
        try Task.checkCancellation()
        let words = try await ocr.recognizeWords(image, regionSize: region.appKitRect.size)
        try Task.checkCancellation()
        guard let word = HoverWordHitTester.hit(cursorInRegion, in: words) else { return nil }
        let translation: String
        if let cached = await cache.get(word.text, target: target) {
            translation = cached
        } else {
            let values = try await translator.translate([word.text], from: english, to: language)
            try Task.checkCancellation()
            guard let value = values.first else { throw TranslationFailure.invalidResponse }
            translation = TranslationCache.normalize(value)
            guard !translation.isEmpty else { return nil }
            await cache.set(translation, for: word.text, target: target)
        }
        // Region-local top-left points to global AppKit bottom-left points.
        let rect = word.rectInRegion
        let global = CGRect(x: region.appKitRect.minX + rect.minX, y: region.appKitRect.maxY - rect.maxY,
                            width: rect.width, height: rect.height)
        return HoverWordResult(word: word.text, translation: TranslationCache.normalize(translation), wordScreenRect: global)
    }
}
