import Foundation
import Testing
@testable import TransterCore
@testable import TransterPlatform

private struct Keys: APIKeyStoring {
    func read(account: String) throws -> String? { "mock" }
    func save(_ value: String, account: String) throws {}
}
private actor Echo: Translator {
    let id = "echo"
    var calls = 0
    func translate(_ texts: [String], from source: Locale.Language?, to target: Locale.Language) -> [String] {
        calls += 1
        return texts.map { "译" + $0 }
    }
}

@Test func modelResponseValidation() throws {
    #expect(try LLMTranslator.translations("[\"甲\",\"乙\"]", count: 2) == ["甲","乙"])
    #expect(try LLMTranslator.translations("```json\n[\"甲\"]\n```", count: 1) == ["甲"])
    for invalid in ["[]", "[1]", "[\" \"]", "Here is the translation"] {
        #expect(throws: (any Error).self) { try LLMTranslator.translations(invalid, count: 1) }
    }
}

@Test func modelHTTPAndTimeoutFallback() async throws {
    let fallback = Echo()
    for timeout in [false,true] {
        let llm = LLMTranslator(baseURL: "http://localhost:11434/v1", model: "mock", keys: Keys()) { request in
            let url = try #require(request.url)
            #expect(url.path == "/v1/chat/completions" && request.timeoutInterval == 12)
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer mock")
            let payload = try #require(request.httpBody)
            let body = try #require(try JSONSerialization.jsonObject(with: payload) as? [String:Any])
            #expect(body["model"] as? String == "mock")
            if timeout { throw URLError(.timedOut) }
            let data = Data(#"{"choices":[{"message":{"content":"[\"好\"]"}}]}"#.utf8)
            return (data, try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)))
        }
        let result = try await FallbackTranslator(primary: llm, fallback: fallback).translate(["ok"], from: nil, to: .init(identifier: "zh-Hans"))
        #expect(result == [timeout ? "译ok" : "好"])
    }
    #expect(await fallback.calls == 1)
}

@Test @MainActor func subtitleWindowAndReuse() async throws {
    let engine = Echo()
    let pipeline = LiveAudioSubtitlePipeline(translator: engine, cache: TranslationCache(storageURL: nil), source: "en-US", target: "zh-Hans")
    var rows = await pipeline.receive(TranscriptSegment("hel", isFinal: false))
    #expect(rows.count == 1 && rows[0].translation == nil && !rows[0].isFinal)
    #expect(await engine.calls == 0)
    for text in ["hello","two","three","hello"] {
        rows = await pipeline.receive(TranscriptSegment(text, isFinal: true))
        try await pipeline.translate(try #require(rows.last)) { rows = $0 }
    }
    #expect(rows.map(\.original) == ["two","three","hello"])
    #expect(rows.map(\.translation) == ["译two","译three","译hello"])
    #expect(await engine.calls == 3)
}

@Test func connectionTestUsesDraftKeyAndReportsHTTPStatus() async {
    let client = LLMTranslator(baseURL: "https://example.invalid/v1", model: "draft", apiKey: "draft-key", keys: Keys()) { request in
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer draft-key")
        let data = try #require(request.httpBody)
        let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(body["model"] as? String == "draft")
        #expect((body["messages"] as? [[String: String]])?.last?["content"] == #"["hello"]"#)
        let url = try #require(request.url)
        return (Data(), try #require(HTTPURLResponse(url: url, statusCode: 401, httpVersion: nil, headerFields: nil)))
    }
    do {
        _ = try await client.translate(["hello"], from: .init(identifier: "en"), to: .init(identifier: "zh-Hans"))
        Issue.record("Expected HTTP failure")
    } catch { #expect(error.localizedDescription.contains("401")) }
}

@Test func subtitleSuppressesOnlyRedundantUpdates() async throws {
    let pipeline = LiveAudioSubtitlePipeline(translator: Echo(), cache: TranslationCache(storageURL: nil),
                                             source: "en-US", target: "zh-Hans")
    let first = try #require(await pipeline.receiveIfChanged(.init("Thank you", isFinal: false)))
    #expect(await pipeline.receiveIfChanged(.init("Thank   you ", isFinal: false)) == nil)
    #expect(await pipeline.receiveIfChanged(.init(" ", isFinal: true)) == nil)
    #expect(await pipeline.receive(.init("Thank you", isFinal: false)).first?.id == first.first?.id)
    let final = TranscriptSegment("Thank you", isFinal: true, audioRange: 0..<1)
    let done = try #require(await pipeline.receiveIfChanged(final))
    #expect(done.count == 1 && done[0].isFinal)
    #expect(await pipeline.receiveIfChanged(final) == nil)
    let next = try #require(await pipeline.receiveIfChanged(.init("Thank you", isFinal: true, audioRange: 2..<3)))
    #expect(next.count == 2 && next[0].id != next[1].id)
    #expect(await pipeline.receiveIfChanged(.init("Thank you", isFinal: true))?.count == 3)
}
