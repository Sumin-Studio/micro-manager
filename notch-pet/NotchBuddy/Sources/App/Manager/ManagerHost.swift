import AppKit
import DeskPet
import ManagerKit
import SwiftUI

/// Something he closed or put away, kept so it can be brought back. Only in memory:
/// it is gone when the app quits.
struct ClosedThing: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var url: String?
    var app: String
    var bundleID: String
    var at: Date
}

/// The manager half of Micro Manager. The rules are the ManagerKit package (`manager/`).
/// This class feeds them what is in front, and turns what they decide into what you see:
/// his mood in the notch, his call when he notices, the drop out of the notch onto the desk
/// when he gets cross, the tab closing, and the spring back up.
///
/// He is in one place at a time (`Whereabouts`): in the notch, where he calls you, or out on
/// the desk. Never on a call and walking about at once.
///
/// The day, as the user described it (12 Dec 2026): when the app is first opened and at
/// the start of each day he rings, and on that call you set today's working hours and
/// today's banned sites. Then he lives on the desk. He watches for those hours, tells you
/// off, closes what is on the block list if he has to, and rests at his spot between
/// things. Call him (a click on him or on the notch) and he can tidy the Desktop.
/// He only watches and closes during the hours you gave him.
@MainActor
final class ManagerHost: ObservableObject {
    static let shared = ManagerHost()
    private init() {}

    @Published private(set) var mood: Mood = .off
    @Published private(set) var session: Session?
    @Published private(set) var seen: Seen?
    @Published private(set) var offence: Offence?
    @Published private(set) var closesIn: Int?
    @Published private(set) var lastLine = ""
    @Published private(set) var lastReport: Report?
    @Published private(set) var closedThings: [ClosedThing] = []
    @Published private(set) var blockList: [String] = BlockList.starter
    @Published private(set) var onDuty = false
    /// Ask Claude about what is not on the block list. Off until you switch it on.
    @Published private(set) var asksClaude = false
    /// Why Claude did not answer, when he did not.
    @Published private(set) var claudeTrouble: String?
    /// Things you told him are work, for good.
    @Published private(set) var alwaysFine: [String] = []
    /// Today's sessions added up.
    @Published private(set) var card = ReportCard([])
    /// File the Desktop without being asked when it gets too full.
    @Published private(set) var tidiesUnasked = false
    @Published private(set) var tidyOver = 30
    /// The manga-style bursts over the screen at his big moments. See Effects/.
    @Published private(set) var bigEffects = true
    /// He reads his lines out loud. Off until you switch it on.
    @Published private(set) var speaks = false
    /// Now and then in a calm session he comes down and walks the floor.
    @Published private(set) var walksTheFloor = true
    /// Practice: what is "in front" is made up, and nothing real is closed.
    @Published private(set) var practice = false
    @Published private(set) var speed: Double = 1

    private var manager = Manager()
    private var timer: Timer?
    private var looking = false
    /// He is in the middle of closing something: no looking until that is settled.
    private var closingNow = false
    private var lookedOnce = false
    private var ticks = 0
    private var pretended: Seen?
    private var lastCount: Int?
    /// When he last set off to walk over to your window.
    private var setOff: Date?
    /// He has said something about this stretch off task, so "Good." makes sense after it.
    private var spoke = false
    /// In the notch (on a call or not), or out on the desk. One place at a time.
    private var whereabouts = Whereabouts()
    /// Goes up each time something new happens on the desk, so an old wait does nothing.
    /// Anything new also starts his wait for the office over.
    private var deskTurn = 0 {
        didSet {
            office.stirred()
            officeTimer?.invalidate()
            officeTimer = nil
        }
    }
    /// What he said on his way down or back up. He says it once he gets there.
    private var held: Held?
    private struct Held {
        var line: String
        var buttons: [BubbleButton]
        var seconds: TimeInterval?
        var thenLeave: TimeInterval?
        var pose: CharacterView.Pose
    }
    /// The answers under his words on the desk, in order.
    private var deskButtons: [BubbleButton] = []

    /// The icon beside one of his answers in the desk box, by its words.
    func deskSymbol(for title: String) -> String? {
        deskButtons.first { $0.title == title }?.answer.symbol
    }
    /// When he next walks the floor.
    private var rounds = Rounds()
    private var saidCannotReach = false
    private let bubble = ManagerBubble()
    /// His call in the notch: for setting the day up, for when you call him, and for saying
    /// he is off to the office. See ManagerCall.
    private let call = ManagerCall.shared
    /// The call he sets the day up on. See SetupCall.
    private let setup = SetupCall()
    /// Today's hours, set on the setup call. nil until there has been one.
    @Published private(set) var day: DayPlan?
    /// He lives on your screen, not in the notch: he tells you off out on the desk, and
    /// only goes up into the notch for a call or to go back to his office.
    private var livesOnDesk: Bool { !Features.classic }
    /// When he goes back to the office: a few quiet minutes after he sat down at his spot.
    private var office = Office()
    private var officeTimer: Timer?
    /// He is in his office (the notch, out of sight), or was before the call that is on.
    /// A call that ends leaves him there. Coming down for anything takes him out of it.
    private var inOffice = false
    /// What the picks under his words mean, on a call you asked for.
    private enum Asked { case skip, tidy, setUp, access, quit, nothing }
    private var menu: [Asked] = []
    private var dayTimer: Timer?
    /// When he last rang to set the day up, so he does not ring again right after.
    private var lastRang = Date.distantPast
    /// Whether he was out on the desk at the last refresh.
    private var wasOut = false
    /// Browsers he has already said he cannot see into.
    private var saidBlind: Set<String> = []
    /// The scene of the run-through that is on (see "The run-through"). nil: none.
    private var run: RunThrough?
    /// The scene's moment has happened: it is over once he next sits down at his spot.
    private var sceneDone = false
    /// Goes up with each scene, so an old scene's waits do nothing.
    private var runTurn = 0
    /// What happens once the call that is on has folded away, in place of him going back
    /// to where he was. Used once.
    private var afterTheCall: (@MainActor @Sendable () -> Void)?
    /// How he looks on the call that is on. nil: as himself. Cross, on the run-through's
    /// telling-off. Back to nil when the call is over.
    private var callLook: BotState?
    /// The scene where you keep hanging up on him: which ring is on.
    private var ignored = RunThrough.Ignored()
    /// The smoke scene: he has sat down and his smoke is being timed.
    private var smoking = false

    // MARK: Settings

    static let blockKey = "managerBlockList"
    static let dutyKey = "managerOnDuty"
    static let taskKey = "managerTask"
    static let minutesKey = "managerMinutes"
    static let claudeKey = "managerAsksClaude"
    static let fineKey = "managerAlwaysFine"
    static let tidyKey = "managerTidiesUnasked"
    static let tidyOverKey = "managerTidyOver"
    static let lastTidyKey = "managerLastUnaskedTidy"
    /// Start the app with `-managerPractice YES` and he watches a made-up front window
    /// (set with a link) and only pretends to close things. `-managerSpeed 10` makes the
    /// whole ladder ten times faster. Both are for trying things out and for tests.
    /// A practice run starts from the settings a new user has, and saves nothing.
    static let effectsKey = "managerEffects"
    static let speaksKey = "managerSpeaks"
    static let floorKey = "managerWalksTheFloor"
    /// Today's hours, as the setup call left them (a `DayPlan`, as JSON).
    static let dayKey = "managerDay"
    /// True once the setup call has been finished at least once.
    static let setUpKey = "managerSetUp"
    /// True once macOS has been sent to its Accessibility list for him, so the setup call
    /// does not bring it up every morning.
    static let askedWindowsKey = "managerAskedWindows"
    static let practiceKey = "managerPractice"
    static let speedKey = "managerSpeed"

    static var lastTask: String { UserDefaults.standard.string(forKey: taskKey) ?? "" }
    static var lastMinutes: Int {
        let saved = UserDefaults.standard.integer(forKey: minutesKey)
        return saved > 0 ? saved : 25
    }

    // MARK: Life

    func start() {
        let defaults = UserDefaults.standard
        practice = defaults.bool(forKey: Self.practiceKey)
        let wanted = defaults.double(forKey: Self.speedKey)
        speed = practice && wanted > 1 ? wanted : 1
        if !practice {
            if let saved = defaults.stringArray(forKey: Self.blockKey) { blockList = saved }
            alwaysFine = defaults.stringArray(forKey: Self.fineKey) ?? []
            onDuty = defaults.bool(forKey: Self.dutyKey)
            asksClaude = defaults.bool(forKey: Self.claudeKey)
            tidiesUnasked = defaults.bool(forKey: Self.tidyKey)
            let over = defaults.integer(forKey: Self.tidyOverKey)
            if over > 0 { tidyOver = over }
            lastUnasked = defaults.object(forKey: Self.lastTidyKey) as? Date
            bigEffects = defaults.object(forKey: Self.effectsKey) as? Bool ?? true
            speaks = defaults.bool(forKey: Self.speaksKey)
            walksTheFloor = defaults.object(forKey: Self.floorKey) as? Bool ?? true
            if let saved = defaults.data(forKey: Self.dayKey) { day = try? JSONDecoder().decode(DayPlan.self, from: saved) }
        }
        EffectBook.shared.load(saving: !practice)
        NotificationCenter.default.addObserver(forName: .avatarHit, object: nil, queue: .main) { [weak self] note in
            let clip = note.userInfo?["clip"] as? String ?? ""
            let kind = note.userInfo?["kind"] as? String ?? ""
            let poked = note.userInfo?["slap"] as? Bool ?? false
            MainActor.assumeIsolated { self?.landed(clip: clip, kind: kind, poked: poked) }
        }

        manager = Manager(blockList: BlockList(blockList), ladder: Ladder().faster(by: speed))
        manager.onDuty = onDuty
        manager.asksClaude = asksClaude
        manager.alwaysFine = Set(alwaysFine)
        DayLog.shared.load(saving: !practice)
        card = ReportCard(DayLog.shared.today)
        bubble.onAnswer = { [weak self] in self?.answer($0) }
        call.onAnswer = { [weak self] in self?.answer($0) }
        call.onSound = { [weak self] in self?.sound($0) }
        call.onOver = { [weak self] in
            self?.whereabouts.hungUp()
            self?.callOver()
        }
        call.speed = speed
        rounds = Rounds(speed: speed)
        office = Office(speed: speed)
        // An answer pressed under his words on the desk.
        DeskPetHost.shared.onChoice = { [weak self] place in
            guard let self, place < self.deskButtons.count else { return }
            let said = self.deskButtons[place].answer
            out("manager: you said \(said.yourWords)")
            self.deskButtons = []
            self.answer(said)
        }
        DeskPetHost.shared.onClick = { [weak self] in self?.askOnTheDesk() }
        refresh()
        retime()
        retimeTidy()
        if livesOnDesk { openTheDay() }
        if practice { out("manager: practice, \(Int(speed)) times faster") }
        Task { out("manager: \(await whatHeCanSee())") }
    }

    /// One line for the log: what macOS lets him read right now. It asks for nothing.
    private func whatHeCanSee() async -> String {
        var parts = ["window titles \(AXIsProcessTrusted() ? "allowed" : "not allowed")"]
        for browser in BrowserTabs.installed() {
            let running = BrowserTabs.isRunning(browser)
            let access = await BrowserTabs.access(to: browser)
            parts.append("tabs in \(browser.name) \(running ? access.word : "not running")")
        }
        return "he can see: " + parts.joined(separator: ", ")
    }

    /// The clock runs only while he is watching.
    private func retime() {
        let wanted = manager.isWatching
        if wanted, timer == nil {
            let clock = Timer(timeInterval: practice ? 0.25 : 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            RunLoop.main.add(clock, forMode: .common)
            timer = clock
        } else if !wanted, let clock = timer {
            clock.invalidate()
            timer = nil
        }
    }

    /// He is in the middle of a tidy (listening, carrying, saying what he did).
    private var tidying: Bool {
        switch DeskPetHost.shared.state {
        case .listening, .busy, .telling: return true
        case .hidden, .visiting: return false
        }
    }

    private func tick() {
        // On a call that asks you things, and in the middle of a tidy, he is not watching.
        guard manager.isWatching, !looking, !closingNow, !call.asking, !tidying else { return }
        ticks += 1
        // Every two seconds is enough until he is on his way over. Then every second, for the countdown.
        if !practice && mood < .marching && ticks % 2 == 1 { return }
        looking = true
        Task { @MainActor in
            let seen = practice ? pretended : await ActivityWatcher.look()
            looking = false
            if !lookedOnce {
                lookedOnce = true
                out("manager: looking (the app and tab in front, kept in memory only)")
            }
            // What was in front a moment ago says nothing once he has started closing it.
            guard !closingNow else { return }
            // He can only count down and close from your window, never from a call or his
            // office, and not while he is still running over: the count starts when he is there.
            manager.outOfReach = whereabouts.place != .desk || comingOver
            let verdict = manager.look(now: Date(), seen: seen)
            apply(verdict, seen: seen)
            maybeWalkTheFloor(seen: seen)
            if let seen { hintIfBlind(seen) }
        }
    }

    // MARK: What the rules decided

    private func apply(_ verdict: Verdict, seen: Seen?) {
        let was = mood
        self.seen = seen
        closesIn = verdict.closesIn
        refresh()
        if mood != was {
            out("manager: \(mood)")
            if mood == .suspicious {
                // He has seen it. The stare, and nothing said. The user (12 Dec 2026) missed
                // "the suspicious effects" once caught meant closed: the look is back, and
                // it takes no time from the five seconds (`Ladder.notice`).
                sound("suspicious")
                effect(.suspicious)
                if livesOnDesk, DeskPetHost.shared.isResting { DeskPetHost.shared.strike(.suspect, saying: nil) }
            }
        }

        for event in verdict.events { handle(event) }

        // He waits at the walk over until he is by your window. If the desk would not have him
        // (a tidy was on) he is back in the notch, so he tries again every 10 seconds.
        if verdict.mood == .marching, manager.outOfReach, whereabouts.place == .notch, !call.isOn,
           let offence = verdict.offence, Date().timeIntervalSince(setOff ?? .distantPast) > 10 / speed {
            handle(.march(offence))
        }

        if verdict.mood == .countdown, let offence = verdict.offence, let left = verdict.closesIn, left != lastCount {
            lastCount = left
            sound("tick")
            if left <= 3 { effect(.count, saying: "\(left)") }
            let line = Lines.countdown(offence, seconds: left)
            // He only counts down out on the desk, by your window (`Manager.outOfReach`).
            if livesOnDesk {
                // 3, 2, 1 is the effect by him. His few words stay in his box while he
                // counts, and there is nothing to answer. With the big effects off the
                // number goes in the box.
                if bigEffects { voice(line) } else { say(line) }
            } else if !counted {
                // Out loud, the whole line the first time and then only the number: a
                // second is too short for the sentence.
                say(line, buttons: answers())
            } else {
                say(line, buttons: answers(), aloud: "\(left)")
            }
            counted = true
        }
        if verdict.mood != .countdown {
            lastCount = nil
            counted = false
        }
    }

    private func handle(_ event: Event) {
        switch event {
        case .doubt(let offence):
            // Only a guess gets here (something he cannot close). On the desk he asks
            // nothing: the user wants no "What are you doing?" box. (The fork's way: from
            // the notch he calls and asks.)
            if livesOnDesk { break }
            spoke = true
            let line = Lines.checkIn(offence, task: session?.task ?? "")
            let buttons = answers(for: offence)
            onTheCall(about: offence) { [weak self] in
                guard let self, self.offence != nil else { return }
                self.say(line, buttons: buttons, pose: .watch)
            }
        case .scold(let offence):
            let task = session?.task ?? ""
            spoke = true
            let line: String
            switch offence.kind {
            case .site, .app: line = Lines.scold(offence, task: task)
            case .title:      line = Lines.scoldBlind(offence, task: task)
            case .judged:     line = Lines.scoldJudged(offence, task: task)
            case .scrolling:  line = Lines.scoldScrolling(offence, minutes: max(1, manager.scrolledMinutes), task: task)
            }
            let buttons = answers(for: offence)
            if livesOnDesk {
                // Only a guess gets here. One short line out on the desk, nothing to
                // answer, and he goes back to his spot.
                sound("scold")
                say(line, for: 5, pose: .scold)
                break
            }
            // On the call (he rings back if you hung up), or out on the desk if he is there.
            // He starts, the effect has the screen for a moment, then he speaks.
            onTheCall(about: offence) { [weak self] in
                // You may have gone back to work while it rang.
                guard let self, self.offence != nil else { return }
                self.sound("scold")
                NotificationCenter.default.post(name: .avatarClip, object: "notice")
                self.say(line, buttons: buttons, after: self.effect(.scold))
            }
        case .march(let offence):
            setOff = Date()
            sound("march")
            let target = marchTarget(for: offence)
            if livesOnDesk {
                // Caught. He runs to your window, says a few words there and counts 3, 2, 1.
                // That is the one warning: no box to answer and no telling-off first. The
                // user (12 Dec 2026): "If I get caught on X, 3, 2, 1, countdown, close. We
                // don't need a dialogue box ... Just go for it".
                let line = Lines.caught(offence)
                spoke = true
                onHisWay = true
                menu = []
                let onTheDesk = whereabouts.out
                if onTheDesk {
                    deskTurn += 1
                    deskButtons = []
                    lastLine = line
                    out("manager says: \(line)")
                    voice(line)
                    // The rumble goes with him as he runs. (From the notch it starts as he lands.)
                    effect(.march)
                }
                Task { @MainActor in
                    // For a tab he goes to the close button on the tab itself.
                    let button = await bonkTarget(for: offence, otherwise: target)
                    // You went back to work while he looked for it.
                    guard onHisWay else { return }
                    if onTheDesk {
                        _ = await DeskPetHost.shared.move(to: button, as: .march, then: .scold, saying: line)
                        onHisWay = false
                    } else {
                        comeDown(to: button, saying: line, landing: { [weak self] in self?.effect(.march) },
                                 then: { [weak self] in self?.onHisWay = false })
                    }
                }
                break
            }
            let line = Lines.marching(offence), buttons = answers()
            if whereabouts.out {
                // Already out on the desk: he marches over to the window.
                deskTurn += 1
                deskButtons = buttons
                Task { _ = await DeskPetHost.shared.move(to: target, as: .march, then: .scold, saying: line,
                                                        choices: buttons.map(\.title)) }
            } else if call.isOn, !livesOnDesk {
                // He says so on the call, leaves it, and drops out of the notch.
                call.ring(about: Lines.callTopic(offence)) { [weak self] in
                    guard let self, self.offence != nil else { return }
                    self.say(line)
                    self.comeDown(to: target, buttons: buttons, landing: { [weak self] in self?.effect(.march) })
                }
            } else {
                comeDown(to: target, saying: line, buttons: buttons, landing: { [weak self] in self?.effect(.march) })
            }
        case .close(let offence):
            // The bang, its sound and the tab going all wait for his arms to come down.
            Task { await close(offence) }
        case .backOnTask:
            onHisWay = false
            if livesOnDesk {
                // You left it. He says nothing and goes back to his spot. If he had set
                // off for it, the smile plays by him: no words of his own.
                sound("relief")
                if spoke { effect(.relief) }
                settle()
                call.stretchOver()
                spoke = false
                break
            }
            // He hangs up, or goes back up into the notch, once he has said it. A call nobody
            // picked up is a missed call.
            if spoke {
                sound("relief")
                say(Lines.backOnTask(), for: 2.5, after: effect(.relief), thenLeave: 1.4, pose: .idle)
            } else {
                if !livesOnDesk { call.hangUp(after: 0) }
                goBackUp()
            }
            call.stretchOver()
            spoke = false
        case .nag(let offence, let minutes):
            say(Lines.nag(offence, minutes: minutes), for: 8)
        case .scrolling(let offence, let minutes):
            say(Lines.scrollingNag(offence, minutes: minutes), for: 8)
        case .wonder(let question):
            Task { await ask(question) }
        case .sessionOver(let report):
            sound("review")
            record(report)
            review(report)
            call.stretchOver()
            rounds.stop()
            retime()
            checkDesktopLater()
        }
    }

    /// From the Manager page: he rings once so you can see his call. Nothing is watched or closed.
    func tryCall() {
        guard !call.isOn, whereabouts.place == .notch else { return }
        _ = whereabouts.ring()
        bubble.hide()
        call.ring(about: Lines.testCallTopic) { [weak self] in
            self?.say(Lines.testCall(), thenLeave: 3)
        }
    }

    /// He is on a call with you about `offence`, ringing first if he is not. `then` runs once
    /// you are on. What he says goes in the call's chat in place of the bubble.
    /// Out on the desk there is no call: `then` runs at once, and he says it there.
    /// Only the fork's way of living in the notch uses this now: see `onScreen`.
    private func onTheCall(about offence: Offence, then: @escaping @MainActor @Sendable () -> Void = {}) {
        guard whereabouts.ring() else { return then() }
        if !call.isOn { bubble.hide() }
        call.ring(about: Lines.callTopic(offence), then: then)
    }

    /// He says it out on the desk, where you can see him, never on a call. The user
    /// (12 Dec 2026): "it's a pet that lives on your screen, so calls should be really for
    /// setting things up". From his office, or from a call that is on, he drops out of the
    /// notch and says it under it. Already out, he says it where he stands.
    private func onScreen(_ line: String, buttons: [BubbleButton] = [], pose: CharacterView.Pose,
                          landing: (@MainActor @Sendable () -> Void)? = nil) {
        if whereabouts.inNotch {
            comeDown(to: landingSpot, saying: line, buttons: buttons, walking: .walk, stand: pose, landing: landing)
        } else {
            say(line, buttons: buttons, pose: pose)
        }
    }

    /// Copy the rules' state out for the views, and show his mood in the notch.
    private func refresh() {
        mood = manager.mood
        offence = manager.offence
        session = manager.session
        if mood != .countdown { closesIn = nil }

        let look: BotState?
        // Out on the desk he is not in the notch at all: the bare notch, until he is back.
        if whereabouts.out {
            look = nil
        } else if livesOnDesk {
            // In his office he sits in the notch, small, and watches. The user (12 Dec
            // 2026): the notch "should be shown permanently with him, kind of looking.
            // It's almost like him observing". He has seen you on a banned site: the
            // side-eye, before he comes down for it. On a call the call has him.
            if call.isOn {
                look = callLook
            } else if inOffice, whereabouts.place == .notch {
                look = mood == .suspicious ? .suspicious : .watching
            } else {
                look = nil
            }
        } else {
            look = notchLook
        }
        // He has left the notch for the desk: the island has nothing to show and rests.
        if livesOnDesk, whereabouts.out != wasOut {
            wasOut = whereabouts.out
            if wasOut { NotificationCenter.default.post(name: .islandRest, object: nil) }
        }
        if AppState.shared.managerState != look {
            AppState.shared.managerState = look
            // A closed notch with no agent in it is the bare notch, with him out of sight.
            // So each new look opens it up enough to show him.
            if look != nil { NotificationCenter.default.post(name: .managerReveal, object: nil) }
        }
    }

    /// His mood as a look in the notch.
    private var notchLook: BotState? {
        let look: BotState?
        switch mood {
        case .off:                  look = nil
        // On duty outside a session he looks like himself until something is wrong.
        case .watching:             look = session == nil ? nil : .watching
        case .suspicious:           look = .suspicious
        case .scolding:             look = .scolding
        case .marching, .countdown: look = .marching
        case .closing:              look = .closing
        }
        return look
    }

    /// What you can say back when he tells you off. On the desk: nothing. The user (12 Dec
    /// 2026): "There are just way too many dialogue boxes as well, way too many chances ...
    /// Is my manager giving me 10,000 outs? No, he just calls me out and changes it." A skip
    /// and "I quit" are things you ask him for, by clicking him (`whatYouCanAsk`). An hour
    /// before that the user had asked for those two and nothing else under a telling-off
    /// ("there shouldn't be any 'This is work' option. There should only be 'Ask for
    /// skips' and 'I quit'"), which is what the fork's way still shows.
    private func answers(for offence: Offence? = nil, canBlock: Bool = true) -> [BubbleButton] {
        guard !livesOnDesk, let session else { return [] }
        var buttons: [BubbleButton] = []
        if session.snoozesLeft > 0 {
            buttons.append(BubbleButton(answer: .fiveMore, title: "Ask for a skip (\(session.snoozesLeft) left)"))
        }
        buttons.append(BubbleButton(answer: .quit, title: "I quit"))
        return buttons
    }

    /// One of his sounds, by name. Silent until there is a file for it: see docs/SOUNDS.md.
    private func sound(_ name: String) {
        out("manager sound: \(name)")
        SoundEngine.shared.play(name)
    }

    // MARK: When something lands

    private var slamWaiting: CheckedContinuation<Void, Never>?
    private var lastThump = Date.distantPast

    /// Waits for his arms to come down, and no longer than `seconds`.
    private func slam(atMost seconds: TimeInterval) async {
        await withCheckedContinuation { waiting in
            slamWaiting = waiting
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
                MainActor.assumeIsolated { self?.slammed() }
            }
        }
    }

    private func slammed() {
        slamWaiting?.resume()
        slamWaiting = nil
    }

    /// Something landed in a clip the 3D model is playing (see SceneAvatar). The notch
    /// and the desk copy of him both say so: the first one counts.
    private func landed(clip: String, kind: String, poked: Bool) {
        guard kind == "hit" else { return }
        if clip == "close" { slammed() }
        if let waiting = onMark, waiting.clip == clip {
            onMark = nil
            effect(waiting.moment)
        }
        // Poked, he thumps the desk back at you: a small burst of its own.
        if poked, bigEffects, Date().timeIntervalSince(lastThump) > 0.6 {
            lastThump = Date()
            effect(.thump)
        }
    }

    /// An effect waiting for the hit mark of the clip he is playing: his point, the card up.
    private var onMark: (clip: String, moment: Moment)?

    /// The moment's effect on the hit mark in `clip`, or now if the model has no mark there.
    private func effect(_ moment: Moment, onTheMarkOf clip: String) {
        if SceneAvatar.marks(clip) { onMark = (clip, moment) } else { effect(moment) }
    }

    /// The moment's effect over the screen. Returns how long he waits before he speaks.
    @discardableResult
    private func effect(_ moment: Moment, saying: String? = nil) -> TimeInterval {
        guard bigEffects else { return 0 }
        out("manager effect: \(moment.rawValue)")
        // A practice run is sped up, and so is the wait.
        return EffectOverlay.shared.show(moment, saying: saying) / speed
    }

    /// Caught: he is on his way to your window. Cleared when he gets there, and it cannot
    /// hold the count for more than a few seconds if he never does.
    private var onHisWay = false
    private var comingOver: Bool {
        onHisWay && Date().timeIntervalSince(setOff ?? .distantPast) < 6 / speed
    }

    private var sayTurn = 0
    /// The countdown has already said its whole line out loud once.
    private var counted = false

    /// `after` is how long an effect has the screen to itself before he speaks.
    /// `aloud` is what the voice says when that is not the whole line.
    /// `thenLeave`: on a call, he hangs up this long after the line has gone out; out on the
    /// desk, he springs back up into the notch this long after.
    /// `pose` is how he stands while he says it, out on the desk.
    private func say(_ line: String, buttons: [BubbleButton] = [], for seconds: TimeInterval? = nil,
                     after wait: TimeInterval = 0, aloud: String? = nil, thenLeave: TimeInterval? = nil,
                     pose: CharacterView.Pose = .scold) {
        sayTurn += 1
        let said = Held(line: line, buttons: buttons, seconds: seconds, thenLeave: thenLeave, pose: pose)
        guard wait > 0 else {
            speak(said, aloud: aloud)
            return
        }
        let mine = sayTurn
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            MainActor.assumeIsolated {
                // Something newer was said, or he was hushed, while the effect played.
                guard let self, self.sayTurn == mine else { return }
                self.speak(said, aloud: aloud)
            }
        }
    }

    /// Where his words go right now: the call, his box on the desk, the bubble, or held
    /// while he is on his way.
    private var wordsGo: Whereabouts.Words {
        whereabouts.inNotch ? (call.isOn ? .call : .bubble) : whereabouts.words
    }

    /// `staying`: the desk would not have him just now, so it goes in the bubble under the notch.
    private func speak(_ said: Held, aloud: String? = nil, staying: Bool = false) {
        lastLine = said.line
        // In his office with something to say: he comes down and says it on the desk, then
        // goes to his spot once it has been read (a line with answers waits for yours).
        if livesOnDesk, !staying, wordsGo == .bubble {
            comeDown(to: landingSpot, saying: said.line, buttons: said.buttons, walking: .walk, stand: said.pose,
                     then: { [weak self] in
                         guard said.buttons.isEmpty else { return }
                         self?.settle(after: said.thenLeave ?? said.seconds ?? 4)
                     })
            return
        }
        switch wordsGo {
        case .call:
            out("manager says: \(said.line)")
            call.say(said.line, replies: said.buttons)
            if let wait = said.thenLeave { call.hangUp(after: wait) }
        case .desk:
            out("manager says: \(said.line)")
            // Something new on the desk: an older plan to go back up is off.
            deskTurn += 1
            deskButtons = said.buttons
            DeskPetHost.shared.strike(said.pose, saying: said.line, choices: said.buttons.map(\.title))
            if let wait = said.thenLeave {
                goBackUp(after: wait)
            } else if livesOnDesk, said.buttons.isEmpty, let wait = said.seconds {
                // A passing remark: he goes back to his spot once it has been read.
                settle(after: wait)
            }
        case .bubble:
            out("manager says: \(said.line)")
            bubble.show(said.line, buttons: said.buttons, for: said.seconds)
        case .held:
            // On his way: he says it when he gets there.
            held = said
            return
        }
        voice(aloud ?? said.line)
    }

    /// What he said on his way, now that he is there.
    private func flushHeld() {
        guard let said = held else { return }
        held = nil
        speak(said)
    }

    /// Out loud, if he speaks. A practice run stays quiet: the log says what he would have said.
    private func voice(_ words: String) {
        guard speaks, AppState.shared.soundEnabled else { return }
        if practice { out("manager voice: \(words)") } else { Voice.shared.say(words) }
    }

    /// Takes his words away, said or about to be said.
    private func hush() {
        sayTurn += 1
        held = nil
        bubble.hide()
        Voice.shared.hush()
    }

    func setBigEffects(_ on: Bool) {
        bigEffects = on
        keep(on, for: Self.effectsKey)
        if !on { EffectOverlay.shared.hide() }
    }

    func setSpeaks(_ on: Bool) {
        speaks = on
        keep(on, for: Self.speaksKey)
        if !on { Voice.shared.hush() }
    }

    /// Shows one effect, from the Studio page. It is shown even with the effects switched off.
    func tryEffect(_ moment: Moment) {
        out("manager effect: \(moment.rawValue)")
        // The shut dims the screen first, as it does for real, then lands.
        guard moment == .shut, EffectBook.shared[moment].hits else {
            EffectOverlay.shared.show(moment)
            return
        }
        EffectOverlay.shared.windUp(moment, atMost: 1)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
            MainActor.assumeIsolated { _ = EffectOverlay.shared.show(moment) }
        }
    }

    private func record(_ report: Report) {
        lastReport = report
        DayLog.shared.add(report)
        card = ReportCard(DayLog.shared.today)
    }

    func forgetToday() {
        DayLog.shared.forgetToday()
        card = ReportCard(DayLog.shared.today)
        lastReport = nil
    }

    // MARK: Grey areas

    /// Puts something he cannot place to Claude. The log never says what it was, except in practice.
    private func ask(_ question: Question) async {
        out("manager: asking Claude about \(practice ? question.key : "what is in front")")
        switch await GreyAreas.judge(question) {
        case .success(let answer):
            claudeTrouble = nil
            manager.judged(question.key, onTask: answer.onTask, why: answer.why)
            out("manager: Claude says \(answer.onTask ? "on task" : "off task")")
        case .failure(let trouble):
            claudeTrouble = trouble.words
            out("manager: Claude did not answer (\(trouble.words))")
            // No point asking again and again. The next session tries afresh.
            manager.asksClaude = false
            if !saidCannotReach {
                saidCannotReach = true
                say(Lines.cannotReachClaude, for: 6)
            }
        }
    }

    func setAsksClaude(_ on: Bool) {
        asksClaude = on
        keep(on, for: Self.claudeKey)
        manager.asksClaude = on
        claudeTrouble = nil
        saidCannotReach = false
    }

    /// Take something off the always-fine list, so he may ask about it again.
    func askAgain(about entry: String) {
        alwaysFine.removeAll { $0 == entry }
        keep(alwaysFine, for: Self.fineKey)
        manager.alwaysFine = Set(alwaysFine)
    }

    // MARK: On the desk

    /// Where he walks to: the red close button of the window he is cross about, since
    /// that is what he bonks (Simon). For a tab it is still the window's button: the
    /// gesture lands on a close button and the tab is what goes. Without Accessibility,
    /// where macOS puts that button: about 20 points in and 16 down from the top left.
    /// A practice run has no window, so he goes to the middle of the screen.
    private func marchTarget(for offence: Offence) -> NSPoint {
        let screen = NSScreen.screens.first?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        guard !practice else { return NSPoint(x: screen.midX, y: screen.midY) }
        if let button = ActivityWatcher.closeButton(ofAppWith: offence.bundleID) { return button }
        guard let window = ActivityWatcher.frontWindowFrame(ofAppWith: offence.bundleID) else {
            return NSPoint(x: screen.midX, y: screen.midY)
        }
        return NSPoint(x: window.minX + 20, y: window.maxY - 16)
    }

    /// What he bonks: for a tab, the close button on the tab in front, when Accessibility
    /// is allowed and the browser has its tabs in a strip. The user (12 Dec 2026): "it's
    /// not going up to the tab with the close button and bonking the close button".
    /// `otherwise` (the window's red button) for an app, or when the tab cannot be found.
    private func bonkTarget(for offence: Offence, otherwise: NSPoint) async -> NSPoint {
        guard !practice, offence.kind == .site,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: offence.bundleID).first,
              let height = NSScreen.screens.first?.frame.height else { return otherwise }
        let pid = app.processIdentifier, safari = offence.bundleID.hasPrefix("com.apple.Safari")
        let found = await Task.detached {
            ActivityWatcher.tabCloseButton(pid: pid, closesOnTheLeft: safari, screenHeight: height)
        }.value
        return found ?? otherwise
    }

    /// Straight under the notch, as far down as he falls: where he stands for a calm visit.
    /// The cat's clip lands early, so that is a short pop; the stand-in falls to the Dock line.
    private var landingSpot: NSPoint { DeskPetHost.shared.landingSpot }

    /// He leaves the call if he is on one (it folds away first), drops out of the notch and
    /// goes to `target`, walking as `walking`, then stands as `stand` saying `line`.
    /// `landing` runs as he touches down, `then` once he is there.
    private func comeDown(to target: NSPoint, saying line: String? = nil, buttons: [BubbleButton] = [],
                          walking: CharacterView.Pose = .march, stand: CharacterView.Pose = .scold,
                          landing: (@MainActor @Sendable () -> Void)? = nil,
                          then: (@MainActor @Sendable () -> Void)? = nil) {
        guard whereabouts.goDown() else { return }
        inOffice = false
        deskTurn += 1
        onMark = nil
        let mine = deskTurn
        bubble.hide()
        if let line { held = Held(line: line, buttons: buttons, seconds: nil, thenLeave: nil, pose: stand) }
        out("manager: coming down")
        refresh()
        let drop: @MainActor @Sendable () -> Void = { [weak self] in
            guard let self else { return }
            // Something newer took over while the call folded (you went back to work).
            guard self.deskTurn == mine else {
                self.whereabouts.stayed()
                self.refresh()
                self.flushHeld()
                return
            }
            Task { await self.drop(to: target, walking: walking, stand: stand, turn: mine, landing: landing, then: then) }
        }
        if call.holdsTheIsland {
            // "Manager left the call." He hangs up a moment after his last line.
            call.hangUp(after: 0.8, then: drop)
        } else {
            drop()
        }
    }

    private func drop(to target: NSPoint, walking: CharacterView.Pose, stand: CharacterView.Pose, turn mine: Int,
                      landing: (@MainActor @Sendable () -> Void)?, then: (@MainActor @Sendable () -> Void)?) async {
        let first = held
        held = nil
        deskButtons = first?.buttons ?? []
        if let first { lastLine = first.line; out("manager says: \(first.line)"); voice(first.line) }
        let there = await DeskPetHost.shared.comeDown(
            to: target, saying: first?.line, choices: deskButtons.map(\.title), walking: walking, stand: first?.pose ?? stand,
            landed: { [weak self] in
                guard let self else { return }
                self.whereabouts.landed()
                out("manager: on the desk")
                self.refresh()
                landing?()
                // Anything said while he fell waits for him by the window.
                self.flushHeld()
            })
        if !there, whereabouts.place == .goingDown {
            // The desk would not have him (a tidy is on): he stays in the notch and says it there.
            whereabouts.stayed()
            refresh()
            if let first { speak(first, staying: true) }
            return
        }
        guard there, deskTurn == mine else { return }
        then?()
    }

    /// He springs back up into the notch, `seconds` from now (a practice run is sped up).
    /// Anything new on the desk before then calls it off.
    ///
    /// He lives on the desk, so "back up" is back to his spot there (`settle`). Only a call
    /// or going back to his office takes him up into the notch (`intoTheNotch`), and `then`
    /// runs once he is in it.
    private func goBackUp(after seconds: TimeInterval = 0, intoTheNotch: Bool = false,
                          then: (@MainActor @Sendable () -> Void)? = nil) {
        if livesOnDesk, !intoTheNotch { return settle(after: seconds) }
        guard whereabouts.out, whereabouts.place != .goingUp else { return }
        deskTurn += 1
        let mine = deskTurn
        Task { @MainActor in
            if seconds > 0 { try? await Task.sleep(for: .milliseconds(Int(seconds / speed * 1000))) }
            guard deskTurn == mine else { return }
            // Still on his way down: up he comes once he has landed.
            for _ in 0..<60 where whereabouts.place == .goingDown {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard whereabouts.goUp() else {
                flushHeld()
                return
            }
            out("manager: going back up")
            refresh()
            await DeskPetHost.shared.goUp()
            whereabouts.home()
            out("manager: back in the notch")
            if session != nil { rounds.reset(now: Date()) }
            refresh()
            flushHeld()
            then?()
        }
    }

    /// His spot by the Dock, where he lives.
    private var homeSpot: NSPoint { DeskPetHost.shared.homeSpot }

    /// He walks back to his spot on the desk and rests there, `seconds` from now. That is
    /// where he is between things: idle, having a smoke. Anything new on the desk before
    /// then calls it off.
    private func settle(after seconds: TimeInterval = 0) {
        guard whereabouts.out, whereabouts.place != .goingUp else { return }
        deskTurn += 1
        let mine = deskTurn
        Task { @MainActor in
            if seconds > 0 { try? await Task.sleep(for: .milliseconds(Int(seconds / speed * 1000))) }
            guard deskTurn == mine else { return }
            // Still on his way down: he goes once he has landed.
            for _ in 0..<60 where whereabouts.place == .goingDown {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard deskTurn == mine, whereabouts.place == .desk else { return }
            deskButtons = []
            guard await DeskPetHost.shared.goHome() else { return }
            out("manager: at his spot")
            if session != nil { rounds.reset(now: Date()) }
            sat()
        }
    }

    // MARK: The office

    /// He has sat down at his spot with nothing on. A few quiet minutes of that and he
    /// goes back to the office (`Office`).
    private func sat() {
        guard livesOnDesk else { return }
        office.sat(now: Date())
        armOffice()
        satInAScene()
    }

    private func armOffice() {
        officeTimer?.invalidate()
        officeTimer = nil
        guard let at = office.leavesAt else { return }
        let clock = Timer(fire: at, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.officeDue() }
        }
        RunLoop.main.add(clock, forMode: .common)
        officeTimer = clock
    }

    private func officeDue() {
        officeTimer = nil
        // In the run-through he stays out, where he can be filmed.
        let calm = whereabouts.place == .desk && DeskPetHost.shared.isResting && offence == nil && mood <= .watching
            && !call.isOn && !setup.isOn && !closingNow && !tidying && run == nil
        if office.due(now: Date(), calm: calm) { goToTheOffice() } else { armOffice() }
    }

    /// Nothing has happened for a minute. He says, in his box at his spot, that he is going
    /// back to the office, then walks under the notch and jumps up into it. There he stays
    /// in view, small, watching (`refresh`). No call: the first build said it on one, and
    /// the user (12 Dec 2026): "he can just say on the desktop with the speech bubble. He
    /// doesn't have to jump into the call ... That makes no sense."
    private func goToTheOffice() {
        guard livesOnDesk, whereabouts.place == .desk, DeskPetHost.shared.isResting else { return }
        out("manager: going back to the office")
        let line = Lines.backToTheOffice()
        lastLine = line
        out("manager says: \(line)")
        deskButtons = []
        DeskPetHost.shared.strike(.idle, saying: line)
        voice(line)
        // Long enough to read. Anything new on the desk before then calls it off.
        goBackUp(after: 3, intoTheNotch: true, then: { [weak self] in
            // You drifted while he was on his way up: he is on his way back down with it.
            guard let self, self.whereabouts.place == .notch, !self.call.isOn, self.offence == nil else { return }
            self.inOffice = true
            out("manager: in the office")
            self.refresh()
        })
    }

    /// The end of a session: he comes down with the report card, or says it where he is.
    private func review(_ report: Report, quit: Bool = false) {
        let line = Lines.sessionOver(report, quit: quit)
        if whereabouts.place == .notch, !call.holdsTheIsland {
            comeDown(to: landingSpot, saying: line, walking: .walk, stand: .present,
                     then: { [weak self] in
                         self?.effect(.review, onTheMarkOf: "present")
                         self?.goBackUp(after: 5)
                     })
        } else {
            // On the desk, where he lives, it stays up long enough to read.
            say(line, for: 10, after: effect(.review), thenLeave: livesOnDesk ? 5 : 4, pose: .present)
        }
    }

    // MARK: Walking the floor

    func setWalksTheFloor(_ on: Bool) {
        walksTheFloor = on
        keep(on, for: Self.floorKey)
    }

    /// A round is due: a calm session, you at the Mac, him in the notch with nothing on.
    private func maybeWalkTheFloor(seen: Seen?) {
        // Not in the middle of the run-through: a stroll would walk through a scene.
        guard walksTheFloor, session != nil, run == nil else { return }
        // Resting at his spot, or up in the notch (his office) with the desk empty.
        let upstairs = whereabouts.place == .notch && DeskPetHost.shared.state == .hidden
        let free = ((livesOnDesk && DeskPetHost.shared.isResting) || upstairs) && !call.holdsTheIsland && !closingNow
        guard rounds.due(now: Date(), calm: mood == .watching && offence == nil && free, here: (seen?.idle ?? 0) < 60) else { return }
        walkTheFloor()
    }

    /// He drops out of the notch, strolls off down to the Dock line, has a look at what you
    /// are doing and goes back up. One time in two he says something.
    func walkTheFloor() {
        if whereabouts.place == .desk { return strollAbout() }
        guard whereabouts.place == .notch, !call.holdsTheIsland else { return }
        out("manager: walking the floor")
        let screen = NSScreen.screens.first?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let start = landingSpot
        let side: CGFloat = Bool.random() ? -1 : 1
        let stop = NSPoint(x: start.x + side * min(screen.width * 0.28, 420), y: DeskPetHost.shared.floorHeight)
        let line = Bool.random() ? Lines.walkingTheFloor(task: session?.task ?? "your task") : nil
        comeDown(to: start, walking: .walk, stand: .watch, then: { [weak self] in
            guard let self else { return }
            let mine = self.deskTurn
            Task { @MainActor in
                guard await DeskPetHost.shared.move(to: stop, as: .stroll, then: .watch),
                      self.deskTurn == mine, self.mood == .watching else { return }
                if let line { self.say(line, for: 4, pose: .watch) }
                self.goBackUp(after: line == nil ? 4.5 : 6)
            }
        })
    }

    /// Walking the floor from where he lives: he strolls along the Dock line, has a look
    /// at what you are doing, and goes back to his spot. One time in two he says something.
    private func strollAbout() {
        guard DeskPetHost.shared.isResting else { return }
        out("manager: walking the floor")
        let screen = NSScreen.screens.first?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let home = homeSpot
        let stop = NSPoint(x: max(screen.minX + 120, home.x - screen.width * CGFloat.random(in: 0.2...0.45)), y: home.y)
        let line = Bool.random() ? Lines.walkingTheFloor(task: "") : nil
        deskTurn += 1
        let mine = deskTurn
        Task { @MainActor in
            guard await DeskPetHost.shared.move(to: stop, as: .stroll, then: .watch),
                  self.deskTurn == mine, self.mood <= .watching else { return }
            if let line { self.say(line, pose: .watch) }
            self.settle(after: line == nil ? 4.5 : 6)
        }
    }

    // MARK: Closing

    private func close(_ offence: Offence) async {
        closingNow = true
        onHisWay = false
        // The run-through's tab scene is over once he is back at his spot after this.
        if run?.scene == .closeATab { sceneDone = true }
        defer { closingNow = false }
        // The slam comes first, so it is seen. While his arms go up the screen round him
        // dims. The bang and the tab going land together, as his arms come down: on the
        // hit mark in the model's "close" clip, or after 0.7 s with a model that has none.
        DeskPetHost.shared.strike(.close, saying: nil)
        let lands = AvatarRegistry.shared.kind == .scene ? SceneAvatar.lands["close"] : nil
        let longest = lands.map { $0 + 0.5 } ?? 0.7
        if bigEffects { EffectOverlay.shared.windUp(.shut, atMost: longest + 0.3) }
        let began = Date()
        await slam(atMost: longest)
        out(String(format: "manager: his arms came down after %.2f s (%@)", Date().timeIntervalSince(began),
                   lands.map { String(format: "the clip marks it at %.2f s", $0) } ?? "no mark, so a fixed wait"))
        // You answered him during the slam, or ended the session: nothing is closed.
        guard manager.mood == .closing else {
            EffectOverlay.shared.hide()
            refresh()
            return
        }
        sound("shut")
        effect(.shut)

        // true: closed. false: could not. nil: you had already left, so there was nothing to close.
        let done: Bool?
        if practice {
            out("manager: would close \(offence.url ?? offence.name)")
            // As after a real close: the tab behind it is in front now.
            pretended = Seen(app: offence.app, bundleID: offence.bundleID, title: "New Tab")
            done = true
        } else if offence.kind == .app {
            done = NSRunningApplication.runningApplications(withBundleIdentifier: offence.bundleID).first?.hide() ?? false
        } else if let browser = Browser.with(bundleID: offence.bundleID), let url = offence.url {
            done = await closeTab(in: browser, at: url)
        } else {
            done = false
        }

        let task = session?.task ?? ""
        spoke = false
        switch done {
        case true?:
            manager.closed()
            closedThings.insert(ClosedThing(name: offence.name, url: offence.url, app: offence.app, bundleID: offence.bundleID, at: Date()), at: 0)
            if livesOnDesk {
                // He shuts it and that is that: no words, no "Reopen", no standing about.
                // The user (12 Dec 2026): "I don't want to reopen it. If I close, I close
                // it ... He closes, and he just chills." Back to his spot once the bang is over.
                settle(after: 0.8)
            } else {
                // Arms crossed by your window for a bit, then back upstairs.
                say(Lines.closed(offence, task: task), buttons: [BubbleButton(answer: .reopen, title: "Reopen")], for: 8,
                    thenLeave: whereabouts.out ? nil : 6, pose: .wait)
                if whereabouts.out { hangAbout(for: 7) }
            }
        case false?:
            manager.couldNotClose()
            if livesOnDesk {
                say(Lines.couldNotClose(offence), for: 4, pose: .idle)
            } else {
                say(Lines.couldNotClose(offence), buttons: answers())
            }
        case nil:
            // The next look finds you back on task and says so.
            spoke = true
        }
        refresh()
    }

    /// After a close he stays by your window with his arms crossed. If all is still well
    /// after `seconds`, he says so and goes back up.
    private func hangAbout(for seconds: TimeInterval) {
        let mine = deskTurn
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(seconds / speed * 1000)))
            guard deskTurn == mine, whereabouts.place == .desk, mood == .watching else { return }
            say(livesOnDesk ? Lines.backToMySpot() : Lines.backUpstairs(), for: 3, thenLeave: 1.6, pose: .idle)
        }
    }

    /// Closes the tab only if it is still where he judged it. If you moved to another
    /// page of the blocked site, he closes that. If you left the site, the tab is left alone.
    private func closeTab(in browser: Browser, at url: String) async -> Bool? {
        var wanted = url
        for _ in 0..<2 {
            switch await BrowserTabs.closeFrontTab(of: browser, ifAt: wanted) {
            case .closed:
                return true
            case .failed:
                return false
            case .moved(let now):
                let there = Seen(app: browser.name, bundleID: browser.bundleID, url: now)
                guard manager.blockList.offence(in: there, allowing: manager.session?.allowed ?? []) != nil else { return nil }
                wanted = now
            }
        }
        return false
    }

    /// Bring back something he closed or put away.
    func reopen(_ thing: ClosedThing) {
        closedThings.removeAll { $0.id == thing.id }
        if practice {
            out("manager: would reopen \(thing.url ?? thing.name)")
        } else if let address = thing.url, let url = URL(string: address) {
            if let browser = NSWorkspace.shared.urlForApplication(withBundleIdentifier: thing.bundleID) {
                NSWorkspace.shared.open([url], withApplicationAt: browser, configuration: NSWorkspace.OpenConfiguration())
            } else {
                NSWorkspace.shared.open(url)
            }
        } else if let app = NSRunningApplication.runningApplications(withBundleIdentifier: thing.bundleID).first {
            app.unhide()
            app.activate()
        }
        say(Lines.reopened, for: 3, thenLeave: 2, pose: .idle)
    }

    // MARK: What you tell him

    func startSession(task: String, minutes: Int) {
        let task = task.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !task.isEmpty else { return }
        keep(task, for: Self.taskKey)
        keep(minutes, for: Self.minutesKey)
        stopTidyCountdown()
        manager.asksClaude = asksClaude   // a new session tries Claude again
        saidCannotReach = false
        manager.start(task: task, minutes: minutes, now: Date())
        lastReport = nil
        spoke = false
        refresh()
        retime()
        out("manager: session started")
        sound("session")
        rounds.reset(now: Date())
        Task {
            var line = Lines.started(task: task, minutes: minutes)
            // Better said now than found out when he fails to notice anything.
            if let browser = await openBrowserHeCannotRead() { line += " " + Lines.cannotSeeTabs(in: browser.name) }
            kickOff(line)
        }
    }

    /// The start of a session: he comes down to say it in person, "I'm watching you", and
    /// goes back up to watch. If he cannot come down, he says it from the notch.
    private func kickOff(_ line: String) {
        guard whereabouts.place == .notch, !call.holdsTheIsland else {
            say(line, for: 6, after: effect(.session))
            return
        }
        comeDown(to: landingSpot, saying: line, walking: .walk, stand: .point,
                 then: { [weak self] in
                     self?.effect(.session, onTheMarkOf: "point")
                     self?.goBackUp(after: 4.5)
                 })
    }

    /// A browser that is open and whose tabs macOS does not let him read. It asks for nothing.
    private func openBrowserHeCannotRead() async -> Browser? {
        guard !practice else { return nil }
        for browser in BrowserTabs.installed() where BrowserTabs.isRunning(browser) {
            if await BrowserTabs.access(to: browser) != .allowed { return browser }
        }
        return nil
    }

    /// "I quit": today's hours end now. He stops watching and shows the day's card, and he
    /// does not ring to set the day up again until tomorrow. "Set up today again", asked
    /// of him, starts him watching again.
    private func quitTheDay() {
        out("manager: you quit for the day")
        if var plan = day {
            plan.stop(at: Date())
            day = plan
            if let saved = try? JSONEncoder().encode(plan) { keep(saved, for: Self.dayKey) }
        }
        endSession(quit: true)
    }

    func endSession(quit: Bool = false) {
        if let report = manager.end(now: Date()) {
            sound("review")
            record(report)
            review(report, quit: quit)
        } else {
            call.hangUp(after: 0)
            goBackUp()
        }
        call.stretchOver()
        rounds.stop()
        refresh()
        retime()
        checkDesktopLater()
    }

    func setOnDuty(_ on: Bool) {
        onDuty = on
        keep(on, for: Self.dutyKey)
        manager.onDuty = on
        if !manager.isWatching { _ = manager.look(now: Date(), seen: nil) }
        refresh()
        retime()
    }

    func answer(_ answer: ManagerAnswer) {
        switch answer {
        case .fiveMore:
            if manager.fiveMoreMinutes(now: Date()) {
                onHisWay = false
                say(Lines.fiveMore(left: manager.session?.snoozesLeft ?? 0), for: livesOnDesk ? 2.5 : 4, thenLeave: 2, pose: .idle)
                call.stretchOver()
            } else {
                say(Lines.noMoreMinutes, buttons: answers())
            }
        case .thisIsWork:
            if let offence = manager.thisIsWork() {
                if offence.isGuess {
                    alwaysFine = manager.alwaysFine.sorted()
                    keep(alwaysFine, for: Self.fineKey)
                }
                say(Lines.thisIsWork(offence), for: 4, thenLeave: 2, pose: .idle)
                call.stretchOver()
            }
        case .blockIt:
            if let offence = manager.blockIt() {
                blockList = manager.blockList.entries
                keep(blockList, for: Self.blockKey)
                say(Lines.blocked(offence), buttons: answers(canBlock: false), for: 5)
            }
        case .reopen:
            if let latest = closedThings.first { reopen(latest) }
        case .quit:
            quitTheDay()
        case .leaveIt:
            leaveTheMess()
        case .doItNow:
            fileThem()
        case .pick1, .pick2, .pick3, .pick4:
            if let place = answer.place { picked(place) }
        }
        refresh()
    }

    // MARK: The day

    /// The app has just opened. With today's hours already set he carries on watching. With
    /// no plan for today he rings to make one. Otherwise he is simply out on the desk.
    private func openTheDay() {
        let clock = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkTheDay() }
        }
        RunLoop.main.add(clock, forMode: .common)
        dayTimer = clock
        // A moment after launch, so the island and the desk are both up.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            MainActor.assumeIsolated { self?.firstMove() }
        }
    }

    private func firstMove() {
        let now = Date()
        if let plan = day, plan.isOn(at: now) {
            watch(until: plan.ends)
            comeDown(to: homeSpot, saying: Lines.dayResumed("until " + Hours.clock(plan.ends)), walking: .walk, stand: .point,
                     then: { [weak self] in self?.settle(after: 4) })
        } else if !practice, DayPlan.isOwed(day, now: now) {
            ringToSetUp()
        } else {
            // Today's hours are over, or this is a practice run: he is out on the desk.
            backToTheDesk()
        }
    }

    /// Once a minute: a new day has started and you are at the Mac, so he rings to set it up.
    private func checkTheDay() {
        guard livesOnDesk, !practice, session == nil, !call.isOn, !setup.isOn, !closingNow else { return }
        let now = Date()
        guard DayPlan.isOwed(day, now: now) else { return }
        // Not to an empty chair, and not again straight after you hung up on it.
        guard ActivityWatcher.idleSeconds() < 60, now.timeIntervalSince(lastRang) > 15 * 60 else { return }
        ringToSetUp()
    }

    /// The setup call: he goes up into the notch if he is out, rings, and asks how long you
    /// are working today and what to keep you off.
    func ringToSetUp() {
        guard !call.isOn, !setup.isOn, !closingNow else { return }
        lastRang = Date()
        upForACall { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                let blind = await self.needsAccess()
                guard !self.call.isOn, !self.setup.isOn, self.whereabouts.ring() else { return }
                self.bubble.hide()
                let firstTime = !self.practice && !UserDefaults.standard.bool(forKey: Self.setUpKey)
                self.setup.begin(sites: self.blockList, firstTime: firstTime, needsAccess: blind) { self.setUp($0) }
            }
        }
    }

    /// What the setup call set, once you answered its last question: the banned sites are
    /// saved, today's hours are saved, and he starts watching. A practice run saves nothing.
    private func setUp(_ outcome: DaySetup.Outcome) {
        blockList = outcome.sites
        saveBlockList()
        keep(true, for: Self.setUpKey)
        let plan = DayPlan(starts: Date(), ends: outcome.ends)
        day = plan
        if let saved = try? JSONEncoder().encode(plan) { keep(saved, for: Self.dayKey) }
        if outcome.askMacOS { askMacOS() }
        watch(until: plan.ends)
        // He hangs up a moment after his last line, and comes down to say the day has started.
        let line = Lines.dayStarted(outcome.until)
        call.hangUp(after: 2.5, then: { [weak self] in
            guard let self else { return }
            self.comeDown(to: self.homeSpot, saying: line, walking: .walk, stand: .point,
                          then: { [weak self] in
                              self?.effect(.session, onTheMarkOf: "point")
                              self?.settle(after: 4.5)
                          })
        })
    }

    /// He watches from now until the day's hours end.
    private func watch(until ends: Date) {
        stopTidyCountdown()
        manager.asksClaude = asksClaude
        saidCannotReach = false
        // Hours set again in the middle of a day: what he had counted so far goes in the log.
        if let report = manager.end(now: Date()) { record(report) }
        manager.start(until: ends, now: Date())
        lastReport = nil
        spoke = false
        refresh()
        retime()
        out("manager: watching until the day's hours end")
        sound("session")
        rounds.reset(now: Date())
    }

    /// A call ended, however it ended. Nothing of an unfinished setup is saved. Once the
    /// island has folded he goes back to where he was: down to the desk, or, if he was in
    /// his office (or has just said he is going there), nowhere. Then the notch is bare.
    private func callOver() {
        setup.stop()
        menu = []
        callLook = nil
        guard livesOnDesk else { return }
        call.hangUp(after: 0, then: { [weak self] in
            guard let self else { return }
            // A scene of the run-through goes on from here.
            if let next = self.afterTheCall {
                self.afterTheCall = nil
                return next()
            }
            guard self.inOffice else { return self.backToTheDesk() }
            guard self.whereabouts.place == .notch, !self.call.isOn else { return }
            out("manager: in the office")
            // He is in view there, watching: the small island, kept open.
            self.refresh()
            NotificationCenter.default.post(name: .managerReveal, object: nil)
        })
    }

    /// From the notch down to his spot on the desk, with nothing to say.
    private func backToTheDesk() {
        guard livesOnDesk, whereabouts.place == .notch, !call.isOn else { return }
        comeDown(to: homeSpot, walking: .walk, stand: .idle, then: { [weak self] in self?.settle() })
    }

    /// Runs `begin` once he is in the notch: at once if he is there, or after he has sprung
    /// up from the desk. Not while he is on his way somewhere or in the middle of a tidy.
    private func upForACall(then begin: @escaping @MainActor @Sendable () -> Void) {
        switch whereabouts.place {
        case .notch:
            begin()
        case .desk:
            guard DeskPetHost.shared.state == .visiting else { return }
            goBackUp(intoTheNotch: true, then: begin)
        case .call, .goingDown, .goingUp:
            break
        }
    }

    /// You clicked him out on the desk. He asks what you need right there, in his box, with
    /// the picks under his words: no call, and no trip up to the notch. The user (12 Dec
    /// 2026): "If I click on it to talk, if it's on the bottom of the page, then it should
    /// just talk on the screen. It shouldn't jump into the corner to talk". Setting the day
    /// up is still a call, so that pick takes him up to ring.
    func askOnTheDesk() {
        guard livesOnDesk, !call.isOn, !setup.isOn, !closingNow, !tidying else { return }
        stopTheRun()
        // A second click puts the list away.
        if !menu.isEmpty, whereabouts.place == .desk {
            menu = []
            return settle()
        }
        // Cross, he is busy with you already. On his way somewhere, he is busy too.
        guard mood < .suspicious, whereabouts.place == .desk, DeskPetHost.shared.isStanding else { return }
        if !practice, DayPlan.isOwed(day, now: Date()) { return ringToSetUp() }
        Task { @MainActor in
            let blind = await needsAccess()
            guard !call.isOn, !setup.isOn, !closingNow, !tidying, mood < .suspicious,
                  whereabouts.place == .desk, DeskPetHost.shared.isStanding else { return }
            let asked = whatYouCanAsk(blind: blind)
            menu = asked.map(\.0)
            say(Lines.youClicked(), buttons: BubbleButton.picks(asked.map(\.1)), pose: .idle)
            // Left unanswered, he lets it go and goes back to his spot.
            let mine = deskTurn
            try? await Task.sleep(for: .milliseconds(Int(12 / speed * 1000)))
            guard deskTurn == mine, !menu.isEmpty, whereabouts.place == .desk else { return }
            menu = []
            settle()
        }
    }

    /// You called him: a click on the notch, or "Call him" in the menu bar. He goes up
    /// into the notch if he is out and asks what you need. With no plan for today, it is
    /// the setup call. (A click on him out on the desk is `askOnTheDesk`.)
    func callMe() {
        guard livesOnDesk, !call.isOn, !setup.isOn, !closingNow else { return }
        // Cross, he is busy with you already.
        guard mood < .suspicious else { return }
        stopTheRun()
        if !practice, DayPlan.isOwed(day, now: Date()) { return ringToSetUp() }
        upForACall { [weak self] in
            guard let self, !self.call.isOn, self.whereabouts.ring() else { return }
            self.bubble.hide()
            self.call.ring(about: Lines.askedTopic) { [weak self] in self?.askWhat() }
            // You rang him, so there is nothing to pick up.
            self.call.pickUp(.you)
        }
    }

    /// The list you get when you click him or call him. Four at the most. A skip and "I
    /// quit" live here and only here: they are things you ask him for, not answers he
    /// offers when he catches you.
    private func whatYouCanAsk(blind: Bool) -> [(Asked, String)] {
        var asked: [(Asked, String)] = []
        if let session, session.snoozesLeft > 0 {
            asked.append((.skip, "Skip 5 minutes (\(session.snoozesLeft) left)"))
        }
        asked.append((.tidy, "Tidy my Desktop"))
        asked.append(blind ? (.access, "Let you see my tabs") : (.setUp, "Set up today again"))
        if session != nil { asked.append((.quit, "I quit")) }
        if asked.count < 4 { asked.append((.nothing, "Never mind")) }
        return asked
    }

    private func askWhat() {
        call.asking = true
        Task { @MainActor in
            let blind = await needsAccess()
            guard call.isOn, !setup.isOn else { return }
            let asked = whatYouCanAsk(blind: blind)
            menu = asked.map(\.0)
            say(Lines.youCalled(), buttons: BubbleButton.picks(asked.map(\.1)))
        }
    }

    /// You picked from a list he gave: the setup call's answers, or what you called him for.
    private func picked(_ place: Int) {
        if setup.picked(place) { return }
        guard menu.indices.contains(place) else { return }
        let asked = menu[place]
        menu = []
        // Asked of him on the desk (a click on him), not on a call.
        let onDesk = !call.isOn && whereabouts.place == .desk
        switch asked {
        case .skip:
            answer(.fiveMore)
        case .quit:
            quitTheDay()
        case .tidy:
            if onDesk {
                say(Lines.tidyOnItHere, pose: .idle)
                then(1.2) { $0.tidyOnTheDesk() }
            } else {
                say(Lines.tidyOnIt)
                call.hangUp(after: 1.2, then: { [weak self] in self?.tidyTheDesktop() })
            }
        case .setUp:
            if onDesk {
                // Setting the day up is a call: he says so, goes up and rings.
                say(Lines.callingYou, pose: .idle)
                then(1.6) { $0.ringToSetUp() }
            } else {
                Task { @MainActor in
                    let blind = await needsAccess()
                    guard call.isOn else { return }
                    setup.begin(sites: blockList, firstTime: false, needsAccess: blind) { self.setUp($0) }
                }
            }
        case .access:
            say(Lines.accessOnIt, thenLeave: 2.5, pose: .idle)
            askMacOS()
        case .nothing:
            // On the desk he says nothing and goes back to his spot.
            if onDesk { settle() } else { say(Lines.neverMind, thenLeave: 1.5, pose: .idle) }
        }
    }

    /// Runs `next` a moment after something he said on the desk, unless anything newer
    /// has happened there since.
    private func then(_ seconds: TimeInterval, _ next: @escaping @MainActor (ManagerHost) -> Void) {
        let mine = deskTurn
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(seconds / speed * 1000)))
            guard deskTurn == mine else { return }
            next(self)
        }
    }

    /// Asked for on the desk: he walks to his spot and files the Desktop, then rests there.
    private func tidyOnTheDesk() {
        guard whereabouts.place == .desk, !call.isOn else { return }
        Task { @MainActor in
            out("manager: tidying the Desktop, as asked")
            _ = await DeskPetHost.shared.tidyFromDesk(Self.tidyInstruction)
            self.settle()
        }
    }

    /// Asked for on a call: he comes down and files the Desktop, then rests at his spot.
    private func tidyTheDesktop() {
        guard whereabouts.place == .notch else { return }
        comeDown(to: homeSpot, walking: .walk, stand: .idle, then: {
            Task { @MainActor in
                out("manager: tidying the Desktop, as asked")
                _ = await DeskPetHost.shared.tidyFromDesk(Self.tidyInstruction)
                // Done, and back at his spot: the wait for the office starts.
                self.settle()
            }
        })
    }

    /// macOS has not let him see windows, or has not been asked about a browser that is
    /// open. It asks for nothing.
    private func needsAccess() async -> Bool {
        guard !practice else { return false }
        if !AXIsProcessTrusted(), !UserDefaults.standard.bool(forKey: Self.askedWindowsKey) { return true }
        for browser in BrowserTabs.installed() where BrowserTabs.isRunning(browser) {
            if await BrowserTabs.access(to: browser) == .notAsked { return true }
        }
        return false
    }

    /// Shows the macOS prompts: one for each browser that is open, and Accessibility. Only
    /// ever after you said so on a call ("Allow it"). Each waits for your click.
    private func askMacOS() {
        guard !practice else { return out("manager: would ask macOS to let him see") }
        Task { @MainActor in
            for browser in BrowserTabs.installed() where BrowserTabs.isRunning(browser) {
                let id = browser.bundleID
                _ = await Task.detached { PermissionCheck.automation(of: id, ask: true) }.value
            }
            if !AXIsProcessTrusted() {
                _ = await PermissionCheck.ask(.accessibility)
                keep(true, for: Self.askedWindowsKey)
            }
            saidBlind = []
            out("manager: \(await whatHeCanSee())")
        }
    }

    /// A browser is in front that macOS has not been asked about, so he cannot tell what
    /// you are on in it. He says so once, and how to fix it.
    private func hintIfBlind(_ seen: Seen) {
        guard livesOnDesk, !practice, mood == .watching, seen.url == nil, !saidBlind.contains(seen.bundleID),
              let browser = Browser.with(bundleID: seen.bundleID), browser.family != .unreadable else { return }
        saidBlind.insert(seen.bundleID)
        Task { @MainActor in
            guard await BrowserTabs.access(to: browser) == .notAsked else { return }
            say(Lines.cannotSeeTabs(in: browser.name), for: 8, pose: .watch)
        }
    }

    // MARK: The run-through

    /// A scene of the run-through, started from the settings page: that one scene, or
    /// with `all` every scene from it on. The user (12 Dec 2026): "I need to almost have
    /// a concept run, a content run-through that I can run through ... Can record it
    /// happening without having to fake it". So every scene is the real thing, started by
    /// his click here and by nothing else: the setup call saves what he answers, a real
    /// tab is shut, real files on the Desktop are filed. (A practice run still closes
    /// and saves nothing, as always.) A click on him or on the notch stops the run.
    func play(_ scene: RunThrough.Scene, all: Bool = false) {
        guard livesOnDesk, !closingNow, !tidying else { return }
        run = RunThrough(from: scene, all: all)
        out("manager run-through: \(all ? "every scene from" : "one scene,") \(scene.title)")
        begin(scene)
    }

    /// The run is called off. What he is in the middle of carries on as it would anyway.
    private func stopTheRun() {
        guard run != nil else { return }
        run = nil
        runTurn += 1
        sceneDone = false
        afterTheCall = nil
        out("manager run-through: stopped")
    }

    /// Gets ready for `scene`: the call that is on (the settings page is on one) folds
    /// away first, then a short pause, then it starts.
    private func begin(_ scene: RunThrough.Scene) {
        runTurn += 1
        let mine = runTurn
        sceneDone = false
        smoking = false
        afterTheCall = nil
        // The run-through has him out on the desk between scenes, not in his office.
        inOffice = false
        menu = []
        let start: @MainActor @Sendable () -> Void = { [weak self] in
            self?.afterABeat(RunThrough.pause, mine) { $0.start(scene) }
        }
        if call.holdsTheIsland {
            afterTheCall = start
            call.hangUp(after: 0)
        } else {
            start()
        }
        // A scene that never ends by itself is given up on, so a whole run cannot hang.
        afterABeat(scene.longest, mine) { host in
            out("manager run-through: gave up on \(scene.title)")
            host.sceneOver()
        }
    }

    private func start(_ scene: RunThrough.Scene) {
        out("manager run-through: \(scene.title)")
        let mine = runTurn
        switch scene {
        case .morningRing:
            // The setup call, as at the start of a day. Answered or hung up on, the scene
            // is over when he is next sat at his spot.
            sceneDone = true
            ringToSetUp()
        case .closeATab:
            // He has to be on duty to catch anything. With no hours on, he is given one.
            if session == nil { work(until: Date().addingTimeInterval(3600)) }
            // He waits at his spot. Open a banned site and the rest is his: the look, the
            // run over, 3, 2, 1, shut. `close` marks the scene done.
            if whereabouts.place == .notch { backToTheDesk() }
        case .theCall:
            sceneDone = true
            upForACall { [weak self] in self?.ringToTellYouOff(mine) }
        case .ignored:
            ignored = RunThrough.Ignored()
            sceneDone = true
            upForACall { [weak self] in self?.ringToBeHungUpOn(mine) }
        case .tidy:
            if whereabouts.place == .notch { tidyTheDesktop() } else { tidyOnTheDesk() }
            // The scene is over when the tidy is: every file carried, and what he did said.
            Task { @MainActor in
                var began = false
                while runTurn == mine {
                    try? await Task.sleep(for: .milliseconds(500))
                    if tidying { began = true } else if began { break }
                }
                guard runTurn == mine else { return }
                sceneDone = true
                settle()
            }
        case .smoke:
            // Down to his spot, where standing idle is having a smoke. `satInAScene` has
            // him speak after a while.
            if whereabouts.place == .notch { backToTheDesk() } else { settle() }
        }
    }

    /// The scene on now is over: the next one of a whole run starts, or the run is done.
    private func sceneOver() {
        guard var going = run else { return }
        runTurn += 1
        sceneDone = false
        afterTheCall = nil
        guard let next = going.over() else {
            run = nil
            out("manager run-through: over")
            return
        }
        run = going
        begin(next)
    }

    /// He has sat down at his spot while a scene is on.
    private func satInAScene() {
        guard let scene = run?.scene else { return }
        if sceneDone { return sceneOver() }
        guard scene == .smoke, !smoking else { return }
        smoking = true
        // "Smoking on the corner and then telling me to get back to work."
        afterABeat(RunThrough.smokesFor, runTurn) { host in
            guard host.whereabouts.place == .desk, DeskPetHost.shared.isResting else { return host.sceneOver() }
            host.sceneDone = true
            host.say(Lines.backToWork(), for: 4, pose: .point)
            host.effect(.session, onTheMarkOf: "point")
        }
    }

    /// "They'll call me, and then it'll [berate] me for taking too long." He rings, and
    /// once it is picked up (it picks itself up, as his calls do) he says his few lines,
    /// cross, one after another, and hangs up.
    private func ringToTellYouOff(_ mine: Int) {
        guard runTurn == mine, !call.isOn, whereabouts.ring() else { return }
        bubble.hide()
        call.ring(about: Lines.lateTopic) { [weak self] in
            guard let self, self.runTurn == mine else { return }
            self.callLook = .scolding
            self.refresh()
            self.sound("scold")
            // The effect has the screen for a moment, then he speaks. (`effect` gives its
            // wait already sped up for a practice run, and `afterABeat` speeds it up again.)
            let wait = self.effect(.scold) * self.speed
            for (place, line) in Lines.late.enumerated() {
                self.afterABeat(wait + Double(place) * RunThrough.betweenLines, mine) { host in
                    guard host.call.isOn else { return }
                    host.say(line, thenLeave: place == Lines.late.count - 1 ? 2 : nil)
                }
            }
        }
    }

    /// "He keeps calling, we keep hanging up, and eventually he jumps out and he starts
    /// stamping his feet." A ring that can be hung up on (`ManagerCall.canRefuse`).
    private func ringToBeHungUpOn(_ mine: Int) {
        guard runTurn == mine, !call.isOn, whereabouts.ring() else { return }
        bubble.hide()
        // Hung up on, or left to ring out: `callOver` comes here once the island has folded.
        afterTheCall = { [weak self] in
            guard let self, self.runTurn == mine else { return }
            self.hungUpOn(mine)
        }
        call.ring(about: Lines.ignoredTopic(ignored.ring), canRefuse: true) { [weak self] in
            // You picked up after all. One word, and he hangs up.
            guard let self, self.runTurn == mine else { return }
            self.afterTheCall = nil
            self.say(Lines.pickedUp(), thenLeave: 1.6)
        }
    }

    private func hungUpOn(_ mine: Int) {
        switch ignored.hungUpOn() {
        case .ringsAgain:
            afterABeat(RunThrough.Ignored.beat, mine) { $0.ringToBeHungUpOn(mine) }
        case .comesOut:
            // He has had enough. A rumble from the notch, then out he drops, stamping.
            sound("march")
            afterABeat(effect(.march) * speed, mine) { host in
                host.sound("scold")
                host.comeDown(to: host.landingSpot, saying: Lines.hungUpOnMe(), walking: .march, stand: .scold,
                              landing: { [weak host] in host?.effect(.scold) },
                              then: { [weak host] in host?.settle(after: 5) })
            }
        }
    }

    /// Runs `next` in `seconds` (a practice run is sped up), unless the scene has moved on.
    private func afterABeat(_ seconds: TimeInterval, _ mine: Int, _ next: @escaping @MainActor (ManagerHost) -> Void) {
        Task { @MainActor in
            if seconds > 0 { try? await Task.sleep(for: .milliseconds(Int(seconds / speed * 1000))) }
            guard runTurn == mine, run != nil else { return }
            next(self)
        }
    }

    // MARK: The settings page

    /// One thing macOS lets him see or not, as the settings page shows it.
    struct Sight: Identifiable, Equatable {
        let name: String
        let state: String
        /// Asking macOS could change it.
        let canAsk: Bool
        var id: String { name }
    }

    /// What macOS lets him see: window names (Accessibility), and the tabs of each browser
    /// on this Mac. It asks nothing: it only reads what has been allowed.
    func sights() async -> [Sight] {
        var all = [Sight(name: "Window names", state: AXIsProcessTrusted() ? "Allowed" : "Not allowed",
                         canAsk: !AXIsProcessTrusted())]
        for browser in BrowserTabs.installed() {
            guard BrowserTabs.isRunning(browser) else {
                all.append(Sight(name: "Tabs in \(browser.name)", state: "Not open", canAsk: false))
                continue
            }
            let access = await BrowserTabs.access(to: browser)
            let word = access.word
            all.append(Sight(name: "Tabs in \(browser.name)", state: word.prefix(1).uppercased() + word.dropFirst(),
                             canAsk: access != .allowed))
        }
        return all
    }

    /// "Ask macOS" on the settings page: the same prompts as "Let you see my tabs" on a
    /// call, and for the same reason allowed, since you pressed it.
    func letHimSee() {
        askMacOS()
    }

    /// Today's hours, changed on the settings page: he watches until then, from now.
    func work(until ends: Date) {
        let now = Date()
        guard ends > now else { return }
        let plan = DayPlan(starts: day.flatMap { $0.isToday(now) ? $0.starts : nil } ?? now, ends: ends)
        keep(true, for: Self.setUpKey)
        day = plan
        if let saved = try? JSONEncoder().encode(plan) { keep(saved, for: Self.dayKey) }
        out("manager: today's hours changed on the settings page")
        watch(until: plan.ends)
    }

    // MARK: The block list

    /// Adds a line. False if it is empty or already there.
    @discardableResult
    func block(_ raw: String) -> Bool {
        guard let entry = BlockList.tidy(raw), !blockList.contains(where: { $0.lowercased() == entry.lowercased() }) else { return false }
        blockList.append(entry)
        saveBlockList()
        return true
    }

    func unblock(_ entry: String) {
        blockList.removeAll { $0 == entry }
        saveBlockList()
    }

    func resetBlockList() {
        blockList = BlockList.starter
        saveBlockList()
    }

    private func saveBlockList() {
        keep(blockList, for: Self.blockKey)
        manager.blockList = BlockList(blockList)
    }

    /// Saves a setting. A practice run never changes your real settings.
    private func keep(_ value: Any, for key: String) {
        guard !practice else { return }
        UserDefaults.standard.set(value, forKey: key)
    }

    // MARK: Tidying the Desktop unasked

    /// What he tells the planner when he files the Desktop by himself.
    static let tidyInstruction = "Sort the loose files into folders by what kind of thing they are. Leave the folders that are already there where they are."
    /// He does not bring it up again for this long, whether he filed or was told to leave it.
    static let tidyRest: TimeInterval = 6 * 3600

    private var tidyTimer: Timer?
    private var tidyTurn = 0
    private var counting = false
    private var lastUnasked: Date?

    func setTidiesUnasked(_ on: Bool) {
        tidiesUnasked = on
        keep(on, for: Self.tidyKey)
        retimeTidy()
        // Switching it on is asking for it: look now. This is when macOS asks about the Desktop, if it has to.
        if on { checkDesktop() } else { stopTidyCountdown() }
    }

    func setTidyOver(_ count: Int) {
        tidyOver = count
        keep(count, for: Self.tidyOverKey)
    }

    /// Looks every quarter of an hour while the switch is on. Never right at launch.
    private func retimeTidy() {
        tidyTimer?.invalidate()
        tidyTimer = nil
        guard tidiesUnasked, !practice else { return }
        let clock = Timer(timeInterval: 15 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkDesktop() }
        }
        RunLoop.main.add(clock, forMode: .common)
        tidyTimer = clock
    }

    /// A session just ended: a good moment to bring up the Desktop.
    private func checkDesktopLater() {
        guard tidiesUnasked else { return }
        Task {
            try? await Task.sleep(for: .seconds(12 / speed))
            checkDesktop()
        }
    }

    /// If the Desktop is too full he says so and starts counting down.
    /// `force` is for practice: it skips the switch and the six hours.
    func checkDesktop(force: Bool = false) {
        guard tidiesUnasked || force, !counting else { return }
        // Never in the middle of your work, never while he is busy on the desk, never to an empty chair.
        guard manager.session == nil, DeskPetHost.shared.state == .hidden else { return }
        guard practice || ActivityWatcher.idleSeconds() < 120 else { return }
        if !force, let last = lastUnasked, Date().timeIntervalSince(last) < Self.tidyRest { return }
        guard let count = DeskPetHost.shared.looseFileCount(), count >= tidyOver else { return }

        counting = true
        tidyTurn += 1
        let mine = tidyTurn
        out("manager: \(count) loose files on the Desktop")
        Task {
            for left in stride(from: 10, to: 0, by: -1) {
                guard tidyTurn == mine else { return }
                say(Lines.tidyWarning(count: count, seconds: left), buttons: [
                    BubbleButton(answer: .leaveIt, title: "Leave it"),
                    BubbleButton(answer: .doItNow, title: "Do it now"),
                ])
                try? await Task.sleep(for: .milliseconds(Int(1000 / speed)))
            }
            guard tidyTurn == mine else { return }
            fileThem()
        }
    }

    private func stopTidyCountdown() {
        guard counting else { return }
        tidyTurn += 1
        counting = false
        hush()
    }

    private func rested() {
        tidyTurn += 1
        counting = false
        lastUnasked = Date()
        keep(Date(), for: Self.lastTidyKey)
    }

    private func leaveTheMess() {
        guard counting else { return }
        rested()
        say(Lines.tidyLeft, for: 4)
    }

    private func fileThem() {
        guard counting else { return }
        rested()
        if DeskPetHost.shared.tidyUnasked(Self.tidyInstruction) {
            say(Lines.tidyStarted, for: 6)
        } else {
            hush()
        }
    }

    // MARK: Practice

    /// Practice only: decide what is "in front". nil is nothing at all.
    func pretend(seen: Seen?) {
        guard practice else { return }
        pretended = seen
    }

    /// Practice only: a made-up call on screen for a few seconds, to see how it looks.
    private func stageCall(phase: String) {
        let reddit = Offence(entry: "reddit.com", name: "reddit.com", kind: .site, app: "Safari", bundleID: "com.apple.Safari")
        let lines: [(Call.Who, String)] = [
            (.him, Lines.scold(reddit, task: session?.task ?? "Practice", pick: 2)),
            (.you, ManagerAnswer.fiveMore.yourWords),
            (.him, Lines.noMoreMinutes),
        ]
        let which: Call.Phase = phase == "ringing" ? .ringing : phase == "over" ? .over : .live
        call.pretend(which, topic: Lines.callTopic(reddit, pick: 0), lines: which == .ringing ? [] : lines,
                     replies: which == .live ? [BubbleButton(answer: .fiveMore, title: "5 more minutes (1 left)"),
                                                BubbleButton(answer: .thisIsWork, title: "This is work")] : [])
        NotificationCenter.default.post(name: .hookExpand, object: which == .ringing ? IslandView.incoming : .call)
        out("manager call: staged \(phase)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            MainActor.assumeIsolated {
                self?.call.forget()
                NotificationCenter.default.post(name: .islandCollapse, object: nil)
            }
        }
    }

    /// micromanager://manager/… (the list is in the README). Practice only: a link can
    /// never start him watching you, and never closes or moves anything real.
    func handle(link url: URL) {
        guard practice else {
            out("manager: links only work in practice (-managerPractice YES)")
            return
        }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        switch url.path {
        case "/start":
            startSession(task: value("task") ?? "Practice", minutes: Int(value("minutes") ?? "") ?? 25)
        case "/end":
            endSession()
        case "/see":
            if let app = value("app") {
                pretend(seen: Seen(app: app, bundleID: value("bundle") ?? "", title: value("title"), url: value("url"),
                                   scrolling: value("scrolling") == "yes"))
            } else {
                pretend(seen: nil)
            }
        case "/answer":
            // On a call an answer goes in through the call, as a click on its chip would.
            func reply(_ said: ManagerAnswer) {
                // A pick is pressed as the answer he offered, so your side of the chat says its words.
                let offered = call.replies.first { $0.answer == said } ?? BubbleButton(answer: said, title: said.yourWords)
                if call.isOn { call.choose(offered) } else { answer(said) }
            }
            switch value("say") {
            case "five":   reply(.fiveMore)
            case "work":   reply(.thisIsWork)
            case "block":  reply(.blockIt)
            case "reopen": reply(.reopen)
            case "leave":  answer(.leaveIt)
            case "now":    answer(.doItNow)
            // A pick from a list he gave: the setup call's answers, the call you asked for.
            case "pick1":  reply(.pick1)
            case "pick2":  reply(.pick2)
            case "pick3":  reply(.pick3)
            case "pick4":  reply(.pick4)
            // His call's own buttons.
            case "pickup":  call.pickUp()
            case "decline": call.decline()
            case "hangup":  call.leave()
            case "mic":     call.pressMic()
            default:       break
            }
        case "/call":
            // /call alone rings as "Try it" on the Manager page does. /call?phase=ringing|live|over
            // puts a made-up call in the island for 8 seconds, to look at. Neither changes anything else.
            if let phase = value("phase") {
                stageCall(phase: phase)
            } else {
                tryCall()
            }
        case "/setup":
            // /setup rings the setup call, as the app does when it is first opened and at the
            // start of each day. A practice run saves nothing.
            ringToSetUp()
        case "/callme":
            // /callme calls him, as a click on the notch does.
            callMe()
        case "/scene":
            // /scene?name=smoke plays one scene of the run-through, as its chip on the
            // settings page does (morning, tab, call, hangup, tidy, smoke). &all=1 goes on
            // through the scenes after it.
            let scenes: [String: RunThrough.Scene] = ["morning": .morningRing, "tab": .closeATab, "call": .theCall,
                                                      "hangup": .ignored, "tidy": .tidy, "smoke": .smoke]
            if let scene = scenes[value("name") ?? ""] { play(scene, all: value("all") == "1") }
        case "/click":
            // /click: a click on him out on the desk. He asks what you need right there.
            askOnTheDesk()
        case "/floor":
            // /floor: he walks the floor now, as he does now and then in a calm session.
            walkTheFloor()
        case "/office":
            // /office: he goes back to the office now, as he does after a quiet minute at his spot.
            goToTheOffice()
        case "/duty":
            setOnDuty(value("on") == "yes")
        case "/claude":
            setAsksClaude(value("on") == "yes")
        case "/block":
            if let entry = value("entry") { out("manager: block \(entry): \(block(entry))") }
        case "/unblock":
            if let entry = value("entry") { unblock(entry) }
        case "/report":
            out("manager: report card \(card.grade), \(card.sessions) sessions, \(card.minutes) minutes, \(card.offTaskMinutes) off task. \(card.review)")
            out("manager: block list \(blockList.joined(separator: " ")); always fine \(alwaysFine.joined(separator: " "))")
        case "/effect":
            // /effect?name=scold shows it, for real. With &at=0.4 that moment of it is drawn into
            // a picture and nothing shows: &where=desk draws it as if he were out on the desk.
            // &say=3 puts in the countdown's number. &try=puff:0.1,colour:FF00AA draws the
            // picture with those values put in, by the names the file has, and saves nothing.
            guard let moment = Moment(rawValue: value("name") ?? "") else {
                out("manager: effects are \(Moment.allCases.map(\.rawValue).joined(separator: " "))")
                break
            }
            if let at = Double(value("at") ?? "") {
                let file = EffectOverlay.shared.picture(moment, at: at, saying: value("say"), onDesk: value("where") == "desk",
                                                        trying: value("try"), scale: Double(value("scale") ?? ""))
                out("picture: \(file?.path ?? "could not be drawn")")
            } else {
                effect(moment, saying: value("say"))
            }
        case "/marks":
            // /marks?at=0.5 draws the anger marks into a picture, this long after he got
            // cross. &try=size:0.6,colour:AA3344 draws it with those values, and saves nothing.
            let file = EffectOverlay.shared.marksPicture(at: Double(value("at") ?? "") ?? 0.5, trying: value("try"))
            out("picture: \(file?.path ?? "could not be drawn")")
        case "/effects":
            setBigEffects(value("on") == "yes")
        case "/voice":
            setSpeaks(value("on") == "yes")
        case "/tidy":
            if let over = Int(value("over") ?? "") { tidyOver = over }
            checkDesktop(force: true)
        default:
            break
        }
    }
}
