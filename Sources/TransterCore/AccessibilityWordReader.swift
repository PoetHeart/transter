import ApplicationServices
import Foundation

public enum HoverCaptureMode: String, Codable, Sendable {
    case hybrid, accessibilityOnly, ocrOnly
}

public struct LocatedWord: Sendable {
    public let text: String
    public let bounds: CGRect
    public init(text: String, bounds: CGRect) { self.text = text; self.bounds = bounds }
}

public protocol AccessibilityWordReading: Sendable {
    func word(at point: CGPoint) -> LocatedWord?
}

public enum AXWordLocator {
    public static func range(in text: String, at index: Int) -> NSRange? {
        EnglishWordExtractor.ranges(in: text).lazy.map { NSRange($0, in: text) }
            .first { NSLocationInRange(index, $0) }
    }

    /// AX and AppKit share global x and point units. Their y origins are the top
    /// and bottom of the primary display, including for points on other displays.
    static func flip(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}

public struct AccessibilityWordReader: AccessibilityWordReading {
    public init() {}
    public func word(at point: CGPoint) -> LocatedWord? {
        guard AXIsProcessTrusted() else { return nil }
        let primaryHeight = CGDisplayBounds(CGMainDisplayID()).height
        var position = AXWordLocator.flip(CGRect(origin: point, size: .zero), primaryHeight: primaryHeight).origin
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.4)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(position.x), Float(position.y), &hit) == .success,
              let element = hit else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, pid != getpid() else { return nil }
        AXUIElementSetMessagingTimeout(element, 0.4)
        func attribute(_ name: String, _ parameter: AXValue? = nil) -> CFTypeRef? {
            var value: CFTypeRef?
            if let parameter {
                guard AXUIElementCopyParameterizedAttributeValue(element, name as CFString, parameter, &value) == .success else { return nil }
            } else if AXUIElementCopyAttributeValue(element, name as CFString, &value) != .success { return nil }
            return value
        }
        func extract<T>(_ object: CFTypeRef?, _ type: AXValueType, _ result: inout T) -> Bool {
            guard let object, CFGetTypeID(object) == AXValueGetTypeID() else { return false }
            return withUnsafeMutablePointer(to: &result) { AXValueGetValue(object as! AXValue, type, $0) }
        }
        guard attribute(kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole else { return nil }
        var character = CFRange()
        var bounds = CGRect.zero
        if let parameter = AXValueCreate(.cgPoint, &position),
           extract(attribute(kAXRangeForPositionParameterizedAttribute, parameter), .cfRange, &character),
           let text = attribute(kAXValueAttribute) as? String,
           let range = AXWordLocator.range(in: text, at: character.location) {
            var cfRange = CFRange(location: range.location, length: range.length)
            if let arg = AXValueCreate(.cfRange, &cfRange),
               extract(attribute(kAXBoundsForRangeParameterizedAttribute, arg), .cgRect, &bounds),
               !bounds.isEmpty, bounds.insetBy(dx: -2, dy: -2).contains(position) {
                return LocatedWord(text: (text as NSString).substring(with: range), bounds: AXWordLocator.flip(bounds, primaryHeight: primaryHeight))
            }
        }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let title = (attribute(kAXTitleAttribute) ?? attribute(kAXValueAttribute)) as? String,
              title.utf16.count <= 64, EnglishWordExtractor.ranges(in: title).first == title.startIndex..<title.endIndex,
              extract(attribute(kAXPositionAttribute), .cgPoint, &origin),
              extract(attribute(kAXSizeAttribute), .cgSize, &size) else { return nil }
        bounds = CGRect(origin: origin, size: size)
        guard bounds.contains(position) else { return nil }
        return LocatedWord(text: title, bounds: AXWordLocator.flip(bounds, primaryHeight: primaryHeight))
    }
}
