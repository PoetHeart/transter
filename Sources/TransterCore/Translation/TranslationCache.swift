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
    private let values = LRUCache<Key, String>(capacity: 5000)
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
    private var batch = CacheWriteBatch()
    private var dirty = false

    public init(storageURL: URL? = defaultURL) {
        self.storageURL = storageURL
        if let storageURL, let data = try? Data(contentsOf: storageURL),
           let records = try? JSONDecoder().decode([Record].self, from: data) {
            for record in records.suffix(5000) {
                values.set(record.value, for: record.key)
            }
        }
    }

    private func scheduleWrite() {
        guard storageURL != nil else { return }
        dirty = true
        batch.changed(at: .now)
        guard pending == nil else { return }
        pending = Task(priority: .utility) {
            while let deadline = batch.deadline, deadline > .now {
                do { try await Task.sleep(until: deadline, tolerance: .milliseconds(200), clock: .continuous) }
                catch { return }
            }
            guard !Task.isCancelled else { return }
            do { try flush() }
            catch { NSLog("Transter 缓存保存失败：%@", error.localizedDescription) }
        }
    }

    public func flush() throws {
        pending?.cancel()
        pending = nil
        batch = CacheWriteBatch()
        guard let storageURL, dirty else { return }
        let records = values.mapOldestFirst { Record(key: $0, value: $1) }
        try FileManager.default.createDirectory(at: storageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(records).write(to: storageURL, options: .atomic)
        dirty = false
    }

    public var count: Int { values.count }

    public func get(_ text: String, target: String) -> String? {
        get(Key(text, target))
    }

    private func get(_ key: Key) -> String? {
        let changedOrder = values.newestKey != key
        guard let value = values.get(key) else { return nil }
        // Keep recency for the next write or quit, without a timer on a read.
        if changedOrder { dirty = true }
        return value
    }

    public func set(_ value: String, for text: String, target: String) {
        let key = Key(text, target)
        guard get(key) != value else { return }
        let before = count
        values.set(value, for: key)
        if count != before { countChanged() }
        scheduleWrite()
    }

    public func clear() {
        values.trim(to: 0)
        countChanged()
        scheduleWrite()
    }
}

/// Coalesce bursts after two quiet seconds. Continuous subtitles still checkpoint.
struct CacheWriteBatch {
    private var limit: ContinuousClock.Instant?
    private(set) var deadline: ContinuousClock.Instant?

    mutating func changed(at now: ContinuousClock.Instant) {
        let last = limit ?? now.advanced(by: .seconds(15))
        limit = last
        deadline = min(last, now.advanced(by: .seconds(2)))
    }
}
