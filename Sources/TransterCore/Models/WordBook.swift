import Foundation

/// A deliberate snapshot of the selected word, independent of translation cache eviction.
/// Do not save the originating text, phrase matches, app name or the user's screen position.
public struct SavedWord: Codable, Identifiable, Equatable, Sendable {
    public let word: String
    public let pronunciation: String?
    public let meaning: String
    public let examples: [BilingualText]
    public var id: String { Self.key(for: word) }

    public static func key(for word: String) -> String {
        StudyLexicon.name(word) == nil ? HoverWordCacheKey.normalize(word) : word
    }

    public init(word: String, translation: String, entry: DictionaryEntry? = nil) {
        self.word = word
        pronunciation = entry?.pronunciation
        examples = entry?.examples ?? []
        var value = entry
        value?.matchedPhrase = nil
        value?.recommended = nil
        if let value, !value.senses.isEmpty { meaning = value.translation }
        else { meaning = entry?.matchedPhrase?.chinese ?? translation }
    }

    public func matches(_ search: String) -> Bool {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty || word.localizedCaseInsensitiveContains(query) || meaning.localizedCaseInsensitiveContains(query)
    }
}

public actor WordBookStore {
    private let url: URL
    private var cache: [SavedWord]?

    public init(url: URL = URL.applicationSupportDirectory.appending(path: "Transter/words.json")) { self.url = url }

    public func load() throws -> [SavedWord] {
        if let cache { return cache }
        if !FileManager.default.fileExists(atPath: url.path) { return [] }
        let words = try JSONDecoder().decode([SavedWord].self, from: Data(contentsOf: url))
        cache = words
        return words
    }

    public func toggle(_ word: SavedWord) throws -> [SavedWord] {
        var words = try load()
        if let index = words.firstIndex(where: { $0.id == word.id }) {
            words.remove(at: index)
        } else { words.insert(word, at: 0) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(words).write(to: url, options: .atomic)
        cache = words
        return words
    }
}
