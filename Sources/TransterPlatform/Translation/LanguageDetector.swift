import Foundation
import NaturalLanguage
import TransterCore

public struct LanguageDetector: LanguageDetecting {
    public init() {}

    public func dominantLanguage(for text: String) -> Locale.Language? {
        NLLanguageRecognizer.dominantLanguage(for: text).map { Locale.Language(identifier: $0.rawValue) }
    }

    public static func matches(_ language: Locale.Language?, _ target: Locale.Language) -> Bool {
        LanguageMatcher.matches(language, target)
    }
}
