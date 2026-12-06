import Foundation
import Translation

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

public struct AppleTranslator: Translator {
    public typealias LegacyTranslation = @Sendable ([String], Locale.Language, Locale.Language) async throws -> [String]
    public let id = "apple"
    private let detector: any LanguageDetecting
    private let legacy: LegacyTranslation
    public init(detector: any LanguageDetecting = LanguageDetector(), legacy: @escaping LegacyTranslation) {
        self.detector = detector
        self.legacy = legacy
    }
    public func translate(_ texts: [String], from source: Locale.Language?, to target: Locale.Language) async throws -> [String] {
        guard !texts.isEmpty else { return [] }
        guard let source = source ?? detector.dominantLanguage(for: texts.joined(separator: " ")) else {
            throw TranslationFailure.unidentifiedLanguage
        }
        if LanguageDetector.matches(source, target) { return texts }
        switch await LanguageAvailability().status(from: source, to: target) {
        case .installed:
            if #available(macOS 26, *) {
                return try await Self.batch(texts, session: TranslationSession(installedSource: source, target: target))
            }
            return try await legacy(texts, source, target)
        case .supported: throw TranslationFailure.languagePackNotInstalled(source: source, target: target)
        default: throw TranslationFailure.unsupportedLanguagePair
        }
    }
    public static func batch(_ texts: [String], session: TranslationSession) async throws -> [String] {
        let requests = texts.enumerated().map { TranslationSession.Request(sourceText: $0.element, clientIdentifier: String($0.offset)) }
        let responses = try await session.translations(from: requests)
        var result = [Int: String]()
        for item in responses {
            if let id = item.clientIdentifier.flatMap(Int.init) { result[id] = item.targetText }
        }
        return try texts.indices.map { index in
            guard let value = result[index] else { throw TranslationFailure.invalidResponse }
            return value
        }
    }
}
