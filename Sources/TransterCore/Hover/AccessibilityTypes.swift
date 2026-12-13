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
    public static func range(in text: String, at index: Int) -> NSRange? {
        EnglishWordExtractor.ranges(in: text).lazy.map { NSRange($0, in: text) }
            .first { NSLocationInRange(index, $0) }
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
