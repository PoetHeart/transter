import Foundation
import Translation
import Synchronization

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

public actor AppleTranslator: Translator {
    public typealias LegacyTranslation = @Sendable ([String], Locale.Language, Locale.Language) async throws -> [String]
    public let id = "apple"
    private let detector: any LanguageDetecting
    typealias Batch = @Sendable ([String]) async throws -> [String]
    typealias Availability = @Sendable (Locale.Language, Locale.Language) async -> LanguageAvailability.Status
    private let availability: Availability
    private let makeBatch: @Sendable (Locale.Language, Locale.Language) -> Batch
    private struct Pair: Hashable {
        let source: Locale.Language
        let target: Locale.Language
    }
    private final class InstalledPair: Sendable {
        let translate: Batch
        init(_ translate: @escaping Batch) { self.translate = translate }
    }
    private var installed: [Pair: InstalledPair] = [:]

    // Access is exclusive: a batch takes the lease out of the slot before using the session.
    private struct SessionLease: @unchecked Sendable {
        let session: TranslationSession
    }

    public init(detector: any LanguageDetecting = LanguageDetector(), legacy: @escaping LegacyTranslation) {
        self.init(detector: detector, availability: { await LanguageAvailability().status(from: $0, to: $1) }) { source, target in
            if #available(macOS 26, *) {
                // Take exclusive ownership across await. Overlapping batches can use separate sessions.
                let slot = Mutex<SessionLease?>(nil)
                return { texts in
                    let lease = slot.withLock { idle in
                        defer { idle = nil }
                        return idle
                    } ?? SessionLease(session: TranslationSession(installedSource: source, target: target))
                    let result = try await Self.batch(texts, session: lease.session)
                    slot.withLock { $0 = lease }
                    return result
                }
            }
            return { try await legacy($0, source, target) }
        }
    }

    init(detector: any LanguageDetecting = LanguageDetector(), availability: @escaping Availability,
         makeBatch: @escaping @Sendable (Locale.Language, Locale.Language) -> Batch) {
        self.detector = detector
        self.availability = availability
        self.makeBatch = makeBatch
    }

    public func translate(_ texts: [String], from source: Locale.Language?, to target: Locale.Language) async throws -> [String] {
        guard !texts.isEmpty else { return [] }
        guard let source = source ?? detector.dominantLanguage(for: texts.joined(separator: " ")) else {
            throw TranslationFailure.unidentifiedLanguage
        }
        if LanguageDetector.matches(source, target) { return texts }
        let pair = Pair(source: source, target: target)
        let entry: InstalledPair
        if let cached = installed[pair] {
            entry = cached
        } else {
            switch await availability(source, target) {
            case .installed:
                entry = installed[pair] ?? InstalledPair(makeBatch(source, target))
                installed[pair] = entry
            case .supported: throw TranslationFailure.languagePackNotInstalled(source: source, target: target)
            default: throw TranslationFailure.unsupportedLanguagePair
            }
        }
        do {
            return try await entry.translate(texts)
        } catch {
            if installed[pair] === entry { installed.removeValue(forKey: pair) }
            throw error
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
