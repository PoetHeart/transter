import Foundation
import NaturalLanguage
import TransterCore

public actor OfflineDictionary: DictionaryLookingUp {
    private let url: URL?
    private let useSystem: Bool
    private var opened = false
    private var connection: DictionaryDatabase?
    private var database: DictionaryDatabase? {
        if !opened {
            connection = url.flatMap(DictionaryDatabase.init(url:))
            opened = true
        }
        return connection
    }
    private var analyzer: NLTagger?
    // Only standalone entries are cached. Each occurrence gets its own phrase and sense ranking.
    private let entries = LRUCache<String, DictionaryEntry>(capacity: 512)
    var cachedCount: Int { entries.count }

    public func releaseCaches(critical: Bool) {
        entries.trim(to: critical ? 0 : 128)
        connection?.releaseCachedPages()
        if critical {
            analyzer = nil
            connection = nil
            opened = false
        }
    }

    public init(url: URL? = Bundle.main.url(forResource: "English", withExtension: "sqlite"), useSystem: Bool = true) {
        self.url = url
        self.useSystem = useSystem
    }

    public func lookup(_ word: String, context: WordContext?) -> DictionaryEntry? {
        let token = word.replacingOccurrences(of: "’", with: "'")
        guard !Task.isCancelled, !token.isEmpty, token.count <= 128 else { return nil }
        let analysis = analyze(token, in: context)
        guard !Task.isCancelled else { return nil }
        var value = baseEntry(token, detected: analysis.lemma)
        if let context, !Task.isCancelled {
            value.matchedPhrase = matchPhrase(token, lemma: value.lemma, context: context)
            StudyLexicon.rank(&value, context: context, part: analysis.part)
        }
        guard !Task.isCancelled, !value.senses.isEmpty || value.matchedPhrase != nil else { return nil }
        return value
    }

    private func baseEntry(_ word: String, detected: String?) -> DictionaryEntry {
        let key = word + "\0" + (detected ?? "")
        if let hit = entries.get(key) { return hit }
        let isName = StudyLexicon.isExclusiveName(word)
        let exact = database?.record(word)
        let folded = word.lowercased()
        var lemma: String?
        if StudyLexicon.name(word) == nil, !word.contains(" "), !word.contains("-"), word.uppercased() != word {
            let candidates = [detected, exact?.lemma, database?.uniqueLemma(for: word)]
            lemma = candidates.compactMap { $0?.lowercased() }.first {
                !$0.isEmpty && $0 != folded && (database?.record($0) != nil || !StudyLexicon.seed($0, lemma: nil).senses.isEmpty)
            }
        }
        var value = StudyLexicon.seed(word, lemma: lemma)
        if !isName {
            let pluralOrVerb = lemma != nil && (exact?.exchange.contains("1:s3") == true || exact?.exchange.contains("1:3s") == true)
            if !pluralOrVerb, let raw = exact?.entry { value.merge(raw) }
            if let lemma {
                // Keep the inflected entry first. For "training", noun senses like "火车"
                // belong only to the root; a participle inherits its verb senses.
                var root = StudyLexicon.seed(lemma, lemma: nil)
                if let row = database?.record(lemma) { root.merge(row.entry) }
                if useSystem, !Task.isCancelled, let supplement = SystemDictionaryLookup().lookup(lemma) {
                    root.merge(supplement)
                }
                let isVerbForm = folded.hasSuffix("ing") || folded.hasSuffix("ed") ||
                    (exact?.exchange.contains("1:p") == true || exact?.exchange.contains("1:d") == true)
                if isVerbForm, root.senses.contains(where: { $0.part == .verb }) {
                    root.senses.removeAll { $0.part != .verb && $0.part != .term }
                }
                value.merge(root)
                value.forms = root.forms
            }
            if pluralOrVerb, let raw = exact?.entry {
                let forms = value.forms
                value.merge(raw)
                value.forms = forms
            }
            if useSystem, !Task.isCancelled {
                if let supplement = SystemDictionaryLookup().lookup(word) { value.merge(supplement) }
            }
            // The legacy source mixes unrelated glosses with the ML term in these entries.
            if ["overfit", "overfitting", "underfit", "underfitting"].contains(folded) {
                value.senses.removeAll { !["过拟合", "欠拟合"].contains($0.meaning) }
            }
            if folded == "runs" { value.senses.removeAll { ["顺串", "泻肚子"].contains($0.meaning) } }
            value.senses = value.senses.filter { $0.part != .other } + value.senses.filter { $0.part == .other }
        }
        if !Task.isCancelled {
            entries.set(value, for: key)
        }
        return value
    }

    private func matchPhrase(_ word: String, lemma: String?, context: WordContext) -> BilingualText? {
        let phrases = context.phrases(containing: word)
        let base = lemma.map { context.phrases(containing: $0) } ?? phrases
        for i in phrases.indices {
            if Task.isCancelled { break }
            for key in phrases[i] == base[i] ? [phrases[i]] : [phrases[i], base[i]] {
                if let meaning = StudyLexicon.phrase(key) { return .init(key, meaning) }
                if let row = database?.record(key), let first = row.entry.senses.first {
                    return .init(row.word, first.meaning)
                }
                // The pointer can be on "account" in "took into account". Only promote
                // a normalised neighbour when the resulting phrase is curated.
                if let space = key.firstIndex(of: " "),
                   let root = database?.record(String(key[..<space]))?.lemma {
                    let normalized = root.lowercased() + key[space...]
                    if let meaning = StudyLexicon.phrase(normalized) { return .init(normalized, meaning) }
                }
            }
        }
        return nil
    }

    private func analyze(_ word: String, in context: WordContext?) -> (lemma: String?, part: PartOfSpeech?) {
        guard word.range(of: #"^[A-Za-z]+(?:'s)?$"#, options: .regularExpression) != nil,
              StudyLexicon.name(word) == nil else { return (nil, nil) }
        let before = context?.before ?? []
        let tagger = analyzer ?? NLTagger(tagSchemes: [.lemma, .lexicalClass])
        analyzer = tagger
        let text = (before + [word] + (context?.after ?? [])).joined(separator: " ")
        tagger.string = text
        defer { tagger.string = nil }
        tagger.setLanguage(.english, range: text.startIndex..<text.endIndex)
        let index = text.index(text.startIndex, offsetBy: before.reduce(0) { $0 + $1.count + 1 })
        let lemma = tagger.tag(at: index, unit: .word, scheme: .lemma).0?.rawValue
        let tag = tagger.tag(at: index, unit: .word, scheme: .lexicalClass).0?.rawValue
        return (lemma, tag.map(PartOfSpeech.init(label:)))
    }
}
