import Foundation

public actor TranslationCache {
    private struct Key: Hashable {
        let text: String
        let target: String
        init(_ text: String, _ target: String) {
            self.text = TranslationCache.normalize(text)
            self.target = target
        }
    }
    public static func normalize(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
    private var values: [Key: String] = [:]
    private var order: [Key] = []
    public init() {}
    public var count: Int { values.count }
    public func get(_ text: String, target: String) -> String? {
        let key = Key(text, target)
        guard let value = values[key] else { return nil }
        touch(key)
        return value
    }
    public func set(_ value: String, for text: String, target: String) {
        let key = Key(text, target)
        values[key] = value
        touch(key)
        if order.count > 500 { values.removeValue(forKey: order.removeFirst()) }
    }
    private func touch(_ key: Key) {
        order.removeAll { $0 == key }
        order.append(key)
    }
    public func clear() { values.removeAll(); order.removeAll() }
}
