import AVFoundation
import FerrostarCore

final class GermanSpeech: SpeechSynthesizer {
    private let synth = AVSpeechSynthesizer()
    private let voice = AVSpeechSynthesisVoice(language: "de-DE")

    var isSpeaking: Bool { synth.isSpeaking }

    func speak(_ utterance: AVSpeechUtterance) {
        utterance.voice = voice
        synth.speak(utterance)
    }

    @discardableResult
    func stopSpeaking(at boundary: AVSpeechBoundary) -> Bool {
        synth.stopSpeaking(at: boundary)
    }
}
