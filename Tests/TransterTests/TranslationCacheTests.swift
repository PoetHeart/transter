import Foundation
import Testing
import TransterCore

@Test func cacheEviction() async {
    let cache = TranslationCache()
    for i in 0..<500 { await cache.set(String(i), for: "row \(i)", target: "zh") }
    #expect(await cache.get(" row   0", target: "zh") == "0")
    await cache.set("extra", for: "extra", target: "zh")
    #expect(await cache.count == 500)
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
