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
