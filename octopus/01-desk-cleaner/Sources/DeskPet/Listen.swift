import AVFoundation
import Speech

/// Voice to text with Apple's built-in speech recognition, done on the Mac
/// itself when the Mac supports it. Words arrive as you speak.
@MainActor
final class Listen {
    /// Called with everything heard so far, each time it changes.
    var onWords: ((String) -> Void)?
    private(set) var isOn = false

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    /// Words from before the recogniser started over after a pause.
    private var kept = ""
    private var latest = ""

    private var words: String { [kept, latest].filter { !$0.isEmpty }.joined(separator: " ") }

    // MARK: Permission

    /// True if macOS already allows both the microphone and speech recognition.
    static var allowed: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized
            && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    /// True if macOS has not asked the user yet.
    static var notAskedYet: Bool {
        SFSpeechRecognizer.authorizationStatus() == .notDetermined
            || AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined
    }

    /// Shows the two macOS prompts (once each). The user has to click them.
    ///
    /// Not tied to the main thread on purpose: macOS calls back with the answer on a
    /// thread of its own, and a callback that claims to be on the main thread stops
    /// the app there.
    nonisolated static func ask() async -> Bool {
        let speech = await withCheckedContinuation { answer in
            SFSpeechRecognizer.requestAuthorization { answer.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await AVCaptureDevice.requestAccess(for: .audio)
    }

    // MARK: Start and stop

    @discardableResult
    func start() -> Bool {
        guard !isOn, Self.allowed, let recogniser = SFSpeechRecognizer(), recogniser.isAvailable else { return false }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recogniser.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
        guard Self.startEngine(engine, feeding: request) else { return false }

        kept = ""
        latest = ""
        self.request = request
        isOn = true
        task = Self.recognise(request, with: recogniser) { [weak self] text in
            Task { @MainActor in self?.heard(text) }
        }
        return true
    }

    /// Stops listening and returns everything heard.
    @discardableResult
    func stop() -> String {
        guard isOn else { return words }
        isOn = false
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        return words
    }

    private func heard(_ text: String) {
        guard isOn else { return }
        // After a pause the recogniser can start again from nothing.
        // Keep what it had so the first half of the sentence is not lost.
        let startedOver = !latest.isEmpty
            && text.count < latest.count / 2
            && !latest.lowercased().hasPrefix(text.lowercased().prefix(6))
        if startedOver { kept = words }
        latest = text
        onWords?(words)
    }

    // These two run off the main actor: the audio and the recogniser call back
    // on their own threads.

    nonisolated private static func startEngine(_ engine: AVAudioEngine, feeding request: SFSpeechAudioBufferRecognitionRequest) -> Bool {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return false }  // no microphone
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        engine.prepare()
        do {
            try engine.start()
            return true
        } catch {
            input.removeTap(onBus: 0)
            return false
        }
    }

    nonisolated private static func recognise(
        _ request: SFSpeechAudioBufferRecognitionRequest,
        with recogniser: SFSpeechRecognizer,
        report: @escaping @Sendable (String) -> Void
    ) -> SFSpeechRecognitionTask {
        recogniser.recognitionTask(with: request) { result, _ in
            if let text = result?.bestTranscription.formattedString { report(text) }
        }
    }
}
