import Testing
import Foundation
import TransterCore

@Test func settingsRoundTrip() throws {
    let name = UUID().uuidString
    let store = try #require(UserDefaults(suiteName: name))
    defer { store.removePersistentDomain(forName: name) }
    var settings = AppSettings.load(from: store)
    #expect(settings.target == "zh-Hans")
    settings.target = "ja"
    settings.mode = .panel
    settings.interval = 0.7
    settings.fontSize = 23
    settings.opacity = 0.8
    settings.save(to: store)
    #expect(AppSettings.load(from: store) == settings)
}

@Test func exclusionSettingsMigration() throws {
    var settings = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"target":"ja","interval":0.5,"mode":"overlay","fontSize":16,"opacity":0.8}"#.utf8))
    #expect(settings.hoverExcludedBundleIDs.isEmpty && settings.hoverUseDictionary)
    settings.hoverExcludedBundleIDs = ["com.example.Reader"]
    let restored = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
    #expect(restored.excludes("com.example.reader"))
    #expect(!restored.excludes("com.example") && !restored.excludes(nil))
}
