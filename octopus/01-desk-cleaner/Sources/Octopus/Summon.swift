import AppKit
import OctopusKit

/// One visit from him, start to end:
/// hidden -> listening (shortcut pressed) -> busy (thinking, moving) -> telling (what he did) -> hidden.
@MainActor
final class Summon {
    enum State: String { case hidden, listening, busy, telling }

    let stage = Stage()
    private let hotkey = Hotkey()
    private let listen = Listen()
    private let tidy = Tidy()
    private lazy var show = Show(stage: stage)

    private(set) var state = State.hidden
    private var work: Task<Void, Never>?
    private var hideLater: DispatchWorkItem?

    // The shortcut
    private var isDown = false
    private var pressedAt = Date.distantPast
    private var pressOpenedHim = false
    /// Holding longer than this is "hold to talk". Shorter is a tap.
    private let holdTime: TimeInterval = 0.35

    // This visit
    private var typed = false
    private var instruction = ""
    private var question: String?
    private var earlier: [Brain.Exchange] = []

    /// Off for tests that must not make macOS ask for the microphone.
    var voice = true
    /// How long his last line stays up before he leaves.
    var linger: TimeInterval = 6

    func start() {
        stage.box.onSend = { [weak self] in self?.send($0) }
        stage.box.onCancel = { [weak self] in self?.hide() }
        stage.box.onTyped = { [weak self] in self?.userTyped() }
        stage.onPutBack = { [weak self] in self?.putBack() }
        stage.lastTidyCount = { [tidy] in tidy.mover.lastTidy()?.count ?? 0 }
        listen.onWords = { [weak self] words in
            guard let self, self.state == .listening, !self.typed else { return }
            self.stage.box.hear(words)
        }
        let gotKeys = hotkey.start { [weak self] pressed in self?.shortcut(pressed) }
        out("shortcut \(Hotkey.name): \(gotKeys ? "ready" : "taken by another app")")

        // First get every permission out of the way, so nothing pops up mid-tidy.
        // Then say hello once so it is clear he is running, and get out of the way.
        setState(.busy)
        stage.appear()
        stage.box.isHidden = false
        stage.box.tell("Getting ready. Click Allow if macOS asks.")
        Task { [weak self] in
            if self?.askPermissions == true { await Permissions.askAll() }
            guard let self else { return }
            if gotKeys {
                self.tell("Hold \(Hotkey.name) and tell me how to tidy up.", for: 5)
            } else {
                self.tell("Another app is using \(Hotkey.name), so I can't hear the shortcut.", for: 15)
            }
            self.onReady?()
        }
    }

    /// Off for tests, so they never make macOS ask anything.
    var askPermissions = true
    /// Called once the hello is up.
    var onReady: (() -> Void)?

    // MARK: The shortcut

    private func shortcut(_ pressed: Bool) {
        if pressed {
            guard !isDown else { return }
            isDown = true
            pressedAt = Date()
            switch state {
            case .hidden, .telling:
                pressOpenedHim = true
                beginListening(question: nil)
            case .listening:
                pressOpenedHim = false
            case .busy:
                break
            }
            return
        }

        isDown = false
        guard state == .listening else { return }
        if Date().timeIntervalSince(pressedAt) >= holdTime {
            // Held and let go: send what was said. Wait a beat so the last word lands.
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(450))
                guard let self, self.state == .listening, !self.isDown else { return }
                self.send(self.stage.box.text)
            }
        } else if !pressOpenedHim {
            // A tap while he is already open sends him away.
            hide()
        }
        // A tap that opened him leaves the box open: talk or type, Return sends.
    }

    // MARK: Listening

    private func beginListening(question: String?, takeKeys: Bool = true) {
        hideLater?.cancel()
        if question == nil {
            instruction = ""
            earlier = []
        }
        self.question = question
        typed = false
        setState(.listening)
        stage.sprite.pose = .listen
        stage.appear()
        stage.box.isHidden = false
        stage.box.listen(placeholder: placeholder, question: question)
        if takeKeys {
            stage.takeKeys()
            out("typing goes to the box: \(stage.window.isKeyWindow)")
        }
        startVoice()
    }

    private var placeholder: String {
        voice && Listen.allowed ? "Say or type how to tidy up" : "Type how to tidy up"
    }

    private func startVoice() {
        guard voice else { return }
        if Listen.allowed {
            listen.start()
        } else if Listen.notAskedYet {
            // First time: macOS asks for the microphone and speech. Typing works meanwhile.
            Task { [weak self] in
                guard await Listen.ask(), let self, self.state == .listening, !self.typed else { return }
                if self.stage.box.text.isEmpty {
                    self.stage.box.listen(placeholder: self.placeholder, question: self.question)
                }
                self.stage.takeKeys()
                self.listen.start()
            }
        }
    }

    private func userTyped() {
        // Typing takes over from the microphone for this visit.
        typed = true
        listen.stop()
    }

    // MARK: Doing it

    private func send(_ raw: String) {
        guard state == .listening else { return }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        listen.stop()

        if let question {
            earlier.append(Brain.Exchange(question: question, answer: text))
        } else {
            instruction = text
        }
        question = nil
        setState(.busy)
        stage.giveKeysBack()
        stage.sprite.pose = .think
        stage.box.tell("Thinking…")

        let tidy = self.tidy, instruction = self.instruction, earlier = self.earlier
        work = Task { [weak self] in
            do {
                let decision = try await tidy.decide(instruction: instruction, earlier: earlier)
                guard let self else { return }
                switch decision {
                case .move(let moves):
                    out("the show: \(moves.count) to carry")
                    let report = await self.show.run(moves, instruction: instruction, mover: tidy.mover)
                    for skipped in report.skipped { out("left alone: \(skipped.file) (\(skipped.why))") }
                    self.tell(Tidy.line(for: report))
                case .ask(let question):
                    self.beginListening(question: question)
                case .undo:
                    self.stage.box.tell("Putting it back…")
                    self.tell(Tidy.line(for: await tidy.undo()))
                case .nothing(let why):
                    self.tell(why)
                }
            } catch {
                self?.tell(error.localizedDescription, for: 10)
            }
        }
    }

    /// From the right-click menu.
    private func putBack() {
        guard state != .busy else { return }
        listen.stop()
        hideLater?.cancel()
        setState(.busy)
        stage.giveKeysBack()
        stage.sprite.pose = .think
        stage.box.isHidden = false
        stage.box.tell("Putting it back…")
        let tidy = self.tidy
        work = Task { [weak self] in
            let report = await tidy.undo()
            self?.tell(Tidy.line(for: report))
        }
    }

    // MARK: Telling and leaving

    private func tell(_ message: String, for seconds: TimeInterval? = nil) {
        setState(.telling)
        out("says: \(message)")
        stage.sprite.pose = .idle
        stage.appear()
        stage.box.isHidden = false
        stage.box.tell(message)
        stage.giveKeysBack()

        hideLater?.cancel()
        let later = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.state == .telling else { return }
                self.hide()
            }
        }
        hideLater = later
        DispatchQueue.main.asyncAfter(deadline: .now() + (seconds ?? linger), execute: later)
    }

    private func hide() {
        guard state != .busy else { return }
        hideLater?.cancel()
        listen.stop()
        setState(.hidden)
        stage.disappear()
    }

    private func setState(_ new: State) {
        state = new
        out("state: \(new.rawValue)")
    }

    // MARK: For testing

    /// Acts as if these words were said: shows them in the box and sends them.
    /// It never takes the keyboard, so it cannot get in the way of real typing.
    func pretend(said words: String) {
        voice = false
        beginListening(question: nil, takeKeys: false)
        stage.box.hear(words)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            MainActor.assumeIsolated { self?.send(words) }
        }
    }
}
