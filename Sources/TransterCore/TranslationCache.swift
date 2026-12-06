import Foundation

public actor TranslationCache {
    private struct Key: Hashable, Codable {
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
    private struct Record: Codable {
        let key: Key
        let value: String
    }
    public static let defaultURL = URL.applicationSupportDirectory.appending(path: "Transter/translation_cache.json")
    private let storageURL: URL?
    private var pending: Task<Void, Never>?
    public init(storageURL: URL? = defaultURL) {
        self.storageURL = storageURL
        if let storageURL, let data = try? Data(contentsOf: storageURL),
           let records = try? JSONDecoder().decode([Record].self, from: data) {
            for record in records.suffix(5000) where values[record.key] == nil {
                order.append(record.key)
                values[record.key] = record.value
            }
        }
    }
    private func scheduleWrite() {
        guard storageURL != nil else { return }
        pending?.cancel()
        pending = Task {
            do { try await Task.sleep(for: .seconds(2)); try flush() }
            catch is CancellationError {}
            catch { NSLog("Transter 缓存保存失败：%@", error.localizedDescription) }
        }
    }
    public func flush() throws {
        pending?.cancel()
        pending = nil
        guard let storageURL else { return }
        let records = order.compactMap { key in values[key].map { Record(key: key, value: $0) } }
        try FileManager.default.createDirectory(at: storageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(records).write(to: storageURL, options: .atomic)
    }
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
        if order.count > 5000 { values.removeValue(forKey: order.removeFirst()) }
        scheduleWrite()
    }
    private func touch(_ key: Key) {
        order.removeAll { $0 == key }
        order.append(key)
    }
    public func clear() { values.removeAll(); order.removeAll(); scheduleWrite() }
}
