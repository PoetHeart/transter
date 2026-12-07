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
    // Nodes are exclusively owned by this actor. The dictionary retains each node.
    private final class Node {
        let key: Key
        var value: String
        weak var older: Node?
        weak var newer: Node?
        init(_ key: Key, _ value: String) {
            self.key = key
            self.value = value
        }
    }
    private var values: [Key: Node] = [:]
    private var oldest: Node?
    private var newest: Node?
    private var observers: [UUID: AsyncStream<Int>.Continuation] = [:]

    public func counts() -> AsyncStream<Int> {
        let id = UUID()
        let (stream, sink) = AsyncStream<Int>.makeStream(bufferingPolicy: .bufferingNewest(1))
        observers[id] = sink
        sink.yield(count)
        sink.onTermination = { [weak self] _ in Task { await self?.removeObserver(id) } }
        return stream
    }
    private func removeObserver(_ id: UUID) { observers[id] = nil }
    private func countChanged() { for sink in observers.values { sink.yield(count) } }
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
                let node = Node(record.key, record.value)
                values[record.key] = node
                node.older = newest
                newest?.newer = node
                newest = node
                if oldest == nil { oldest = node }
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
        var records: [Record] = []
        var cursor = oldest
        while let node = cursor {
            records.append(Record(key: node.key, value: node.value))
            cursor = node.newer
        }
        try FileManager.default.createDirectory(at: storageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(records).write(to: storageURL, options: .atomic)
    }
    public var count: Int { values.count }
    public func get(_ text: String, target: String) -> String? {
        let key = Key(text, target)
        guard let node = values[key] else { return nil }
        promote(node)
        return node.value
    }
    public func set(_ value: String, for text: String, target: String) {
        let key = Key(text, target)
        if let node = values[key] {
            node.value = value
            promote(node)
        } else {
            let node = Node(key, value)
            values[key] = node
            append(node)
            if values.count > 5000, let victim = oldest {
                oldest = victim.newer
                oldest?.older = nil
                values[victim.key] = nil
            } else { countChanged() }
        }
        scheduleWrite()
    }
    private func promote(_ node: Node) {
        guard node !== newest else { return }
        if node === oldest { oldest = node.newer }
        node.older?.newer = node.newer
        node.newer?.older = node.older
        append(node)
    }
    private func append(_ node: Node) {
        node.older = newest
        node.newer = nil
        newest?.newer = node
        newest = node
        if oldest == nil { oldest = node }
    }
    public func clear() {
        oldest = nil
        newest = nil
        values.removeAll()
        countChanged()
        scheduleWrite()
    }
}
