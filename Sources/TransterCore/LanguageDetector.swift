import NaturalLanguage

public protocol LanguageDetecting: Sendable {
    func dominantLanguage(for text: String) -> Locale.Language?
}
public struct LanguageDetector: LanguageDetecting {
    public init() {}
    public func dominantLanguage(for text: String) -> Locale.Language? {
        NLLanguageRecognizer.dominantLanguage(for: text).map { Locale.Language(identifier: $0.rawValue) }
    }
    public static func matches(_ language: Locale.Language?, _ target: Locale.Language) -> Bool {
        guard let language, language.languageCode == target.languageCode else { return false }
        return target.languageCode?.identifier != "zh" || language.script == target.script
    }
}
