import Vision

public struct RecognizedLine: Sendable, Equatable {
    public let text: String
    public let rectInRegion: CGRect
    public let confidence: Float
}

public protocol TextRecognizing: Sendable {
    func recognize(_ image: SendableCGImage, regionSize: CGSize) async throws -> [RecognizedLine]
}
public actor TextRecognizer: TextRecognizing {
    public init() {}
    public func recognize(_ image: SendableCGImage, regionSize: CGSize) throws -> [RecognizedLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage: image.cgImage).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let best = observation.topCandidates(1).first, best.confidence >= 0.25 else { return nil }
            let text = best.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return RecognizedLine(text: text, rectInRegion: CoordinateConverter.visionRect(observation.boundingBox, size: regionSize), confidence: best.confidence)
        }
    }
}

extension TextRecognizer: WordRecognizing {
    public func recognizeWords(_ image: SendableCGImage, regionSize: CGSize, fast: Bool = false) throws -> [RecognizedWord] {
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["en-US"]
        request.recognitionLevel = fast ? .fast : .accurate
        request.usesLanguageCorrection = !fast
        try VNImageRequestHandler(cgImage: image.cgImage).perform([request])
        var words: [RecognizedWord] = []
        for observation in request.results ?? [] {
            guard let best = observation.topCandidates(1).first, best.confidence >= 0.25 else { continue }
            let text = best.string
            for range in EnglishWordExtractor.ranges(in: text) {
                guard let box = try best.boundingBox(for: range) else { continue }
                words.append(RecognizedWord(text: String(text[range]),
                                            rectInRegion: CoordinateConverter.visionRect(box.boundingBox, size: regionSize),
                                            confidence: best.confidence))
            }
        }
        return words
    }
}
