import CoreGraphics

public struct RecognizedLine: Sendable, Equatable {
    public let text: String
    public let rectInRegion: CGRect
    public let confidence: Float

    public init(text: String, rectInRegion: CGRect, confidence: Float) {
        self.text = text
        self.rectInRegion = rectInRegion
        self.confidence = confidence
    }
}

public protocol TextRecognizing: Sendable {
    func recognize(_ image: SendableCGImage, regionSize: CGSize) async throws -> [RecognizedLine]
}
