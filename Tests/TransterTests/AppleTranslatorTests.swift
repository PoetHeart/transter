import Foundation
import Synchronization
import Testing
import Translation
@testable import TransterCore
@testable import TransterPlatform

@Test func installedPairsAreReusedAndFailuresInvalidateOnlyTheirPair() async throws {
    let checks = Mutex(0)
    let sessions = Mutex(0)
    let translator = AppleTranslator(availability: { _, _ in
        checks.withLock { count in
            count += 1
            return count == 1 ? .supported : .installed
        }
    }, makeBatch: { _, _ in
        sessions.withLock { $0 += 1 }
        return { texts in
            if texts == ["fail"] { throw TranslationFailure.invalidResponse }
            return texts
        }
    })
    let en = Locale.Language(identifier: "en")
    let ja = Locale.Language(identifier: "ja")
    let zh = Locale.Language(identifier: "zh-Hans")

    await #expect(throws: TranslationFailure.self) { try await translator.translate(["first"], from: en, to: ja) }
    for target in [ja, ja, zh] {
        #expect(try await translator.translate(["next"], from: en, to: target) == ["next"])
    }
    #expect(checks.withLock { $0 } == 3)
    #expect(sessions.withLock { $0 } == 2)
    await #expect(throws: TranslationFailure.self) { try await translator.translate(["fail"], from: en, to: ja) }
    _ = try await translator.translate(["healthy"], from: en, to: zh)
    #expect(checks.withLock { $0 } == 3)
    _ = try await translator.translate(["retry"], from: en, to: ja)
    #expect(checks.withLock { $0 } == 4)
    #expect(sessions.withLock { $0 } == 3)
}

@Test func releasedTranslationSessionIsRecreatedOnDemand() async throws {
    let sessions = Mutex(0)
    let translator = AppleTranslator(availability: { _, _ in .installed }, makeBatch: { _, _ in
        sessions.withLock { $0 += 1 }
        return { $0 }
    })
    for _ in 0..<2 {
        let result = try await translator.translate(["Ready"], from: .init(identifier: "en"), to: .init(identifier: "ja"))
        #expect(result == ["Ready"])
        await translator.releaseIdleSessions()
    }
    #expect(sessions.withLock { $0 } == 2)
}
