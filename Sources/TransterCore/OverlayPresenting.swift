import CoreGraphics

public struct TranslatedBlock: Identifiable, Equatable, Sendable {
    public let id: String
    public let sourceText: String
    public let translatedText: String
    public let rectInRegion: CGRect
}
public enum DisplayMode: String, Codable, Sendable { case overlay, panel }
public struct OverlayStyle: Equatable, Sendable {
    public var mode: DisplayMode = .overlay
    public var fontSize: CGFloat = 16
    public var opacity = 0.78
    public init() {}
}
@MainActor
public protocol OverlayPresenting: AnyObject {
    var windowID: CGWindowID { get }
    func show(_ blocks: [TranslatedBlock], region: ScreenRegion, style: OverlayStyle)
    func hide()
}
