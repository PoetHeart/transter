import Foundation

public struct AppSettings: Equatable, Codable, Sendable {
    public var target = Defaults.targetLanguage
    public var interval = 0.5
    public var mode = DisplayMode.overlay
    public var fontSize = 16.0
    public var opacity = 0.78
    public init() {}

    public var style: OverlayStyle {
        var value = OverlayStyle()
        value.mode = mode
        value.fontSize = fontSize
        value.opacity = opacity
        return value
    }
    public static func load(from defaults: UserDefaults = .standard) -> Self {
        guard let data = defaults.data(forKey: "translationSettings"),
              var result = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        result.interval = min(2, max(0.3, result.interval))
        result.fontSize = min(28, max(11, result.fontSize))
        result.opacity = min(0.95, max(0.3, result.opacity))
        if !["zh-Hans", "zh-Hant", "en", "ja", "ko"].contains(result.target) { result.target = Defaults.targetLanguage }
        return result
    }
    public func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: "translationSettings") }
    }
}
