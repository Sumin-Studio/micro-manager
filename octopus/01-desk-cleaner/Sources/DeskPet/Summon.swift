import AppKit
import OctopusKit

/// One visit from him, start to end:
/// hidden -> listening (shortcut pressed) -> busy (thinking, moving) -> telling (what he did) -> hidden.
///
/// This is the front door of the desk pet. The stand-alone Octopus app and the
/// Micro Manager app both make one of these and call `start()`.
@MainActor
public final class Summon {
    public enum State: String, Sendable {
        case hidden, listening, busy, telling
        /// The manager has him out on a window. He takes no tidying until he is home.
        case visiting
    }

    /// What the host decides. The defaults are the stand-alone Octopus app.
    public struct Options {
        /// The name his menu and his messages use.
        public var appName = "Octopus"
        /// True: he registers Control + Option + Space himself.
        /// False: the host owns the shortcut and calls `shortcut(_:)`.
        public var ownsShortcut = true
        /// How the shortcut is written in his hello line.
        public var shortcutName = "⌃⌥Space"
        /// Say hello for a few seconds when he starts, so it is clear he is running.
        public var helloAtStart = true
        /// nil is the real Desktop. A practice folder keeps him away from real files:
        /// he tidies that folder, may only move things inside its parent folder,
        /// keeps a move log of its own there, and never asks Finder anything.
        public var practiceDesktop: URL?
        /// nil is the red circle.
        public var character: CharacterView?

        public init() {}
    }

    let stage: Stage
    private let options: Options
    private let hotkey = Hotkey()
    private let listen = Listen()
    private let tidy: Tidy
    private lazy var show: Show = options.practiceDesktop == nil
        ? Show(stage: stage)
        : Show(stage: stage, iconSpots: { [:] })

    public private(set) var state = State.hidden
    /// Called every time `state` changes.
    public var onStateChange: ((State) -> Void)?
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
    public var voice = true
    /// How long his last line stays up before he leaves.
    public var linger: TimeInterval = 6
    /// Off for tests and for hosts with a permissions screen of their own,
    /// so starting him never makes macOS ask anything.
    public var askPermissions = true
    /// Called once he is ready (after the hello, if there is one).
    public var onReady: (() -> Void)?

    public init(options: Options = Options()) {
        self.options = options
        stage = Stage(character: options.character, appName: options.appName)
        if let desktop = options.practiceDesktop?.standardizedFileURL {
            let folder = desktop.deletingLastPathComponent()
            tidy = Tidy(
                mover: Mover(
                    desktop: desktop,
                    logFile: folder.appendingPathComponent("practice-moves.jsonl"),
                    allowedRoots: [folder]
                ),
                appName: options.appName
            )
        } else {
            tidy = Tidy(appName: options.appName)
        }
    }

    public func start() {
        stage.box.onSend = { [weak self] in self?.send($0) }
        stage.box.onCancel = { [weak self] in self?.hide() }
        stage.box.onTyped = { [weak self] in self?.userTyped() }
        stage.onPutBack = { [weak self] in self?.putBack() }
        stage.onClick = { [weak self] in self?.onClick?() }
        stage.onFloorMoved = { [weak self] old in self?.floorMoved(from: old) }
        stage.box.onChoice = { [weak self] in self?.chose($0) }
        stage.lastTidyCount = { [weak self] in self?.lastTidyCount ?? 0 }
        listen.onWords = { [weak self] words in
            guard let self, self.state == .listening, !self.typed else { return }
            self.stage.box.hear(words)
        }
        var gotKeys = true
        if options.ownsShortcut {
            gotKeys = hotkey.start { [weak self] pressed in self?.shortcut(pressed) }
            out("shortcut \(options.shortcutName): \(gotKeys ? "ready" : "taken by another app")")
        }

        guard options.helloAtStart || askPermissions else {
            onReady?()
            return
        }

        // First get every permission out of the way, so nothing pops up mid-tidy.
        // Then say hello once so it is clear he is running, and get out of the way.
        setState(.busy)
        stage.appear()
        stage.box.isHidden = false
        stage.box.tell("Getting ready. Click Allow if macOS asks.")
        Task { [weak self] in
            if self?.askPermissions == true { await Permissions.askAll() }
            guard let self else { return }
            if !self.options.helloAtStart {
                self.setState(.hidden)
                self.stage.disappear()
            } else if gotKeys {
                self.tell("Hold \(self.options.shortcutName) and tell me how to tidy up.", for: 5)
            } else {
                self.tell("Another app is using \(self.options.shortcutName), so I can't hear the shortcut.", for: 15)
            }
            self.onReady?()
        }
    }

    /// How many files the last tidy moved. 0 means nothing to put back.
    public var lastTidyCount: Int { tidy.mover.lastTidy()?.count ?? 0 }

    // MARK: The shortcut

    /// The shortcut went down (`true`) or came up (`false`). A host that owns
    /// the shortcut calls this. Hold, talk and let go sends what was said. A tap
    /// opens him and leaves the box open, and a second tap sends him away.
    public func shortcut(_ pressed: Bool) {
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
            case .busy, .visiting:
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

    /// Bring him out with the box open, as a tap of the shortcut does.
    /// For a button or a menu item. Does nothing while he is busy.
    public func call() {
        guard state == .hidden || state == .telling || isResting else { return }
        stage.boxFollowsHim = false
        beginListening(question: nil)
    }

    /// Send him away. Does nothing while he is busy.
    public func dismiss() { hide() }

    // MARK: Listening

    private func beginListening(question: String?, takeKeys: Bool = true, listenToo: Bool = true) {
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
        if listenToo { startVoice() }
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

    /// Put the last tidy back. From his right-click menu, or a button in the host.
    public func putBack() {
        guard state != .busy, state != .visiting || isResting else { return }
        listen.stop()
        hideLater?.cancel()
        stage.boxFollowsHim = false
        setState(.busy)
        stage.giveKeysBack()
        stage.sprite.pose = .think
        stage.box.isHidden = false
        stage.appear()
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
        guard state != .busy, state != .visiting else { return }
        hideLater?.cancel()
        listen.stop()
        if staysOut, state != .hidden {
            // He lives out here: back to resting at his spot, not away.
            stage.giveKeysBack()
            rest()
            return
        }
        setState(.hidden)
        stage.disappear()
    }

    // MARK: Living on the desk

    /// With this on he does not go away when he is done with something: he rests at his
    /// spot by the Dock. The user's words: "it just sits, lives on your desk ... after it
    /// cleans up files, or between tasks, it will just sit on your desktop".
    public var staysOut = false

    /// You clicked him.
    public var onClick: (() -> Void)?

    /// His spot by the Dock, in screen coordinates: where the middle of him is at home.
    public var homeSpot: NSPoint {
        if stage.home == .zero { stage.place() }
        return stage.window.convertPoint(toScreen: NSPoint(x: stage.home.midX, y: stage.home.midY))
    }

    /// He is out, at his spot, with nothing on and nothing to say.
    public var isResting: Bool {
        state == .visiting && arrived && !stage.isAway && stage.box.isHidden
    }

    /// He is out and standing somewhere, not on his way: he can be given words.
    public var isStanding: Bool {
        state == .visiting && arrived && !falling
    }

    /// How long his drop takes when the Dock goes from under him: the time to the landing
    /// mark in his `emerge` clip, which the host knows.
    public var fallTime: () -> Double = { 0.4 }
    /// True while he drops to the bottom of the screen or hops back up onto the Dock.
    private var falling = false

    /// The line he stands on moved while he was at home on it: a full-screen app came to
    /// the front and took the Dock away, or left and brought it back. He looks surprised
    /// and drops to the bottom of the screen, or hops back up, and goes on as he was. The
    /// user (12 Dec 2026): "he'll drop to the bottom of the screen because he can't stand
    /// on anything ... a funny little animation of him dropping on the screen, a little
    /// surprise face".
    private func floorMoved(from old: NSRect) {
        let home = stage.home
        // Only while he is standing there with nothing on. Otherwise he is just put on it.
        guard state == .visiting, arrived, !falling else {
            stage.sprite.frame = home
            return
        }
        falling = true
        visitTurn += 1
        let mine = visitTurn
        let was = stage.sprite.pose
        let target = NSPoint(x: home.midX, y: home.midY)
        out(home.minY < old.minY ? "the Dock went: he drops" : "the Dock is back: he hops up")
        Task { @MainActor in
            let done = home.minY < old.minY
                ? await show.fall(to: target, hang: 0.28, in: fallTime())
                : await show.hop(to: target)
            falling = false
            // A visit or a walk took over on the way: that is where he is going now.
            guard done, visitTurn == mine, state == .visiting else { return }
            // He gets his balance back before he goes on as he was.
            if home.minY < old.minY { try? await Task.sleep(for: .milliseconds(260)) }
            guard visitTurn == mine, state == .visiting else { return }
            // Unless he was given another pose on the way down.
            if stage.sprite.pose == .emerge || stage.sprite.pose == .startle { stage.sprite.pose = was }
            stage.isAway = false
            stage.place()
        }
    }

    /// He comes out at his spot by the Dock, with no drop and no walk, and rests there.
    /// False while he is listening or in the middle of a tidy.
    public func comeOut() -> Bool {
        guard state == .hidden || state == .telling else { return false }
        rest()
        return true
    }

    /// While he is out: he walks back to his spot by the Dock and rests there. False if
    /// he is not out, or another move took over on the way.
    public func goHome(as walking: CharacterView.Pose = .walk) async -> Bool {
        guard state == .visiting else { return false }
        visitTurn += 1
        let mine = visitTurn
        arrived = false
        waiting = nil
        stage.box.isHidden = true
        if stage.home == .zero { stage.place() }
        let home = NSPoint(x: stage.home.midX, y: stage.home.midY)
        let here = stage.sprite.frame
        if hypot(here.midX - home.x, here.midY - home.y) > 2 {
            await show.go(to: home, as: walking, speed: walking == .stroll ? 220 : 420)
            guard visitTurn == mine, state == .visiting else { return false }
        }
        rest()
        return true
    }

    /// At his spot, idle, with no words: where he is between things.
    private func rest() {
        hideLater?.cancel()
        arrived = true
        waiting = nil
        stage.box.isHidden = true
        stage.boxFollowsHim = true
        stage.sprite.pose = .idle
        stage.isAway = false
        stage.appear()
        if state != .visiting { setState(.visiting) }
    }

    /// Tidy with these words while he is out on the desk: he walks to his spot and gets on
    /// with it, as `tidyUnasked` does from away. False if another move took over.
    public func tidyFromDesk(_ instruction: String) async -> Bool {
        guard state == .visiting else { return tidyUnasked(instruction) }
        guard await goHome() else { return false }
        stage.boxFollowsHim = false
        beginListening(question: nil, takeKeys: false, listenToo: false)
        stage.box.hear(instruction)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            MainActor.assumeIsolated { self?.send(instruction) }
        }
        return true
    }

    private func setState(_ new: State) {
        state = new
        out("state: \(new.rawValue)")
        onStateChange?(new)
    }

    // MARK: A visit from the manager

    /// Counts visits and leavings, so one that is overtaken stops where it is.
    private var visitTurn = 0
    /// He has reached the window. Until then a new pose or line waits: he is still walking.
    private var arrived = false
    /// A pose and words asked for while he was still on his way. He takes them up when he gets there.
    private var waiting: (pose: CharacterView.Pose, line: String?, choices: [String])?
    /// One of the answers under his words was pressed: its place in the list he was given.
    public var onChoice: ((Int) -> Void)?

    /// He comes out and goes to a point on the screen (screen coordinates: where the middle
    /// of his body ends up), then stands there as `stand`, saying `line` with `choices` under it.
    ///
    /// With `from` he does not walk out from the Dock: he drops out of that point (the notch)
    /// in `fall` seconds, lands straight below it at the height of `screenPoint` (`landed` is
    /// called as he touches down), and walks over from there if it is far. `walking` is how
    /// he goes over: `.march` is quick and cross, `.stroll` slow. A march ends with the paw
    /// he bonks with on the point (`Show.march`); any other walk with his middle on it.
    /// Returns false, and does nothing, while he is listening or in the middle of a tidy.
    public func visit(at screenPoint: NSPoint, from start: NSPoint? = nil, fall: Double = 0.45, settle: Double = 0.22,
                      saying line: String?, choices: [String] = [], landed: (() -> Void)? = nil,
                      walking: CharacterView.Pose = .march, stand: CharacterView.Pose = .scold) async -> Bool {
        guard state == .hidden || state == .telling || state == .visiting else { return false }
        let alreadyOut = state == .visiting && stage.isShowing
        visitTurn += 1
        let mine = visitTurn
        arrived = false
        waiting = nil
        hideLater?.cancel()
        listen.stop()
        setState(.visiting)
        let target = stage.window.convertPoint(fromScreen: screenPoint)
        if let start, !alreadyOut {
            let top = stage.window.convertPoint(fromScreen: start)
            // Away from the Dock before the stage shows, so he never flashes up there first.
            stage.isAway = true
            stage.boxFollowsHim = true
            // In the mood of the walk to come (cross for a march), so he lands as he goes on.
            stage.sprite.pose = walking
            stage.appear()
            // As far as he falls in that time: a short pop for a clip that lands early.
            let bottom = max(min(target.y, top.y - 60), top.y - Self.reach(falling: fall))
            await show.drop(from: top, to: NSPoint(x: top.x, y: bottom), in: fall)
            guard visitTurn == mine, state == .visiting else { return false }
            out("landed")
            landed?()
            // He gets his balance back (the rest of his landing clip) before he goes on.
            try? await Task.sleep(for: .milliseconds(Int(settle * 1000)))
            guard visitTurn == mine, state == .visiting else { return false }
        } else {
            stage.appear()
        }
        let here = stage.sprite.frame
        if walking == .march {
            // A march is to something he is going to bonk: he stands so that his paw
            // comes down on the point, not with his middle on it.
            await show.march(to: target)
            guard visitTurn == mine, state == .visiting else { return false }
        } else if hypot(here.midX - target.x, here.midY - target.y) > 24 {
            await show.go(to: target, as: walking, speed: 300)
            guard visitTurn == mine, state == .visiting else { return false }
        }
        arrive(as: stand, saying: line, choices: choices)
        return true
    }

    /// How fast he falls out of the notch, in points a second each second.
    public static let gravity: CGFloat = 9000

    /// How far he falls in `seconds`: the drop out of the notch takes the time to the landing
    /// mark in his clip, so a clip that lands early makes a short drop.
    public static func reach(falling seconds: Double) -> CGFloat {
        0.5 * gravity * CGFloat(seconds * seconds)
    }

    /// While he is out: he walks to a point as `walking` and stands there as `stand`.
    /// False if he is not out, or another move took over on the way.
    public func move(to screenPoint: NSPoint, as walking: CharacterView.Pose = .stroll, then stand: CharacterView.Pose,
                     saying line: String? = nil, choices: [String] = []) async -> Bool {
        guard state == .visiting else { return false }
        visitTurn += 1
        let mine = visitTurn
        arrived = false
        waiting = nil
        let target = stage.window.convertPoint(fromScreen: screenPoint)
        if walking == .march {
            // As in `visit`: his paw lands on the point. The user (12 Dec 2026), after a
            // merge had him standing with his middle on the button: "it's not going up to
            // the tab with the close button and bonking the close button. It's just
            // standing in the middle of it and bonking it."
            await show.march(to: target)
        } else {
            await show.go(to: target, as: walking, speed: walking == .stroll ? 220 : 520)
        }
        guard visitTurn == mine, state == .visiting else { return false }
        arrive(as: stand, saying: line, choices: choices)
        return true
    }

    private func arrive(as stand: CharacterView.Pose, saying line: String?, choices: [String]) {
        arrived = true
        let next = waiting ?? (stand, line, choices)
        waiting = nil
        strike(next.pose, saying: next.line, choices: next.choices)
    }

    /// The space he takes up on the screen while he is out. Nil while he is away.
    public var whereHeIs: NSRect? {
        guard stage.isShowing else { return nil }
        return stage.window.convertToScreen(stage.sprite.frame)
    }

    /// Where his body is on the screen while he is out: the part of his view he fills
    /// (`CharacterView.bodyRect`), not the whole view. Nil while he is away.
    public var whereHisBodyIs: NSRect? {
        guard stage.isShowing else { return nil }
        let view = stage.sprite.frame, body = stage.sprite.bodyRect
        return stage.window.convertToScreen(NSRect(x: view.minX + body.minX, y: view.minY + body.minY,
                                                   width: body.width, height: body.height))
    }

    /// Where the middle of him is when he stands on the Dock line, in screen coordinates.
    /// For a host that wants him to land on the floor.
    public var floorHeight: CGFloat {
        if stage.home == .zero { stage.place() }
        return stage.window.convertPoint(toScreen: NSPoint(x: stage.home.midX, y: stage.home.midY)).y
    }

    /// Change his pose and his words while he stands there. nil takes the words away.
    /// `choices` are answers you can press under the words (see `onChoice`). Asked for
    /// while he is still on his way, it waits until he gets there.
    public func strike(_ pose: CharacterView.Pose, saying line: String?, choices: [String] = []) {
        guard state == .visiting else { return }
        guard arrived else {
            waiting = (pose, line, choices)
            return
        }
        stage.sprite.pose = pose
        stage.boxFollowsHim = true
        if let line {
            out("says: \(line)\(choices.isEmpty ? "" : " [" + choices.joined(separator: " | ") + "]")")
            stage.box.tell(line, choices: choices)
            stage.box.isHidden = false
            stage.placeBox()
        } else {
            stage.box.isHidden = true
        }
    }

    private func chose(_ place: Int) {
        guard state == .visiting else { return }
        out("chose: \(place)")
        onChoice?(place)
    }

    /// He walks home and goes away, with a last line by the Dock if there is one.
    public func leave(saying line: String? = nil) async {
        guard state == .visiting else { return }
        visitTurn += 1
        let mine = visitTurn
        arrived = false
        waiting = nil
        await show.comeHome()
        guard visitTurn == mine, state == .visiting else { return }
        stage.boxFollowsHim = false
        if let line {
            tell(line, for: 4)
        } else {
            setState(.hidden)
            stage.disappear()
        }
    }

    /// He walks to just under `top` (the notch, in screen coordinates), crouches, springs up
    /// into it and is gone. `crouch` is the time to the take-off mark in his `retreat` clip.
    public func goUp(into top: NSPoint, crouch: Double = 0.3, rise: Double = 0.32) async {
        guard state == .visiting else { return }
        visitTurn += 1
        let mine = visitTurn
        arrived = false
        waiting = nil
        stage.box.isHidden = true
        let end = stage.window.convertPoint(fromScreen: top)
        let here = stage.sprite.frame
        if abs(here.midX - end.x) > 6 {
            await show.go(to: NSPoint(x: end.x, y: here.midY), as: .walk, speed: 620)
            guard visitTurn == mine, state == .visiting else { return }
        }
        await show.springUp(to: end, crouch: crouch, rise: rise)
        guard visitTurn == mine, state == .visiting else { return }
        out("gone up")
        stage.boxFollowsHim = false
        stage.isAway = false
        stage.sprite.pose = .idle
        setState(.hidden)
        stage.disappear()
        stage.place()
    }

    // MARK: Tidying without being asked

    /// How many loose files sit on the Desktop. Folders do not count. nil if he may not look.
    public func looseFileCount() -> Int? {
        (try? DesktopList.items(in: tidy.mover.desktop))?.filter { !$0.isFolder }.count
    }

    /// Tidy with these words, as if you had said them: he comes out, shows the words and
    /// gets on with it. The microphone and the keyboard are left alone.
    /// False, and nothing happens, unless he is hidden or only reporting.
    public func tidyUnasked(_ instruction: String) -> Bool {
        guard state == .hidden || state == .telling else { return false }
        beginListening(question: nil, takeKeys: false, listenToo: false)
        stage.box.hear(instruction)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            MainActor.assumeIsolated { self?.send(instruction) }
        }
        return true
    }

    // MARK: For testing

    /// Acts as if these words were said: shows them in the box and sends them.
    /// It never takes the keyboard, so it cannot get in the way of real typing.
    public func pretend(said words: String) {
        guard state != .busy, state != .visiting else { return }
        voice = false
        beginListening(question: nil, takeKeys: false)
        stage.box.hear(words)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            MainActor.assumeIsolated { self?.send(words) }
        }
    }

    /// Where he stands and whether clicks land on him and pass through everywhere
    /// else. Call it while he is on screen. Returns the lines to print and whether
    /// every check passed.
    public func selfCheck() -> (lines: [String], passed: Bool) {
        var lines: [String] = []
        let body = stage.sprite.convert(stage.sprite.bodyRect, to: nil)
        if let dock = stage.dock {
            lines.append("Dock top \(dock.top), right end \(dock.rightEnd) (\(dock.source.rawValue)), body at \(body)")
        }
        let box = stage.box.frame
        func screen(_ point: NSPoint) -> NSPoint { stage.window.convertPoint(toScreen: point) }
        let onHim = stage.wantsMouse(at: screen(NSPoint(x: body.midX, y: body.midY)))
        let onBox = stage.wantsMouse(at: screen(NSPoint(x: box.midX, y: box.midY)))
        let corner = stage.wantsMouse(at: screen(NSPoint(x: body.minX + 1, y: body.minY + 1)))
        let far = stage.wantsMouse(at: screen(NSPoint(x: body.midX, y: body.maxY + 200)))
        lines.append("check: click on him caught = \(onHim), on text box caught = \(onBox), corner passes = \(!corner), elsewhere passes = \(!far)")
        lines.append("check: window level = \(stage.window.level.rawValue), window frame = \(stage.window.frame), box = \(box)")
        return (lines, onHim && onBox && !corner && !far)
    }
}
