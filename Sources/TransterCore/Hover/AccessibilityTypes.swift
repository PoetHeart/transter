import CoreGraphics
import Foundation

public enum HoverCaptureMode: String, Codable, Sendable {
    case hybrid, accessibilityOnly, ocrOnly
}

public enum HoverLookupGranularity: Sendable {
    case word, line
}

public struct LocatedWord: Sendable {
    public let text: String
    public let bounds: CGRect
    public let context: WordContext?

    public init(text: String, bounds: CGRect, context: WordContext? = nil) {
        self.text = text
        self.bounds = bounds
        self.context = context
    }
}

public protocol AccessibilityWordReading: Sendable {
    func locate(at point: CGPoint, granularity: HoverLookupGranularity) async -> LocatedWord?
}

public enum AXWordLocator {
    /// AX positions and ranges are offsets in UTF-16, including in documents with emoji.
    package static func window(at index: Int, length: Int) -> NSRange? {
        guard index >= 0, index < length else { return nil }
        let start = max(0, index - 256)
        return NSRange(location: start, length: index - start + min(256, length - index))
    }

    /// A clipped word (or insufficient context for ranking) requires a wider read.
    package static func containsContext(_ match: NSRange, in window: NSRange, length: Int) -> Bool {
        (window.location == 0 || match.location >= 100) &&
            (NSMaxRange(window) == length || window.length - NSMaxRange(match) >= 100)
    }

    public static func range(in text: String, at index: Int) -> NSRange? {
        let source = text as NSString
        guard var slice = window(at: index, length: source.length) else { return nil }
        while true {
            let part = slice.length == source.length ? text : source.substring(with: slice)
            guard let match = EnglishWordExtractor.ranges(in: part).lazy.map({ NSRange($0, in: part) })
                .first(where: { NSLocationInRange(index - slice.location, $0) }) else { return nil }
            if containsContext(match, in: slice, length: source.length) {
                return NSRange(location: slice.location + match.location, length: match.length)
            }
            // Rare long identifiers may run through one or both edges of the slice.
            let left = max(0, slice.location - slice.length)
            let right = NSMaxRange(slice) + min(slice.length, source.length - NSMaxRange(slice))
            slice = NSRange(location: left, length: right - left)
        }
    }

    package static func isEnglishLine(_ text: String) -> Bool {
        text.range(of: "[A-Za-z]", options: .regularExpression) != nil &&
            text.range(of: #"(?=[\p{L}])[^\p{Latin}]"#, options: .regularExpression) == nil
    }

    public static func lineRange(in text: String, at index: Int) -> NSRange? {
        let string = text as NSString
        guard index >= 0, index < string.length else { return nil }
        var start = 0, end = 0
        string.getLineStart(&start, end: nil, contentsEnd: &end, for: NSRange(location: index, length: 0))
        let range = NSRange(location: start, length: end - start)
        guard index < end, isEnglishLine(string.substring(with: range)) else { return nil }
        return range
    }

    /// AX and AppKit share global x and point units. Their y origins are the top
    /// and bottom of the primary display, including for points on other displays.
    package static func flip(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}
