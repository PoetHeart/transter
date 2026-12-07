import Foundation

public protocol LanguageDetecting: Sendable {
    func dominantLanguage(for text: String) -> Locale.Language?
}

public enum LanguageMatcher {
    public static func matches(_ language: Locale.Language?, _ target: Locale.Language) -> Bool {
        guard let language, language.languageCode == target.languageCode else { return false }
        return target.languageCode?.identifier != "zh" || language.script == target.script
    }
}

public protocol Translator: Sendable {
    var id: String { get }
    func translate(_ texts: [String], from source: Locale.Language?, to target: Locale.Language) async throws -> [String]
}

public enum TranslationFailure: LocalizedError {
    case languagePackNotInstalled(source: Locale.Language, target: Locale.Language)
    case unsupportedLanguagePair, unidentifiedLanguage, invalidResponse

    public var errorDescription: String? {
        switch self {
        case .languagePackNotInstalled: "请下载离线翻译语言包。"
        case .unsupportedLanguagePair: "系统不支持此语言组合。"
        case .unidentifiedLanguage: "无法识别原文语言。"
        case .invalidResponse: "翻译结果不完整。"
        }
    }
}

public protocol APIKeyStoring: Sendable {
    func read(account: String) throws -> String?
    func save(_ value: String, account: String) throws
}

public struct FallbackTranslator: Translator {
    let primary: any Translator
    let fallback: any Translator
    public var id: String { primary.id }

    public init(primary: any Translator, fallback: any Translator) {
        self.primary = primary
        self.fallback = fallback
    }

    public func translate(_ texts: [String], from source: Locale.Language?, to target: Locale.Language) async throws -> [String] {
        do { return try await primary.translate(texts, from: source, to: target) }
        catch is CancellationError { throw CancellationError() }
        catch {
            try Task.checkCancellation()
            return try await fallback.translate(texts, from: source, to: target)
        }
    }
}
