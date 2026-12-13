import Foundation
import Testing
@testable import TransterCore
@testable import TransterPlatform

private func context(_ word: String, _ text: String) -> WordContext {
    .init(in: text, range: (text as NSString).range(of: word))
}

@Test func separatesPronunciationsExamplesAndParts() throws {
    let entry = try #require(DictionaryEntryParser.entry(
        "train | BrE treɪn, AmE treɪn | A. noun ① 火车 huǒchē; 地铁 dìtiě▸ We caught the train. 我们赶上了火车。B. transitive verb ① 培训; 训练 ② 瞄准",
        word: "train"))
    #expect(entry.groups.map(\.part) == [.noun, .verb])
    #expect(entry.senses.map(\.meaning) == ["火车","地铁","培训","训练","瞄准"])
    #expect(entry.examples == [.init("We caught the train.", "我们赶上了火车。")])
    let alternate = try #require(DictionaryEntryParser.entry(
        "covariance | 美 koˈvɛ | | 英 kǝuˈvɛ | n. 1 【統計學】 共分散 2 【數學】 協方差", word: "covariance"))
    #expect(alternate.senses.map(\.meaning) == ["共分散", "协方差"])
    #expect(alternate.american == "koˈvɛ" && alternate.british == "kǝuˈvɛ")
    #expect(DictionaryEntryParser.entry("瞤 rún 名 眼皮", word: "run") == nil)
    #expect(DictionaryEntryParser.entry("well-known | BrE wel | adjective 众所周知的", word: "well-known")?.senses.first?.part == .adjective)
}

@Test func contextIsBoundedAndContainsTheHoveredOccurrence() {
    let text = "😀 a bank account. We visited the river bank today! other text"
    let second = WordContext(in: text, range: (text as NSString).range(of: "bank", options: .backwards))
    #expect(second.before == ["We", "visited", "the", "river"])
    #expect(second.after == ["today"])
    let candidates = second.phrases(containing: "bank")
    #expect(candidates.contains("river bank"))
    #expect(!candidates.contains("bank account"))
    #expect(!candidates.contains("the river"))
    #expect(context("mean", "mean").phrases(containing: "mean").isEmpty)
    #expect(context("train", "a b c d e f g h train a b c d e f g h").before.count == 6)
    #expect(context("train", "word\ntrain and\ntest").before.isEmpty)
}

@Test func localRankingDoesNotLeakAcrossOccurrences() async throws {
    let dictionary = OfflineDictionary(url: nil, useSystem: false)
    for (word, sentence, expected) in [
        ("train","They train a model.","训练"), ("train","We take the train.","火车"),
        ("mean","What does it mean?","意思是"), ("mean","sample mean","均值"),
        ("bank","river bank","河岸"), ("bank","my bank account","银行"),
        ("run","run a business","经营"), ("run","run the program","运行")
    ] {
        let result = try #require(await dictionary.lookup(word, context: context(word, sentence)))
        #expect(result.recommended == expected)
        #expect(result.senses.first?.meaning == expected)
        #expect(result.senses.count > 1)
    }
    let neutral = try #require(await dictionary.lookup("mean", context: nil))
    #expect(neutral.recommended == nil && neutral.matchedPhrase == nil)
    #expect(Set(neutral.groups.map(\.part)) == [.noun,.verb,.adjective])
    let phrase = await dictionary.lookup("mean", context: context("mean", "root mean squared error"))
    #expect(phrase?.matchedPhrase == .init("root mean squared error", "均方根误差"))
    let take = await dictionary.lookup("into", context: context("into", "take into account"))
    #expect(take?.matchedPhrase?.chinese == "考虑到")
    #expect(take?.examples.first?.english.contains("account") == true)
    #expect(await dictionary.lookup("notawordxyz", context: nil) == nil)
}

@Test func technologyTermsAndCapitalisation() async {
    let dictionary = OfflineDictionary(url: nil, useSystem: false)
    for (word, expected) in [
        ("overfitting","过拟合"), ("covariance","协方差"), ("regularization","正则化"),
        ("tokenizer","分词器"), ("embedding","嵌入"), ("hyperparameter","超参数"),
        ("recall","召回率"), ("API","应用程序编程接口"), ("Git","分布式版本控制系统"),
        ("plug-in","插件"), ("backpropagation","反向传播"), ("gradient","梯度")
    ] {
        let result = await dictionary.lookup(word, context: nil)
        #expect(result?.senses.first?.meaning == expected)
    }
    #expect(await dictionary.lookup("git", context: nil) == nil)
    #expect(await dictionary.lookup("api", context: nil) == nil)
}

@Test func platformNamesAndProseFragments() async throws {
    #expect(DictionaryEntryParser.entry("ExampleKit\n这是 Apple 提供的界面工具。", word: "ExampleKit") == nil)
    let dictionary = OfflineDictionary(url: nil, useSystem: false)
    for (word, expected) in [("Xcode","苹果平台集成开发环境"), ("macOS","Mac 操作系统"),
                             ("SwiftUI","苹果的声明式界面框架"), ("Python","Python 编程语言")] {
        let result = try #require(await dictionary.lookup(word, context: nil))
        #expect(result.senses.first?.meaning == expected)
    }
    #expect(await dictionary.lookup("python", context: nil) == nil)
}

private let databaseURL: URL? = {
    if let file = ProcessInfo.processInfo.environment["TRANSTER_TEST_DICTIONARY"] { return URL(fileURLWithPath: file) }
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: ".build/Dictionary/English.sqlite")
    return FileManager.default.fileExists(atPath: url.path) ? url : nil
}()

@Test(.enabled(if: databaseURL != nil)) func packagedDictionaryWorksWithoutSystemOrNetwork() async throws {
    let dictionary = OfflineDictionary(url: databaseURL, useSystem: false)
    for (word, root) in [("studies","study"),("studying","study"),("ran","run"),("children","child"),("went","go"),
                         ("better","good"),("trained","train"),("algorithms","algorithm"),("analyses","analysis")] {
        let entry = try #require(await dictionary.lookup(word, context: nil))
        #expect(entry.lemma == root)
        #expect(!entry.senses.isEmpty)
    }
    let training = try #require(await dictionary.lookup("training", context: nil))
    #expect(training.senses.first?.meaning == "训练")
    #expect(!training.senses.contains { $0.meaning == "火车" })
    let overfitting = try #require(await dictionary.lookup("overfitting", context: nil))
    #expect(overfitting.senses.map(\.meaning) == ["过拟合"])
    let runs = try #require(await dictionary.lookup("runs", context: nil))
    #expect(runs.groups.first?.part == .verb)
    #expect(!runs.translation.contains("泻肚子"))
    let train = try #require(await dictionary.lookup("train", context: nil))
    #expect(Set(train.forms).isSuperset(of: ["trains","training","trained"]))
    #expect(Set(train.groups.map(\.part)).isSuperset(of: [.noun,.verb]))
    #expect(train.phonetic != nil)
    let step = await dictionary.lookup("forward", context: context("forward","look forward to"))
    #expect(step?.matchedPhrase?.english == "look forward to")
    let phrase = await dictionary.lookup("confidence", context: context("confidence","confidence interval"))
    #expect(phrase?.matchedPhrase?.chinese == "置信区间")
    let inflected = await dictionary.lookup("account", context: context("account","We took into account the cost"))
    #expect(inflected?.matchedPhrase?.chinese == "考虑到")
    let swift = try #require(await dictionary.lookup("Swift", context: nil))
    #expect(swift.translation.contains("编程语言") && swift.translation.contains("迅速"))
    let hyphenated = await dictionary.lookup("well-known", context: nil)
    #expect(hyphenated?.translation.contains("众所周知") == true)
    let orbit = await dictionary.lookup("planet", context: nil)
    #expect(orbit?.translation.contains("行星") == true)
    #expect(await dictionary.lookup("qzxqzxqzx", context: nil) == nil)
}

@Test(.enabled(if: databaseURL != nil)) func indexedLookupBenchmark() throws {
    let url = try #require(databaseURL)
    let database = try #require(DictionaryDatabase(url: url))
    let keys = ["abandon", "train", "abundant", "mean", "compute", "zoo", "planet", "first", "velocity",
                "confidence interval", "computer", "bank", "storm", "forward", "yellow", "take into account"]
    for key in keys { #expect(database.record(key) != nil) }
    let clock = ContinuousClock()
    var elapsed = [Duration]()
    for i in 0..<1000 {
        let key = keys[i % keys.count]
        elapsed.append(clock.measure { _ = database.record(key) })
    }
    let p95 = elapsed.sorted()[949]
    print("SQLite P95, 1000 warmed queries: \(p95)")
    #expect(p95 < .milliseconds(10))
}

@Test func savedWordsPersistApartFromTranslationCache() async throws {
    let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let file = dir.appending(path: "words.json")
    let book = WordBookStore(url: file)
    let dictionary = OfflineDictionary(url: nil, useSystem: false)
    let entry = try #require(await dictionary.lookup("bank", context: context("bank","private river bank")))
    let word = SavedWord(word: "bank", translation: entry.translation, entry: entry)
    #expect(word.matches("银行") && word.matches("BANK") && !word.matches("private"))
    #expect(try await book.toggle(word) == [word])
    let cache = TranslationCache(storageURL: dir.appending(path: "cache.json"))
    await cache.clear()
    try await cache.flush()
    let loaded = WordBookStore(url: file)
    #expect(try await loaded.load() == [word])
    #expect(try await loaded.toggle(word).isEmpty)
    #expect(SavedWord.key(for: "Git") != SavedWord.key(for: "git"))
    #expect(SavedWord.key(for: "Study") == SavedWord.key(for: "study"))
}

@Test func isolatedShiftTapOnly() {
    var shift = ShiftTap()
    let down = shift.update(pressed: true, eligible: true, time: 1, keyDowns: 8)
    let up = shift.update(pressed: false, eligible: true, time: 1.1, keyDowns: 8)
    #expect(!down && up)
    for (time, eligible, count) in [(2.9,true,8), (2.1,false,8), (2.1,true,9)] {
        _ = shift.update(pressed: true, eligible: true, time: 2, keyDowns: 8)
        let toggles = shift.update(pressed: false, eligible: eligible, time: time, keyDowns: UInt32(count))
        #expect(!toggles)
    }
}

@Test func cardsStayOnSecondaryScreen() {
    let screen = CGRect(x: -900, y: 300, width: 760, height: 530)
    for stage in [HoverCardStage.compact, .expanded, .pinned] {
        for origin in [CGPoint(x: -900, y: 300), CGPoint(x: -175, y: 812)] {
            let word = CGRect(origin: origin, size: CGSize(width: 30, height: 16))
            let layout = WordCardLayout(word: word, screen: screen, stage: stage, fontSize: 28)
            let frame = layout.frame(measuredHeight: 1200)
            #expect(screen.contains(frame))
            #expect(!frame.intersects(word))
        }
    }
}

@Test func dictionaryEvictsOnlyColdEntriesAndTrimsUnderPressure() async throws {
    let lru = LRUCache<String, Int>(capacity: 3)
    for (i, word) in ["fish", "cold", "word"].enumerated() { lru.set(i, for: word) }
    #expect(lru.get("fish") == 0)
    lru.set(3, for: "cat")
    #expect(lru.mapOldestFirst { key, _ in key } == ["word", "fish", "cat"])
    lru.trim(to: 1)
    #expect(lru.get("cat") == 3 && lru.get("fish") == nil)
    let dictionary = OfflineDictionary(url: nil, useSystem: false)
    for i in 0..<513 { _ = await dictionary.lookup("Word_\(i)", context: nil) }
    #expect(await dictionary.cachedCount == 512)
    await dictionary.releaseCaches(critical: false)
    #expect(await dictionary.cachedCount == 128)
    await dictionary.releaseCaches(critical: true)
    #expect(await dictionary.cachedCount == 0)
    #expect(await dictionary.lookup("train", context: context("train","train a model"))?.recommended == "训练")
}

@Test(.enabled(if: databaseURL != nil)) func databaseReopensAfterCriticalPressure() async throws {
    let dictionary = OfflineDictionary(url: databaseURL, useSystem: false)
    let before = try #require(await dictionary.lookup("children", context: nil))
    await dictionary.releaseCaches(critical: true)
    #expect(await dictionary.lookup("children", context: nil) == before)
}
