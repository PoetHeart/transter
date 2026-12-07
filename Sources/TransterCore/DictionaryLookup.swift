import Foundation
import CoreServices

public enum IdentifierWordSplitter {
    public static func phrase(_ word: String) -> String {
        let parts = word.replacingOccurrences(of: "([A-Z])([A-Z][a-z])", with: "$1 $2", options: .regularExpression)
            .replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression)
            .split { $0 == "_" || $0 == "-" || $0 == " " }
        guard parts.count > 1 else { return word }
        return parts.map { $0 == $0.uppercased() ? String($0) : $0.lowercased() }.joined(separator: " ")
    }
}

public protocol DictionaryLookingUp: Sendable {
    func lookup(_ word: String) -> String?
}

public struct SystemDictionaryLookup: DictionaryLookingUp {
    public init() {}
    public func lookup(_ word: String) -> String? {
        guard let entry = DCSCopyTextDefinition(nil, word as CFString, CFRange(location: 0, length: word.utf16.count)) else { return nil }
        return DictionaryEntryParser.parse(entry.takeRetainedValue() as String, word: word)
    }
}

public enum DictionaryEntryParser {
    public static func parse(_ entry: String, word: String) -> String? {
        let text = entry.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let head = text.split(whereSeparator: { $0.isWhitespace || $0 == "|" }).first,
              head.caseInsensitiveCompare(word) == .orderedSame,
              word.range(of: #"^[a-zA-Z]+$"#, options: .regularExpression) != nil else { return nil }
        let fields = text.components(separatedBy: "|")
        let body = fields.count >= 3 ? fields.dropFirst(2).joined(separator: " ") : String(text.dropFirst(head.count))
        var senses: [String] = []
        for part in body.components(separatedBy: CharacterSet(charactersIn: "①②③④⑤⑥⑦⑧⑨⑩⑪⑫⑬⑭⑮⑯⑰⑱⑲⑳")) {
            let clean = (part.components(separatedBy: "▸").first ?? "")
                .replacingOccurrences(of: #"\([^)]*\)|‹[^›]*›|«[^»]*»"#, with: "", options: .regularExpression)
            if let range = clean.range(of: #"\p{Han}+(?:[、，,…]*\p{Han}+)*"#, options: .regularExpression) {
                let phrase = clean[range]
                let gloss = phrase.count > 36 ? String(phrase.prefix(35)) + "…" : String(phrase)
                if !senses.contains(gloss) { senses.append(gloss) }
            }
            if senses.count == 3 { break }
        }
        guard !senses.isEmpty else { return nil }
        var prefix = ""
        if fields.count >= 3 {
            for label in ["AmE", "BrE"] {
                if let range = fields[1].range(of: label + #"\s+[^,|]+"#, options: .regularExpression) {
                    let ipa = fields[1][range].dropFirst(label.count).trimmingCharacters(in: .whitespaces)
                    prefix = "/\(ipa)/ "
                    break
                }
            }
        }
        return prefix + senses.joined(separator: "；")
    }
}
