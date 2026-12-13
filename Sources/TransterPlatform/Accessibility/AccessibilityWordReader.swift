import ApplicationServices
import Foundation
import os
import TransterCore

public struct AccessibilityWordReader: AccessibilityWordReading {
    public init() {}
    public func locate(at point: CGPoint, granularity: HoverLookupGranularity) async -> LocatedWord? {
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                Self.queue.async {
                    continuation.resume(returning: Self.read(point, granularity: granularity) {
                        cancelled.withLock { $0 }
                    })
                }
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }
    private static let queue = DispatchQueue(label: "Transter.accessibility", qos: .userInitiated, attributes: .concurrent)
    private static func read(_ point: CGPoint, granularity: HoverLookupGranularity, cancelled: () -> Bool) -> LocatedWord? {
        guard !cancelled(), AXIsProcessTrusted() else { return nil }
        let primaryHeight = CGDisplayBounds(CGMainDisplayID()).height
        var position = AXWordLocator.flip(CGRect(origin: point, size: .zero), primaryHeight: primaryHeight).origin
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.4)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(position.x), Float(position.y), &hit) == .success,
              let element = hit, !cancelled() else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, pid != getpid() else { return nil }
        AXUIElementSetMessagingTimeout(element, 0.4)
        func attribute(_ name: String, _ parameter: CFTypeRef? = nil) -> CFTypeRef? {
            guard !cancelled() else { return nil }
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
        // Prefer a bounded AX read in document editors. Providers without ranged text
        // still use the original value/title path with a bounded local word search.
        var checkedValue = false
        var fullValue: String?
        func textHit(at index: Int) -> (text: String, local: NSRange, offset: Int)? {
            checkedValue = true
            if granularity == .word,
               let count = (attribute(kAXNumberOfCharactersAttribute) as? NSNumber)?.intValue,
               count > 512, let window = AXWordLocator.window(at: index, length: count) {
                var request = CFRange(location: window.location, length: window.length)
                if let arg = AXValueCreate(.cfRange, &request),
                   let text = attribute(kAXStringForRangeParameterizedAttribute, arg) as? String,
                   text.utf16.count == window.length {
                    // A valid slice with no word is conclusive even for a very long document.
                    guard let local = AXWordLocator.range(in: text, at: index - window.location) else { return nil }
                    if AXWordLocator.containsContext(local, in: window, length: count) {
                        return (text, local, window.location)
                    }
                }
            }
            fullValue = attribute(kAXValueAttribute) as? String
            guard let text = fullValue, let local = range(in: text, at: index) else { return nil }
            return (text, local, 0)
        }
        var character = CFRange()
        var bounds = CGRect.zero
        if let parameter = AXValueCreate(.cgPoint, &position),
           extract(attribute(kAXRangeForPositionParameterizedAttribute, parameter), .cfRange, &character),
           let (text, range, offset) = textHit(at: character.location) {
            var cfRange = CFRange(location: offset + range.location, length: range.length)
            if let arg = AXValueCreate(.cfRange, &cfRange),
               extract(attribute(kAXBoundsForRangeParameterizedAttribute, arg), .cgRect, &bounds),
               !bounds.isEmpty, bounds.insetBy(dx: -2, dy: -2).contains(position) {
                return LocatedWord(text: (text as NSString).substring(with: range), bounds: AXWordLocator.flip(bounds, primaryHeight: primaryHeight),
                                   context: granularity == .word ? WordContext(in: text, range: range) : nil)
            }
        }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard !cancelled(), let title = (attribute(kAXTitleAttribute) as? String)
                ?? (checkedValue ? fullValue : attribute(kAXValueAttribute) as? String),
              (granularity == .line ? AXWordLocator.lineRange(in: title, at: 0)?.length == title.utf16.count :
                title.utf16.count <= 64 && EnglishWordExtractor.ranges(in: title).first == title.startIndex..<title.endIndex),
              extract(attribute(kAXPositionAttribute), .cgPoint, &origin),
              extract(attribute(kAXSizeAttribute), .cgSize, &size) else { return nil }
        bounds = CGRect(origin: origin, size: size)
        guard bounds.contains(position) else { return nil }
        return LocatedWord(text: title, bounds: AXWordLocator.flip(bounds, primaryHeight: primaryHeight))
    }
}
