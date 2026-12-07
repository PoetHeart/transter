import Foundation

public struct AppSettings: Equatable, Codable, Sendable {
    public var hoverUseDictionary: Bool = true
    public var hoverExcludedBundleIDs: [String] = []
    public var hoverCaptureMode: HoverCaptureMode = .hybrid
    public var useLLM: Bool = false
    public var llmBaseURL: String = "http://localhost:11434/v1"
    public var llmModel: String = "qwen2.5:7b"
    public var audioLanguage: String = "en-US"
    public var target = Defaults.targetLanguage
    public var interval = 0.5
    public var mode = DisplayMode.overlay
    public var fontSize = 16.0
    public var opacity = 0.78
    public var hoverEnabled = true
    public var hoverRequireOptionKey = false
    public var hoverDelay = 0.22
    public init() {}

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        hoverUseDictionary = try values.decodeIfPresent(Bool.self, forKey: .hoverUseDictionary) ?? hoverUseDictionary
        hoverExcludedBundleIDs = try values.decodeIfPresent([String].self, forKey: .hoverExcludedBundleIDs) ?? hoverExcludedBundleIDs
        hoverCaptureMode = try values.decodeIfPresent(HoverCaptureMode.self, forKey: .hoverCaptureMode) ?? hoverCaptureMode
        useLLM = try values.decodeIfPresent(Bool.self, forKey: .useLLM) ?? useLLM
        llmBaseURL = try values.decodeIfPresent(String.self, forKey: .llmBaseURL) ?? llmBaseURL
        llmModel = try values.decodeIfPresent(String.self, forKey: .llmModel) ?? llmModel
        audioLanguage = try values.decodeIfPresent(String.self, forKey: .audioLanguage) ?? audioLanguage
        target = try values.decode(String.self, forKey: .target)
        interval = try values.decode(Double.self, forKey: .interval)
        mode = try values.decode(DisplayMode.self, forKey: .mode)
        fontSize = try values.decode(Double.self, forKey: .fontSize)
        opacity = try values.decode(Double.self, forKey: .opacity)
        hoverEnabled = try values.decodeIfPresent(Bool.self, forKey: .hoverEnabled) ?? hoverEnabled
        hoverRequireOptionKey = try values.decodeIfPresent(Bool.self, forKey: .hoverRequireOptionKey) ?? hoverRequireOptionKey
        hoverDelay = min(0.6, max(0.1, try values.decodeIfPresent(Double.self, forKey: .hoverDelay) ?? hoverDelay))
    }

    public func excludes(_ bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return hoverExcludedBundleIDs.contains { $0.caseInsensitiveCompare(bundleID) == .orderedSame }
    }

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
