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
/// his mood in the notch, his words in the bubble, the walk onto your window, the tab closing.
///
/// He only watches during a focus session you started, or when you put him on duty.
/// He only closes anything during a focus session, and only what is on your block list.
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
    /// He has said something about this stretch off task, so "Good." makes sense after it.
    private var spoke = false
    /// He is out on the desk.
    private var visiting = false
    private var saidCannotReach = false
    private let bubble = ManagerBubble()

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
        }

        manager = Manager(blockList: BlockList(blockList), ladder: Ladder().faster(by: speed))
        manager.onDuty = onDuty
        manager.asksClaude = asksClaude
        manager.alwaysFine = Set(alwaysFine)
        DayLog.shared.load(saving: !practice)
        card = ReportCard(DayLog.shared.today)
        bubble.onAnswer = { [weak self] in self?.answer($0) }
        refresh()
        retime()
        retimeTidy()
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

    private func tick() {
        guard manager.isWatching, !looking, !closingNow else { return }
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
            let verdict = manager.look(now: Date(), seen: seen)
            apply(verdict, seen: seen)
        }
    }

    // MARK: What the rules decided

    private func apply(_ verdict: Verdict, seen: Seen?) {
        let was = mood
        self.seen = seen
        closesIn = verdict.closesIn
        refresh()
        if mood != was { out("manager: \(mood)") }

        for event in verdict.events { handle(event) }

        if verdict.mood == .countdown, let offence = verdict.offence, let left = verdict.closesIn, left != lastCount {
            lastCount = left
            let line = Lines.countdown(offence, seconds: left)
            say(line, buttons: answers())
            DeskPetHost.shared.strike(.scold, saying: line)
        }
        if verdict.mood != .countdown { lastCount = nil }
    }

    private func handle(_ event: Event) {
        switch event {
        case .doubt:
            break   // the side-eye in the notch says it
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
            say(line, buttons: answers(for: offence))
        case .march(let offence):
            say(Lines.marching(offence), buttons: answers())
            visiting = true
            let target = marchTarget(for: offence)
            Task { _ = await DeskPetHost.shared.visit(at: target, saying: nil) }
        case .close(let offence):
            Task { await close(offence) }
        case .backOnTask:
            // After only a side-eye there is nothing to say.
            if spoke { say(Lines.backOnTask(), for: 2.5) }
            spoke = false
            sendHome()
        case .nag(let offence, let minutes):
            say(Lines.nag(offence, minutes: minutes), for: 8)
        case .scrolling(let offence, let minutes):
            say(Lines.scrollingNag(offence, minutes: minutes), for: 8)
        case .wonder(let question):
            Task { await ask(question) }
        case .sessionOver(let report):
            record(report)
            say(Lines.sessionOver(report), for: 10)
            sendHome()
            retime()
            checkDesktopLater()
        }
    }

    /// Copy the rules' state out for the views, and show his mood in the notch.
    private func refresh() {
        mood = manager.mood
        offence = manager.offence
        session = manager.session
        if mood != .countdown { closesIn = nil }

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
        if AppState.shared.managerState != look { AppState.shared.managerState = look }
    }

    /// What you can say back. One of his own guesses can also be blocked for good.
    private func answers(for offence: Offence? = nil, canBlock: Bool = true) -> [BubbleButton] {
        guard let session else { return [] }
        var buttons: [BubbleButton] = []
        if session.snoozesLeft > 0 {
            buttons.append(BubbleButton(answer: .fiveMore, title: "5 more minutes (\(session.snoozesLeft) left)"))
        }
        buttons.append(BubbleButton(answer: .thisIsWork, title: "This is work"))
        if canBlock, (offence ?? self.offence)?.isGuess == true {
            buttons.append(BubbleButton(answer: .blockIt, title: "Block it"))
        }
        return buttons
    }

    private func say(_ line: String, buttons: [BubbleButton] = [], for seconds: TimeInterval? = nil) {
        lastLine = line
        out("manager says: \(line)")
        bubble.show(line, buttons: buttons, for: seconds)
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

    /// Where he walks to: the middle of the window he is cross about.
    private func marchTarget(for offence: Offence) -> NSPoint {
        let screen = NSScreen.screens.first?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let window = practice ? nil : ActivityWatcher.frontWindowFrame(ofAppWith: offence.bundleID)
        let frame = window ?? screen.insetBy(dx: screen.width * 0.2, dy: screen.height * 0.2)
        return NSPoint(x: frame.midX, y: frame.minY + frame.height * 0.55)
    }

    private func sendHome() {
        guard visiting else { return }
        visiting = false
        Task { await DeskPetHost.shared.leave() }
    }

    // MARK: Closing

    private func close(_ offence: Offence) async {
        closingNow = true
        defer { closingNow = false }
        // The slam comes first, so it is seen. The tab goes at the end of it.
        DeskPetHost.shared.strike(.close, saying: nil)
        try? await Task.sleep(for: .milliseconds(700))
        // You answered him during the slam, or ended the session: nothing is closed.
        guard manager.mood == .closing else {
            refresh()
            sendHome()
            return
        }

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
            say(Lines.closed(offence, task: task), buttons: [BubbleButton(answer: .reopen, title: "Reopen")], for: 8)
        case false?:
            manager.couldNotClose()
            say(Lines.couldNotClose(offence), buttons: answers())
        case nil:
            // The next look finds you back on task and says so.
            spoke = true
        }
        refresh()
        sendHome()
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
        say(Lines.reopened, for: 3)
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
        Task {
            var line = Lines.started(task: task, minutes: minutes)
            // Better said now than found out when he fails to notice anything.
            if let browser = await openBrowserHeCannotRead() { line += " " + Lines.cannotSeeTabs(in: browser.name) }
            say(line, for: 6)
        }
    }

    /// A browser that is open and whose tabs macOS does not let him read. It asks for nothing.
    private func openBrowserHeCannotRead() async -> Browser? {
        guard !practice else { return nil }
        for browser in BrowserTabs.installed() where BrowserTabs.isRunning(browser) {
            if await BrowserTabs.access(to: browser) != .allowed { return browser }
        }
        return nil
    }

    func endSession() {
        if let report = manager.end(now: Date()) {
            record(report)
            say(Lines.sessionOver(report), for: 8)
        }
        sendHome()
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
                say(Lines.fiveMore(left: manager.session?.snoozesLeft ?? 0), for: 4)
                sendHome()
            } else {
                say(Lines.noMoreMinutes, buttons: answers())
            }
        case .thisIsWork:
            if let offence = manager.thisIsWork() {
                if offence.isGuess {
                    alwaysFine = manager.alwaysFine.sorted()
                    keep(alwaysFine, for: Self.fineKey)
                }
                say(Lines.thisIsWork(offence), for: 4)
                sendHome()
            }
        case .blockIt:
            if let offence = manager.blockIt() {
                blockList = manager.blockList.entries
                keep(blockList, for: Self.blockKey)
                say(Lines.blocked(offence), buttons: answers(canBlock: false), for: 5)
            }
        case .reopen:
            if let latest = closedThings.first { reopen(latest) }
        case .leaveIt:
            leaveTheMess()
        case .doItNow:
            fileThem()
        }
        refresh()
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
        bubble.hide()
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
            bubble.hide()
        }
    }

    // MARK: Practice

    /// Practice only: decide what is "in front". nil is nothing at all.
    func pretend(seen: Seen?) {
        guard practice else { return }
        pretended = seen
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
            switch value("say") {
            case "five":   answer(.fiveMore)
            case "work":   answer(.thisIsWork)
            case "block":  answer(.blockIt)
            case "reopen": answer(.reopen)
            case "leave":  answer(.leaveIt)
            case "now":    answer(.doItNow)
            default:       break
            }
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
        case "/tidy":
            if let over = Int(value("over") ?? "") { tidyOver = over }
            checkDesktop(force: true)
        default:
            break
        }
    }
}
