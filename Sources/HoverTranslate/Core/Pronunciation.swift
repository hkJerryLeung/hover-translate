import AVFoundation

/// Create the audio engine only for a deliberate pronunciation request.
@MainActor
struct Pronunciation {
    var speak: (String) -> Void
    var stop: () -> Void

    static func live() -> Self {
        var engine: AVSpeechSynthesizer?
        return Pronunciation(speak: { text in
            if engine == nil { engine = AVSpeechSynthesizer() }
            let utterance = AVSpeechUtterance(string: text)
            if let language = NSLinguisticTagger.dominantLanguage(for: text) {
                utterance.voice = AVSpeechSynthesisVoice(language: language)
            }
            engine?.speak(utterance)
        }, stop: {
            engine?.stopSpeaking(at: .immediate)
        })
    }
}
