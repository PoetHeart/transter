import CoreServices
import Foundation
import TransterCore

public struct SystemDictionaryLookup: DictionaryLookingUp {
    public init() {}

    public func lookup(_ word: String) -> String? {
        guard let entry = DCSCopyTextDefinition(nil, word as CFString, CFRange(location: 0, length: word.utf16.count)) else {
            return nil
        }
        return DictionaryEntryParser.parse(entry.takeRetainedValue() as String, word: word)
    }
}
