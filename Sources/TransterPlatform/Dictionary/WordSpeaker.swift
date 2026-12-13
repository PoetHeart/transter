import AVFoundation

@MainActor
public final class WordSpeaker {
    private let synthesizer = AVSpeechSynthesizer()

    public init() {}

    public func speak(_ word: String, british: Bool) -> Bool {
        let locale = british ? "en-GB" : "en-US"
        guard let voice = AVSpeechSynthesisVoice(language: locale) else { return false }
        stop()
        let utterance = AVSpeechUtterance(string: word)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        synthesizer.speak(utterance)
        return true
    }

    public func stop() {
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
    }
}
