import Foundation

/// Only short, contiguous neighbours of the hit. Never serialised, sent to a translator or used as a cache key.
public struct WordContext: Sendable, Equatable {
    public let before: [String]
    public let after: [String]

    public init(in text: String, range: NSRange) {
        let source = text as NSString
        guard range.location >= 0, range.location <= source.length, range.length > 0,
              range.length <= source.length - range.location else {
            before = []
            after = []
            return
        }
        let start = max(0, range.location - 100)
        let end = NSMaxRange(range)
        let left = source.substring(with: NSRange(location: start, length: range.location - start))
        let right = source.substring(with: NSRange(location: end, length: min(100, source.length - end)))
        func allowed(_ c: Character) -> Bool {
            c.isASCII && (c.isLetter || c.isNumber || c == "-" || c == "'" || c == " " || c == "\t") || c == "’"
        }
        before = String(left.reversed().prefix(while: allowed).reversed()).split(whereSeparator: \.isWhitespace).suffix(6).map(String.init)
        after = right.prefix(while: allowed).split(whereSeparator: \.isWhitespace).prefix(6).map(String.init)
    }

    /// All 2–5 token phrases containing this exact occurrence. A repeated word elsewhere cannot match.
    package func phrases(containing word: String) -> [String] {
        let tokens = before + [word] + after
        let index = before.count
        var phrases: [String] = []
        for size in stride(from: min(5, tokens.count), through: 2, by: -1) {
            for start in max(0, index + 1 - size)...min(index, tokens.count - size) {
                phrases.append(tokens[start..<(start + size)].joined(separator: " ").lowercased())
            }
        }
        return phrases
    }
}

public enum PartOfSpeech: String, Codable, Sendable, CaseIterable {
    case noun = "n.", verb = "v.", adjective = "adj.", adverb = "adv.", preposition = "prep."
    case pronoun = "pron.", conjunction = "conj.", interjection = "int.", determiner = "det."
    case abbreviation = "缩写", term = "术语", phrase = "短语", other = "释义"

    package init(label: String) {
        switch label.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ". ")) {
        case "n", "noun", "pl", "名词", "名詞": self = .noun
        case "v", "vt", "vi", "verb", "transitive verb", "intransitive verb", "动词", "動詞": self = .verb
        case "a", "adj", "adjective", "形容词", "形容詞": self = .adjective
        case "ad", "adv", "adverb", "副词", "副詞": self = .adverb
        case "pronoun", "pron": self = .pronoun
        case "conjunction", "conj": self = .conjunction
        case "prep", "preposition": self = .preposition
        case "interjection", "interj", "int", "exclamation": self = .interjection
        case "article", "determiner", "det": self = .determiner
        case "abbreviation", "abbr": self = .abbreviation
        case "phrase", "phr": self = .phrase
        default: self = .other
        }
    }
}

public struct BilingualText: Equatable, Sendable, Codable {
    public let english: String
    public let chinese: String
    public init(_ english: String, _ chinese: String) {
        self.english = english
        self.chinese = chinese
    }
}

public struct DictionarySense: Equatable, Sendable, Codable {
    public let part: PartOfSpeech
    public let meaning: String
    public init(_ part: PartOfSpeech, _ meaning: String) {
        self.part = part
        self.meaning = meaning
    }
}

public struct DictionaryEntry: Equatable, Sendable {
    public let word: String
    public var lemma: String?
    public var american: String?
    public var british: String?
    public var phonetic: String?
    public var senses: [DictionarySense] = []
    public var forms: [String] = []
    public var phrases: [BilingualText] = []
    public var examples: [BilingualText] = []
    public var recommended: String?
    public var matchedPhrase: BilingualText?

    public init(word: String) { self.word = word }

    public mutating func add(_ part: PartOfSpeech, _ value: String) {
        let gloss = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !gloss.isEmpty, !senses.contains(where: {
            $0.meaning == gloss && ($0.part == part || part == .other || $0.part == .term)
        }) else { return }
        if part != .other { senses.removeAll { $0.part == .other && $0.meaning == gloss } }
        senses.append(.init(part, gloss))
    }

    public mutating func merge(_ other: DictionaryEntry) {
        if word.caseInsensitiveCompare(other.word) == .orderedSame {
            american = american ?? other.american
            british = british ?? other.british
            phonetic = phonetic ?? other.phonetic
        }
        for sense in other.senses { add(sense.part, sense.meaning) }
        for example in other.examples where !examples.contains(where: { $0.english == example.english }) && examples.count < 3 {
            examples.append(example)
        }
        for form in other.forms where !forms.contains(form) { forms.append(form) }
    }

    public var pronunciation: String? {
        let values = [american.map { "美 /\($0)/" }, british.map { "英 /\($0)/" }].compactMap { $0 }
        return values.isEmpty ? phonetic.map { "/\($0)/" } : values.joined(separator: "  ")
    }

    public struct Group: Equatable, Sendable {
        public let part: PartOfSpeech
        public var meanings: [String]
    }

    public var groups: [Group] {
        var result: [Group] = []
        for sense in senses {
            if let i = result.firstIndex(where: { $0.part == sense.part }) {
                result[i].meanings.append(sense.meaning)
            } else {
                result.append(.init(part: sense.part, meanings: [sense.meaning]))
            }
        }
        return result
    }

    /// Keep a text representation for the existing copy shortcut and the local word book.
    public var translation: String {
        var rows: [String] = []
        if let matchedPhrase { rows.append(matchedPhrase.english + "  " + matchedPhrase.chinese) }
        if let recommended { rows.append("当前语境  " + recommended) }
        for group in groups {
            rows.append((group.part == .other ? "" : group.part.rawValue + " ") + group.meanings.joined(separator: "；"))
        }
        return rows.joined(separator: "\n")
    }
}

public protocol DictionaryLookingUp: Sendable {
    func lookup(_ word: String, context: WordContext?) async -> DictionaryEntry?
}
