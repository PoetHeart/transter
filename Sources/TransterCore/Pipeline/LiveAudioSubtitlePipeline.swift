import Foundation

public struct TranscriptSegment: Sendable {
    public let text: String
    public let isFinal: Bool
    public init(_ text: String, isFinal: Bool) { self.text = text; self.isFinal = isFinal }
}

public struct SubtitleEntry: Identifiable, Sendable {
    public let id = UUID()
    public let original: String
    public fileprivate(set) var translation: String?
    public let isFinal: Bool
}

public actor LiveAudioSubtitlePipeline {
    private var entries: [SubtitleEntry] = []
    private let translator: any Translator
    private let cache: TranslationCache
    private let source: String
    private let target: String
    public init(translator: any Translator, cache: TranslationCache, source: String, target: String) {
        self.translator = translator
        self.cache = cache
        self.source = source
        self.target = target
    }

    public func receive(_ segment: TranscriptSegment) -> [SubtitleEntry] {
        let text = TranslationCache.normalize(segment.text)
        guard !text.isEmpty else { return entries }
        if entries.last?.isFinal == false { entries.removeLast() }
        let entry = SubtitleEntry(original: text, isFinal: segment.isFinal)
        entries.append(entry)
        entries = Array(entries.suffix(3))
        return entries
    }

    public func translate(_ entry: SubtitleEntry, update: @MainActor @Sendable ([SubtitleEntry]) -> Void) async throws {
        guard entry.isFinal, entry.translation == nil else { return }
        let text = entry.original
        let namespace = "subtitle/\(translator.id)/\(source)/\(target)"
        let translated: String
        if let cached = await cache.get(text, target: namespace) { translated = cached }
        else {
            let values = try await translator.translate([text], from: Locale.Language(identifier: source), to: Locale.Language(identifier: target))
            guard let first = values.first else { throw TranslationFailure.invalidResponse }
            translated = first
            try Task.checkCancellation()
            await cache.set(first, for: text, target: namespace)
        }
        if let i = entries.firstIndex(where: { $0.id == entry.id }) {
            entries[i].translation = translated
            await update(entries)
        }
    }
}
