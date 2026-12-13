import Foundation
import Testing
import TransterCore
import TransterPlatform

@Test func cacheEviction() async {
    let cache = TranslationCache(storageURL: nil)
    for i in 0..<5000 { await cache.set(String(i), for: "row \(i)", target: "zh") }
    #expect(await cache.get(" row   0", target: "zh") == "0")
    await cache.set("extra", for: "extra", target: "zh")
    #expect(await cache.count == 5000)
    #expect(await cache.get("row 1", target: "zh") == nil)
    #expect(await cache.get("row 0", target: "zh") == "0")
    #expect(await cache.get("row 0", target: "ja") == nil)
    await cache.clear()
    #expect(await cache.count == 0)
}
@Test func detectsLanguageAndScript() {
    let detector = LanguageDetector()
    for (text, code) in [("今天的天气很好，我们一起去图书馆学习吧。","zh-Hans"),("The library is open every morning.","en"),("今日は図書館に行って本を読みます。","ja")] {
        #expect(LanguageDetector.matches(detector.dominantLanguage(for: text), Locale.Language(identifier: code)))
    }
    #expect(!LanguageDetector.matches(Locale.Language(identifier: "zh-Hant"), Locale.Language(identifier: "zh-Hans")))
}

@Test func dictionaryAndIdentifiers() {
    for (input, expected) in [("fetchUserProfile","fetch user profile"),("HTTPRequestURL","HTTP request URL"),("userID","user ID"),("max_retry_count","max retry count"),("read-only","read only")] {
        #expect(IdentifierWordSplitter.phrase(input) == expected)
    }
    #expect(DictionaryEntryParser.entry("瞤 rún （瞤）〈文〉①动 眼皮跳动。", word: "run") == nil)
    #expect(DictionaryEntryParser.entry("runner noun 跑者", word: "run") == nil)
    #expect(SystemDictionaryLookup().lookup("run")?.translation.contains("眼皮") != true)
    let entry = "Architecture | BrE UK, AmE US | noun ① (design) 建筑学 jiànzhùxué ‹building›▸ this building 这座建筑 ② 建筑风格 ③ 结构 ④ 体系结构"
    let value = DictionaryEntryParser.entry(entry, word: "architecture")
    #expect(value?.american == "US" && value?.british == "UK")
    #expect(value?.translation == "n. 建筑学；建筑风格；结构；体系结构")
}

@Test func cacheRestoresFromDisk() async throws {
    let url = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    let cache = TranslationCache(storageURL: url)
    await cache.set("词", for: "word", target: "zh-Hans")
    try await cache.flush()
    #expect(await TranslationCache(storageURL: url).get("word", target: "zh-Hans") == "词")
}

@Test func dictionaryKeepsPunctuationAndBoundsSingleSenses() {
    let phrase = "列出、列举，逐一…说明"
    #expect(DictionaryEntryParser.entry("list verb " + phrase + " ▸ example 例子", word: "list")?.translation == "v. " + phrase)
    let long = String(repeating: "单", count: 50)
    #expect(DictionaryEntryParser.entry("one noun ① " + long + " ② 一个", word: "one")?.translation
            == "n. " + String(long.prefix(35)) + "…；一个")
}

@Test func oldCacheOrderSurvivesPromotionReloadAndClear() async throws {
    let url = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    let records = (0..<5000).map { ["key": ["text": String($0), "target": "ja"], "value": "old"] as [String: Any] }
    try JSONSerialization.data(withJSONObject: records).write(to: url)
    let cache = TranslationCache(storageURL: url)
    _ = await cache.get("0", target: "ja")
    await cache.set("updated", for: "1", target: "ja")
    try await cache.flush()
    let restored = TranslationCache(storageURL: url)
    await restored.set("new", for: "5000", target: "ja")
    #expect(await restored.get("2", target: "ja") == nil)
    #expect(await restored.get("0", target: "ja") == "old")
    #expect(await restored.get("1", target: "ja") == "updated")
    var counts = await restored.counts().makeAsyncIterator()
    let count5000 = await counts.next()
    #expect(count5000 == 5000)
    await restored.clear()
    let count0 = await counts.next()
    #expect(count0 == 0)
    try await restored.flush()
    #expect(await TranslationCache(storageURL: url).count == 0)
}
