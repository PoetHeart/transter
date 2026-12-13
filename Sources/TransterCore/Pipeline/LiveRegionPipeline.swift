import CoreGraphics
import Foundation

/// One instance per selection. The loop awaits each frame before scheduling
/// the next, so slow OCR/translation cannot enqueue additional captures.
public actor LiveRegionPipeline {
    private let capture: any ScreenCapturing
    private let ocr: any TextRecognizing
    private let translator: any Translator
    private let language: any LanguageDetecting
    private let cache: TranslationCache
    private var lastFrameSequence: UInt64?
    private var detector = ChangeDetector()
    private var stopped = false
    private var busy = false
    private var running = false
    private var previous: [TranslatedBlock] = []
    public init(capture: any ScreenCapturing, ocr: any TextRecognizing, translator: any Translator,
                language: any LanguageDetecting, cache: TranslationCache) {
        self.capture = capture
        self.ocr = ocr
        self.translator = translator
        self.language = language
        self.cache = cache
    }
    public func stop() async {
        stopped = true
        await (capture as? any FrameEventSource)?.stop()
    }
    private func checkActive() throws {
        if stopped { throw CancellationError() }
        try Task.checkCancellation()
    }
    public func run(region: ScreenRegion, excluding: Set<CGWindowID>, target: String, interval: Double,
                    update: @MainActor @Sendable ([TranslatedBlock]) -> Void,
                    failure: @MainActor @Sendable (Error) async -> Void) async {
        guard !running else { return }
        running = true
        defer { running = false }
        var lastError: String?
        var delay = interval
        let events = await (capture as? any FrameEventSource)?.frameEvents(region: region, excluding: excluding)
        var changes = events?.makeAsyncIterator()
        while !stopped && !Task.isCancelled {
            do {
                if let blocks = try await frame(region: region, excluding: excluding, target: target) {
                    try checkActive()
                    await update(blocks)
                }
                lastError = nil
                delay = interval
                if let lastFrameSequence, changes != nil {
                    // Ignore the signal for the frame we just consumed. A newer
                    // one may already be buffered if OCR or translation was slow.
                    while !stopped && !Task.isCancelled {
                        guard let next = await changes?.next() else { changes = nil; break }
                        if next != lastFrameSequence { break }
                    }
                    continue
                }
            } catch is CancellationError { return }
            catch {
                guard !stopped && !Task.isCancelled else { return }
                if lastError != error.localizedDescription { await failure(error) }
                lastError = error.localizedDescription
                delay = min(30, max(1, delay * 2))
            }
            // Screenshot fallback, first-frame warmup and failed frames need a retry timer.
            try? await Task.sleep(for: .seconds(delay))
        }
    }
    func frame(region: ScreenRegion, excluding: Set<CGWindowID>, target: String) async throws -> [TranslatedBlock]? {
        try checkActive()
        guard !busy else { return nil }
        busy = true
        defer { busy = false }
        var next = detector
        let image = try await capture.capture(region: region, excludingWindowIDs: excluding)
        try checkActive()
        if let sequence = image.frameSequence, sequence == lastFrameSequence { return nil }
        guard next.imageChanged(image.cgImage) else {
            lastFrameSequence = image.frameSequence
            return nil
        }
        let lines = try await ocr.recognize(image, regionSize: region.appKitRect.size)
        try checkActive()
        let paragraphs = LineMerger.merge(lines)
        let values: [String]
        if next.textChanged(paragraphs) {
            values = try await translations(paragraphs, target: target)
        } else {
            values = previous.map(\.translatedText)
        }
        try checkActive()
        let blocks = paragraphs.enumerated().map { i, p in
            TranslatedBlock(id: String(i), sourceText: p.text, translatedText: values[i], rectInRegion: p.rectInRegion)
        }
        lastFrameSequence = image.frameSequence
        detector = next
        defer { previous = blocks }
        return blocks == previous ? nil : blocks
    }
    private func translations(_ paragraphs: [TextParagraph], target: String) async throws -> [String] {
        let namespace = translator.id == "apple" ? target : translator.id + "/" + target
        var values = paragraphs.map(\.text)
        var missing: [Locale.Language?: [Int]] = [:]
        let destination = Locale.Language(identifier: target)
        for (i, paragraph) in paragraphs.enumerated() {
            if let hit = await cache.get(paragraph.text, target: namespace) { values[i] = hit; continue }
            let source = language.dominantLanguage(for: paragraph.text)
            if !LanguageMatcher.matches(source, destination) { missing[source, default: []].append(i) }
        }
        for (source, indices) in missing {
            try checkActive()
            let translated = try await translator.translate(indices.map { values[$0] }, from: source, to: destination)
            try checkActive()
            guard translated.count == indices.count else { throw TranslationFailure.invalidResponse }
            for (i, text) in zip(indices, translated) {
                values[i] = text
                await cache.set(text, for: paragraphs[i].text, target: namespace)
            }
        }
        return values
    }
}
