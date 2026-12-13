import CoreServices
import Foundation
import TransterCore

public struct SystemDictionaryLookup: Sendable {
    public init() {}

    public func lookup(_ word: String) -> DictionaryEntry? {
        guard let entry = DCSCopyTextDefinition(nil, word as CFString, CFRange(location: 0, length: word.utf16.count)) else {
            return nil
        }
        return DictionaryEntryParser.entry(entry.takeRetainedValue() as String, word: word)
    }
}
