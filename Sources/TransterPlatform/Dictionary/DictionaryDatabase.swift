import Foundation
import SQLite3
import TransterCore

/// Owned exclusively by OfflineDictionary. Opening read-only prevents side files in the signed app.
final class DictionaryDatabase {
    struct Record {
        let word: String
        let phonetic: String
        let translation: String
        let exchange: String

        var lemma: String? {
            exchange.split(separator: "/").first { $0.hasPrefix("0:") }.map { String($0.dropFirst(2)) }
        }

        var entry: DictionaryEntry {
            var entry = DictionaryEntry(word: word)
            if !phonetic.isEmpty, phonetic.count <= 60,
               phonetic.range(of: #"[\p{Han}|<>]"#, options: .regularExpression) == nil {
                entry.phonetic = phonetic
            }
            for pair in exchange.split(separator: "/") {
                let elements = pair.split(separator: ":", maxSplits: 1)
                guard elements.count == 2, ["p","d","i","3","s","r","t"].contains(elements[0]) else { continue }
                let form = String(elements[1])
                if form != word && !entry.forms.contains(form) { entry.forms.append(form) }
            }
            for line in translation.split(separator: "\n") {
                var text = String(line).trimmingCharacters(in: .whitespaces)
                var part: PartOfSpeech = word.contains(" ") ? .phrase : .other
                if let label = text.range(of: #"^(?:n|v|vt|vi|a|ad|adj|adv|pl|pron|conj|interj|int|prep|abbr|det|phr)\.\s*"#, options: .regularExpression) {
                    part = PartOfSpeech(label: String(text[label]))
                    text.removeSubrange(label)
                }
                // Cross references such as "go的过去式" are resolved via the lemma, not shown as definitions.
                if text.range(of: #"^[a-zA-Z '-]+的(?:过去|现在|复数|第三人称|比较级|最高级)"#, options: .regularExpression) != nil { continue }
                text = text.replacingOccurrences(of: #"[（(][^()（）]*(?:形式|复数|现在分词|过去分词|过去式|第三人称单数)\s*[）)]"#, with: "", options: .regularExpression)
                let domain = text.range(of: #"^\[[^\]]{1,5}\]\s*"#, options: .regularExpression)
                if let domain {
                    text.removeSubrange(domain)
                    if part == .other { part = .term }
                }
                for value in text.components(separatedBy: CharacterSet(charactersIn: ",;；，")) {
                    let cleaned = value.trimmingCharacters(in: .whitespaces)
                    guard cleaned.range(of: #"\p{Han}"#, options: .regularExpression) != nil,
                          !cleaned.hasPrefix("DOS内部命令") else { continue }
                    if part == .term && entry.senses.contains(where: { $0.meaning == cleaned }) { continue }
                    entry.add(part, cleaned)
                }
            }
            return entry
        }
    }

    private let connection: OpaquePointer
    private let entries: OpaquePointer
    private let forms: OpaquePointer

    init?(url: URL) {
        var handle: OpaquePointer?
        var first: OpaquePointer?
        var second: OpaquePointer?
        guard sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db = handle,
              sqlite3_prepare_v2(db, "SELECT word, phonetic, translation, exchange FROM entries WHERE word = ?", -1, &first, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, "SELECT lemma FROM forms WHERE form = ? ORDER BY lemma LIMIT 2", -1, &second, nil) == SQLITE_OK,
              let first, let second else {
            sqlite3_finalize(first)
            sqlite3_finalize(second)
            sqlite3_close(handle)
            return nil
        }
        connection = db
        entries = first
        forms = second
    }

    deinit {
        sqlite3_finalize(entries)
        sqlite3_finalize(forms)
        sqlite3_close(connection)
    }

    func releaseCachedPages() {
        sqlite3_db_release_memory(connection)
    }

    private func read<T>(_ query: OpaquePointer, key: String, result: () -> T?) -> T? {
        key.withCString { buffer -> T? in
            defer {
                sqlite3_reset(query)
                sqlite3_clear_bindings(query)
            }
            guard sqlite3_bind_text(query, 1, buffer, -1, nil) == SQLITE_OK, sqlite3_step(query) == SQLITE_ROW else { return nil }
            return result()
        }
    }

    func record(_ word: String) -> Record? {
        read(entries, key: word) {
            func column(_ i: Int32) -> String { sqlite3_column_text(entries, i).map { String(cString: $0) } ?? "" }
            return Record(word: column(0), phonetic: column(1), translation: column(2), exchange: column(3))
        }
    }

    func uniqueLemma(for word: String) -> String? {
        read(forms, key: word) {
            guard let value = sqlite3_column_text(forms, 0) else { return nil }
            let lemma = String(cString: value)
            return sqlite3_step(forms) == SQLITE_DONE ? lemma : nil
        }
    }
}
