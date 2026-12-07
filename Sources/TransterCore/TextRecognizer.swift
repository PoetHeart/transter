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
    public func recognizeWords(_ image: SendableCGImage, regionSize: CGSize, granularity: HoverLookupGranularity = .word) throws -> [RecognizedWord] {
        let handler = VNImageRequestHandler(cgImage: Self.hoverImage(image.cgImage, regionSize: regionSize))
        func observations(languages: [String]) throws -> [VNRecognizedTextObservation] {
            let request = VNRecognizeTextRequest()
            request.recognitionLanguages = languages
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true
            try handler.perform([request])
            return request.results ?? []
        }
        let primary = try observations(languages: ["en-US", "zh-Hans"])
        // English-first Vision can give equally confident, conflicting Latin readings of Han glyphs.
        // Consult the Chinese-first model only for ambiguous crops, preserving unambiguous lines.
        let ambiguous = primary.filter { observation in
            let candidates = observation.topCandidates(2)
            return candidates.count == 2 && candidates[0].string != candidates[1].string
        }
        var corrected: [UUID: VNRecognizedText] = [:]
        if !ambiguous.isEmpty, let alternate = try? observations(languages: ["zh-Hans", "en-US"]) {
            for observation in alternate {
                guard let candidate = observation.topCandidates(1).first, candidate.confidence >= 0.45,
                      candidate.string.range(of: #"\p{Han}"#, options: .regularExpression) != nil else { continue }
                // Different models may split a line differently. Only substitute a matching full line.
                let bounds = observation.boundingBox
                if let original = ambiguous.first(where: { line in
                    let overlap = bounds.intersection(line.boundingBox)
                    let union = bounds.union(line.boundingBox)
                    return !overlap.isEmpty && overlap.width * overlap.height >= 0.7 * union.width * union.height
                }) {
                    corrected[original.uuid] = candidate
                }
            }
        }
        var words: [RecognizedWord] = []
        for observation in primary {
            guard let best = corrected[observation.uuid] ?? observation.topCandidates(1).first else { continue }
            let text = best.string
            if granularity == .line {
                if best.confidence >= 0.45, AXWordLocator.isEnglishLine(text) {
                    words.append(RecognizedWord(text: text, rectInRegion: CoordinateConverter.visionRect(observation.boundingBox, size: regionSize),
                                                confidence: best.confidence))
                }
                continue
            }
            for range in EnglishWordExtractor.ranges(in: text) {
                let word = text[range]
                guard Self.acceptsWord(word, confidence: best.confidence),
                      let box = try best.boundingBox(for: range) else { continue }
                words.append(RecognizedWord(text: String(word),
                                            rectInRegion: CoordinateConverter.visionRect(box.boundingBox, size: regionSize),
                                            confidence: best.confidence))
            }
        }
        return words
    }

    static func acceptsWord(_ word: Substring, confidence: Float) -> Bool {
        guard confidence >= 0.45 else { return false }
        guard word.count == 2 else { return true }
        return confidence >= 0.65 && word.first?.lowercased() != word.last?.lowercased()
    }

    /// Resampling changes only pixel density. Vision boxes still map to the original point size.
    static func hoverImage(_ image: CGImage, regionSize: CGSize) -> CGImage {
        guard regionSize.width > 0, regionSize.height > 0,
              min(CGFloat(image.width) / regionSize.width, CGFloat(image.height) / regionSize.height) < 1.8,
              let width = Int(exactly: (regionSize.width * 2).rounded(.up)),
              let height = Int(exactly: (regionSize.height * 2).rounded(.up)),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? image
    }
}
