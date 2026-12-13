import Foundation

/// Dictionary Services supplies plain text. Treat pronunciation fields as metadata, never as glosses.
public enum DictionaryEntryParser {
    private static let separators = CharacterSet(charactersIn: "①②③④⑤⑥⑦⑧⑨⑩⑪⑫⑬⑭⑮⑯⑰⑱⑲⑳\n")
    private static let labels = #"(?i)\b(?:intransitive verb|transitive verb|verb|noun|adjective|adverb|abbreviation|preposition|conjunction|pronoun|determiner|exclamation|phrase)\b|\b(?:n|v|vt|vi|adj|adv|a|ad|prep|abbr|pron|conj|int|det)\.(?=\s)|名詞|動詞|形容詞|副詞"#

    public static func entry(_ raw: String, word: String) -> DictionaryEntry? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard word.range(of: #"^[A-Za-z]+(?:[-'’ ][A-Za-z]+)*$"#, options: .regularExpression) != nil,
              text.prefix(word.count).caseInsensitiveCompare(word) == .orderedSame,
              let next = text.dropFirst(word.count).first, next.isWhitespace || next == "|" else { return nil }

        var result = DictionaryEntry(word: word)
        let fields = String(text.dropFirst(word.count)).components(separatedBy: "|")
        var body = ""
        for (i, field) in fields.enumerated() {
            if i % 2 == 1 {
                for (label, us) in [("AmE", true), ("BrE", false), ("美", true), ("英", false)] {
                    if let match = field.range(of: label + #"\s+[^,|\s]+"#, options: .regularExpression) {
                        let phonetic = String(field[match].dropFirst(label.count)).trimmingCharacters(in: .whitespaces)
                        if us { result.american = result.american ?? phonetic }
                        else { result.british = result.british ?? phonetic }
                    }
                }
            } else { body += " " + field }
        }
        // Some regional dictionaries place separate 美 and 英 columns before traditional Chinese.
        if fields.contains(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("英 ") }) {
            body = body.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? body
        }
        // Split before a new grammatical section even when it follows an example without spaces.
        body = body.replacingOccurrences(of: #"[A-Z]\.\s+(?=(?:(?:in)?transitive )?(?:noun|verb|adjective|adverb|preposition|pronoun|conjunction|determiner)\b)"#,
                                         with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"\s+\d{1,2}\s+(?=【|\p{Han})"#, with: "\n", options: .regularExpression)
        var part = PartOfSpeech.other
        for section in body.components(separatedBy: separators) {
            let pieces = section.components(separatedBy: "▸")
            var definition = pieces[0].replacingOccurrences(of: #"\([^)]*\)|‹[^›]*›|«[^»]*»|【[^】]*】"#, with: "", options: .regularExpression)
            if let label = definition.range(of: labels, options: .regularExpression) {
                part = PartOfSpeech(label: String(definition[label]))
                definition = String(definition[label.upperBound...])
            }
            for element in definition.components(separatedBy: CharacterSet(charactersIn: ";；")) {
                if let match = element.range(of: #"\p{Han}+(?:[、，,…]*\p{Han}+)*"#, options: .regularExpression) {
                    let value = String(element[match])
                    guard !["英", "美", "名词", "动词", "形容词", "副词"].contains(value) else { continue }
                    // A bilingual product description can begin with "这是 Apple …". The
                    // first run of Han characters in that sentence is not a definition.
                    if part == .other, ["这是", "这是一种", "这是一个", "一种", "一个", "是", "由", "用于"].contains(value) {
                        continue
                    }
                    result.add(part, value.count > 36 ? String(value.prefix(35)) + "…" : value)
                }
            }
            for example in pieces.dropFirst() where result.examples.count < 2 {
                let line = example.trimmingCharacters(in: .whitespacesAndNewlines)
                guard line.count <= 180, let boundary = line.range(of: #"[.!?]\s+(?=\p{Han})"#, options: .regularExpression),
                      line.last.map({ "。！？".contains($0) }) == true,
                      line.range(of: #"[‹«/…]|(?:\bsth\b|\bsb\b)"#, options: .regularExpression) == nil else { continue }
                let en = line[..<boundary.upperBound].trimmingCharacters(in: .whitespaces)
                guard en.split(separator: " ").count >= 3, AXWordLocator.isEnglishLine(en) else { continue }
                result.examples.append(.init(en, String(line[boundary.upperBound...])))
            }
        }
        return result.senses.isEmpty && result.pronunciation == nil ? nil : result
    }
}
