import AVFoundation
import Speech
import TransterCore

package enum SubtitleFailure: LocalizedError {
    case permission, unsupported
    package var errorDescription: String? {
        switch self {
        case .permission: "请在系统设置 → 隐私与安全性 → 语音识别中允许 Transter。"
        case .unsupported: "设备未提供此语言所需的本地语音识别或音频格式。"
        }
    }
}

package typealias SegmentSink = @Sendable (TranscriptSegment) -> Void
package protocol SpeechTranscribing: Sendable {
    func run(audio: AudioChunks, locale: Locale, emit: @escaping SegmentSink) async throws
}

package struct AppleSpeechTranscriber: SpeechTranscribing {
    package init() {}
    package func run(audio: AudioChunks, locale: Locale, emit: @escaping SegmentSink) async throws {
        if #available(macOS 26, *), SpeechTranscriber.isAvailable,
           let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) {
            try await analyze(audio: audio, locale: supported, emit: emit)
        } else {
            let legacy = await LegacySpeechSession()
            try await legacy.run(audio: audio, locale: locale, emit: emit)
        }
    }

    @available(macOS 26, *)
    private func analyze(audio: AudioChunks, locale: Locale, emit: @escaping SegmentSink) async throws {
        let module = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
        if let assets = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            try await assets.downloadAndInstall()
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) else { throw SubtitleFailure.unsupported }
        let analyzer = SpeechAnalyzer(modules: [module])
        let (inputs, sink) = AsyncStream<AnalyzerInput>.makeStream(bufferingPolicy: .bufferingNewest(64))
        try Task.checkCancellation()
        try await analyzer.start(inputSequence: inputs)
        try await withTaskCancellationHandler {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask {
                    for try await result in module.results {
                        let start = result.range.start.seconds
                        let end = result.range.end.seconds
                        let span = start.isFinite && end.isFinite && end > start ? start..<end : nil
                        emit(TranscriptSegment(String(result.text.characters), isFinal: result.isFinal, audioRange: span))
                    }
                }
                group.addTask {
                    var converter: AVAudioConverter?
                    defer { sink.finish() }
                    for try await chunk in audio {
                        try Task.checkCancellation()
                        let pcm = chunk.pcm
                        if pcm.format == format { sink.yield(AnalyzerInput(buffer: pcm)); continue }
                        if converter?.inputFormat != pcm.format { converter = AVAudioConverter(from: pcm.format, to: format) }
                        let frames = ceil(Double(pcm.frameLength) * format.sampleRate / pcm.format.sampleRate) + 32
                        guard let converter, let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))
                        else { throw SubtitleFailure.unsupported }
                        var error: NSError?
                        // convert invokes this input block synchronously on this task.
                        let provider = SingleAudioInput(chunk)
                        let status = converter.convert(to: out, error: &error) { _, state in provider.take(state) }
                        if let error { throw error }
                        guard status != .error else { throw SubtitleFailure.unsupported }
                        if out.frameLength > 0 { sink.yield(AnalyzerInput(buffer: out)) }
                    }
                    sink.finish()
                    try await analyzer.finalizeAndFinishThroughEndOfInput()
                }
                do { _ = try await group.next() }
                catch { group.cancelAll(); sink.finish(); await analyzer.cancelAndFinishNow(); throw error }
                group.cancelAll()
                sink.finish()
                await analyzer.cancelAndFinishNow()
            }
        } onCancel: {
            sink.finish()
            Task { await analyzer.cancelAndFinishNow() }
        }
    }
}

private final class SingleAudioInput: @unchecked Sendable {
    private var input: AudioChunk?
    init(_ input: AudioChunk) { self.input = input }
    func take(_ state: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
        defer { input = nil }
        state.pointee = input == nil ? .noDataNow : .haveData
        return input?.pcm
    }
}

@MainActor
private final class LegacySpeechSession {
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    func run(audio: AudioChunks, locale: Locale, emit: @escaping SegmentSink) async throws {
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition else { throw SubtitleFailure.unsupported }
        let (events, sink) = AsyncThrowingStream<TranscriptSegment, Error>.makeStream()
        func listen() {
            let next = SFSpeechAudioBufferRecognitionRequest()
            next.requiresOnDeviceRecognition = true
            next.shouldReportPartialResults = true
            request = next
            task = recognizer.recognitionTask(with: next) { result, error in
                if let result { sink.yield(TranscriptSegment(result.bestTranscription.formattedString, isFinal: result.isFinal)) }
                else if let error { sink.finish(throwing: error) }
            }
        }
        listen()
        let feeder = Task {
            do { for try await chunk in audio { request?.append(chunk.pcm) }; sink.finish() }
            catch { sink.finish(throwing: error) }
        }
        defer { feeder.cancel(); request?.endAudio(); task?.cancel(); sink.finish() }
        for try await segment in events {
            try Task.checkCancellation()
            emit(segment)
            if segment.isFinal { request?.endAudio(); listen() }
        }
    }
}
