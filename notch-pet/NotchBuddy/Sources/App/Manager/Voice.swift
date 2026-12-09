import AVFoundation

/// He says his lines out loud, in the Mac's own voice. Off until you switch it on.
/// Placeholder like his sounds: the voice he ends up with is still to be chosen.
@MainActor
final class Voice {
    static let shared = Voice()
    private init() {}

    private let speaker = AVSpeechSynthesizer()
    /// A little quicker and higher than the Mac's plain voice: he is small and bossy.
    static let rate: Float = 0.52
    static let pitch: Float = 1.25

    func say(_ line: String) {
        speaker.stopSpeaking(at: .immediate)
        let words = AVSpeechUtterance(string: line)
        words.rate = Self.rate
        words.pitchMultiplier = Self.pitch
        speaker.speak(words)
    }

    func hush() {
        speaker.stopSpeaking(at: .immediate)
    }
}
