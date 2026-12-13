import ApplicationServices
import Foundation
import TransterCore

public struct AccessibilityWordReader: AccessibilityWordReading {
    public init() {}
    public func locate(at point: CGPoint, granularity: HoverLookupGranularity) async -> LocatedWord? {
        await withCheckedContinuation { continuation in
            Self.queue.async { continuation.resume(returning: Self.read(point, granularity: granularity)) }
        }
    }
    private static let queue = DispatchQueue(label: "Transter.accessibility", qos: .userInitiated, attributes: .concurrent)
    private static func read(_ point: CGPoint, granularity: HoverLookupGranularity) -> LocatedWord? {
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
        func attribute(_ name: String, _ parameter: CFTypeRef? = nil) -> CFTypeRef? {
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
        func range(in text: String, at index: Int) -> NSRange? {
            if granularity == .word { return AXWordLocator.range(in: text, at: index) }
            // Prefer the visual line when the AX provider exposes wrapped-line ranges.
            var visual = CFRange()
            if let line = attribute(kAXLineForIndexParameterizedAttribute, NSNumber(value: index)),
               extract(attribute(kAXRangeForLineParameterizedAttribute, line), .cfRange, &visual),
               visual.location >= 0, visual.length > 0, visual.location <= text.utf16.count,
               visual.length <= text.utf16.count - visual.location {
                let segment = (text as NSString).substring(with: NSRange(location: visual.location, length: visual.length))
                guard let local = AXWordLocator.lineRange(in: segment, at: index - visual.location) else { return nil }
                return NSRange(location: visual.location + local.location, length: local.length)
            }
            return AXWordLocator.lineRange(in: text, at: index)
        }
        var character = CFRange()
        var bounds = CGRect.zero
        if let parameter = AXValueCreate(.cgPoint, &position),
           extract(attribute(kAXRangeForPositionParameterizedAttribute, parameter), .cfRange, &character),
           let text = attribute(kAXValueAttribute) as? String,
           let range = range(in: text, at: character.location) {
            var cfRange = CFRange(location: range.location, length: range.length)
            if let arg = AXValueCreate(.cfRange, &cfRange),
               extract(attribute(kAXBoundsForRangeParameterizedAttribute, arg), .cgRect, &bounds),
               !bounds.isEmpty, bounds.insetBy(dx: -2, dy: -2).contains(position) {
                return LocatedWord(text: (text as NSString).substring(with: range), bounds: AXWordLocator.flip(bounds, primaryHeight: primaryHeight),
                                   context: granularity == .word ? WordContext(in: text, range: range) : nil)
            }
        }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let title = (attribute(kAXTitleAttribute) ?? attribute(kAXValueAttribute)) as? String,
              (granularity == .line ? AXWordLocator.lineRange(in: title, at: 0)?.length == title.utf16.count :
                title.utf16.count <= 64 && EnglishWordExtractor.ranges(in: title).first == title.startIndex..<title.endIndex),
              extract(attribute(kAXPositionAttribute), .cgPoint, &origin),
              extract(attribute(kAXSizeAttribute), .cgSize, &size) else { return nil }
        bounds = CGRect(origin: origin, size: size)
        guard bounds.contains(position) else { return nil }
        return LocatedWord(text: title, bounds: AXWordLocator.flip(bounds, primaryHeight: primaryHeight))
    }
}
