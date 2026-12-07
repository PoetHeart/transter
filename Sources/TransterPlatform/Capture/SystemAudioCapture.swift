import ScreenCaptureKit
import AVFoundation

// The stream callback copies each sample into its own PCM allocation.
// Downstream readers never mutate this buffer.
package struct AudioChunk: @unchecked Sendable {
    package let pcm: AVAudioPCMBuffer
}
package typealias AudioChunks = AsyncThrowingStream<AudioChunk, Error>

package final class SystemAudioCapture: NSObject, SCStreamOutput, SCStreamDelegate, Sendable {
    private let output: AudioChunks.Continuation
    package let chunks: AudioChunks
    package override init() {
        (chunks, output) = AudioChunks.makeStream(bufferingPolicy: .bufferingNewest(64))
    }
    package func start() async throws -> SCStream {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first else { throw CocoaError(.fileReadNoSuchFile) }
        let config = SCStreamConfiguration()
        config.minimumFrameInterval = CMTime(value: 10, timescale: 1)
        config.queueDepth = 1
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.width = 2
        config.height = 2
        config.sampleRate = 48000
        config.channelCount = 1
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: DispatchQueue(label: "Transter.systemAudio"))
        try Task.checkCancellation()
        try await stream.startCapture()
        return stream
    }
    package func stream(_ stream: SCStream, didStopWithError error: Error) { output.finish(throwing: error) }
    package func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, sample.isValid, sample.numSamples > 0, let description = sample.formatDescription,
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(description),
              let format = AVAudioFormat(streamDescription: asbd),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sample.numSamples)) else { return }
        buffer.frameLength = buffer.frameCapacity
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(sample, at: 0, frameCount: Int32(sample.numSamples),
                                                           into: buffer.mutableAudioBufferList) == noErr else { return }
        output.yield(AudioChunk(pcm: buffer))
    }
}
