import ScreenCaptureKit
import Speech
import TransterCore
import TransterPlatform

@MainActor
final class AudioSubtitleSession {
    var onTranslation: ((String) -> Void)?
    let panel = SubtitlePanel()
    private var task: Task<Void, Never>?
    private var generation = UUID()
    var active: Bool { task != nil }

    func stop() {
        generation = UUID()
        task?.cancel()
        task = nil
        panel.hide()
    }
    func start(settings: AppSettings, translator: any Translator, cache: TranslationCache,
               speech: any SpeechTranscribing = AppleSpeechTranscriber(), translationError: @escaping (Error) -> Void, ended: @escaping (Error?) -> Void) {
        stop()
        let token = generation
        let pipeline = LiveAudioSubtitlePipeline(translator: translator, cache: cache, source: settings.audioLanguage, target: settings.target)
        task = Task {
            var failure: Error?
            do {
                let auth = await withCheckedContinuation { cont in SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) } }
                try Task.checkCancellation()
                guard auth == .authorized else { throw SubtitleFailure.permission }
                let capture = SystemAudioCapture()
                let stream = try await capture.start()
                do {
                    try Task.checkCancellation()
                    let (segments, sink) = AsyncThrowingStream<TranscriptSegment, Error>.makeStream()
                    let producer = Task {
                        do {
                            try await speech.run(audio: capture.chunks, locale: Locale(identifier: settings.audioLanguage)) { sink.yield($0) }
                            sink.finish()
                        } catch { sink.finish(throwing: error) }
                    }
                    var translations: [UUID: Task<Void, Never>] = [:]
                    defer {
                        producer.cancel()
                        sink.finish()
                        for task in translations.values { task.cancel() }
                    }
                    for try await segment in segments {
                        try Task.checkCancellation()
                        guard let rows = await pipeline.receiveIfChanged(segment) else { continue }
                        guard generation == token else { throw CancellationError() }
                        panel.show(rows)
                        for id in Array(translations.keys) where !rows.contains(where: { $0.id == id }) {
                            translations.removeValue(forKey: id)?.cancel()
                        }
                        if segment.isFinal, let entry = rows.last, translations[entry.id] == nil {
                            translations[entry.id] = Task {
                                do {
                                    try await pipeline.translate(entry) { rows in
                                        guard self.generation == token else { return }
                                        self.panel.show(rows)
                                        if let text = rows.first(where: { $0.id == entry.id })?.translation {
                                            self.onTranslation?(text)
                                        }
                                    }
                                } catch {
                                    if generation == token && !Task.isCancelled { translationError(error) }
                                }
                            }
                        }
                    }
                } catch { failure = error }
                try? await stream.stopCapture()
            } catch { failure = error }
            guard generation == token else { return }
            stop()
            ended(failure)
        }
    }
}
