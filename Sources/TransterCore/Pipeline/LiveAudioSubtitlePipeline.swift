import Foundation

public struct TranscriptSegment: Sendable {
    public let text: String
    public let isFinal: Bool
    public let audioRange: Range<TimeInterval>?
    public init(_ text: String, isFinal: Bool, audioRange: Range<TimeInterval>? = nil) {
        self.text = text
        self.isFinal = isFinal
        self.audioRange = audioRange
    }
}

public struct SubtitleEntry: Identifiable, Sendable {
    public let id = UUID()
    public let original: String
    public fileprivate(set) var translation: String?
    public let isFinal: Bool
}

public actor LiveAudioSubtitlePipeline {
    private var entries: [SubtitleEntry] = []
    private var lastFinalRange: Range<TimeInterval>?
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
        receiveIfChanged(segment) ?? entries
    }

    public func receiveIfChanged(_ segment: TranscriptSegment) -> [SubtitleEntry]? {
        let text = TranslationCache.normalize(segment.text)
        guard !text.isEmpty else { return nil }
        if let last = entries.last, last.original == text, last.isFinal == segment.isFinal {
            // Distinct utterances can have identical text. Only deduplicate finals
            // when the recognizer also identifies the same span of audio.
            if !segment.isFinal || (segment.audioRange != nil && segment.audioRange == lastFinalRange) { return nil }
        }
        lastFinalRange = segment.isFinal ? segment.audioRange : nil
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
