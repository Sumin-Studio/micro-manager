import ApplicationServices
import ManagerKit
import SwiftUI

/// The manager's page: start a focus session, the block list, what he can see, what he closed.
/// Placeholder look, all from the hub's parts.
struct ManagerPage: View {
    @ObservedObject var router: HubRouter
    @ObservedObject private var manager = ManagerHost.shared
    @Environment(\.hubVisible) private var visible

    @State private var task = ManagerHost.lastTask
    @State private var minutes = ManagerHost.lastMinutes
    @State private var newEntry = ""
    @State private var now = Date()
    @State private var titlesAllowed = AXIsProcessTrusted()
    @State private var browsers: [Browser] = []
    @State private var tabAccess: [String: PermissionStatus] = [:]

    private static let lengths = [15, 25, 45, 60]

    var body: some View {
        HubScrollPage(page: .manager) {
            if manager.practice {
                HubCard(wash: NotchTheme.warn) {
                    HubRow(title: "Practice",
                           detail: "What is in front is made up and nothing real is closed. Everything runs \(Int(manager.speed)) times faster. Start the app without -managerPractice to go back.") {
                        EmptyView()
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HubLabel("Focus session")
                HubCard {
                    if let session = manager.session {
                        running(session)
                    } else {
                        notRunning
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HubLabel("Today's report card")
                HubCard {
                    HubRow(title: "Grade \(manager.card.grade)", detail: cardNumbers) {
                        if manager.card.sessions > 0 {
                            Button("Forget today") { manager.forgetToday() }
                                .buttonStyle(HubButtonStyle(small: true))
                        }
                    }
                    HubDivider()
                    rule(manager.card.review)
                    HubDivider()
                    small("All he keeps of a session is its task, these numbers and the name of what took the most time. On this Mac only, for 14 days.")
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HubLabel("Outside a session")
                HubCard {
                    HubRow(title: "Stay on duty",
                           detail: "With no session running he still notices a blocked site, and says so every 5 minutes you stay on it. He never closes anything outside a session.") {
                        HubToggle(on: Binding(get: { manager.onDuty }, set: { manager.setOnDuty($0) }))
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HubLabel("How he tells you")
                HubCard {
                    HubRow(title: "Big effects",
                           detail: "Bold words and focus lines over the screen when he catches you, then he speaks. Each one can be changed on the Studio page. With Reduce Motion on they do not flash or shake.") {
                        HubToggle(on: Binding(get: { manager.bigEffects }, set: { manager.setBigEffects($0) }))
                    }
                    HubDivider()
                    HubRow(title: "He calls you",
                           detail: "When he notices you drifting, the notch rings and opens into a call. You can answer, decline (he answers anyway) or hang up (he rings back). He hangs up when you get back to work. If he gets cross he leaves the call and comes down to your desk.") {
                        Button("Try it") { manager.tryCall() }
                            .buttonStyle(HubButtonStyle(small: true))
                    }
                    HubDivider()
                    HubRow(title: "Walks the floor",
                           detail: "Now and then in a calm session he drops out of the notch, strolls about, has a look at what you are doing and goes back up.") {
                        HubToggle(on: Binding(get: { manager.walksTheFloor }, set: { manager.setWalksTheFloor($0) }))
                    }
                    HubDivider()
                    HubRow(title: "Say it out loud",
                           detail: "He reads his lines in the Mac's own voice. Off unless you switch it on.") {
                        HubToggle(on: Binding(get: { manager.speaks }, set: { manager.setSpeaks($0) }))
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HubLabel("What is not on the block list")
                HubCard {
                    HubRow(title: "Ask Claude",
                           detail: "In a session, when something that is not on the block list stays in front for 20 seconds, he asks Claude whether it fits the task. That sends the task, the app's name, the window's title and the page's address (nothing after a ?) to Claude, through your own login. Nothing else leaves this Mac.") {
                        HubToggle(on: Binding(get: { manager.asksClaude }, set: { manager.setAsksClaude($0) }))
                    }
                    if let trouble = manager.claudeTrouble {
                        HubDivider()
                        HubRow(title: "Claude did not answer", detail: "\(trouble) He goes by the block list until the next session.") {
                            EmptyView()
                        }
                    }
                    HubDivider()
                    HubRow(title: "Non-stop scrolling",
                           detail: "Always on, and nothing leaves this Mac for it. Scroll one site for 3 minutes without a real pause in a session and he says so.") {
                        EmptyView()
                    }
                    HubDivider()
                    small("These are his guesses, so he only tells you off about them and never closes them. “This is work” settles it for good. “Block it” puts it on the block list.")
                    if !manager.alwaysFine.isEmpty {
                        HubDivider()
                        small("Always fine, because you said so. Click one and he may bring it up again.")
                        HubWrap(spacing: 6) {
                            ForEach(manager.alwaysFine, id: \.self) { entry in
                                HubChip(title: "\(entry)  ×") { manager.askAgain(about: entry) }
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HubLabel("Block list")
                HubCard {
                    small("Sites and apps that are never the task. A site covers every page on it. Click one to take it off.")
                    HubWrap(spacing: 6) {
                        ForEach(manager.blockList, id: \.self) { entry in
                            HubChip(title: "\(entry)  ×") { manager.unblock(entry) }
                        }
                    }
                    HubDivider()
                    HStack(spacing: 8) {
                        HubField(placeholder: "Add a site or an app: news.ycombinator.com, Messages", text: $newEntry, onSubmit: add)
                        Button("Add", action: add)
                            .buttonStyle(HubButtonStyle(primary: true, small: true))
                            .disabled(BlockList.tidy(newEntry) == nil)
                        Button("Reset") { manager.resetBlockList() }
                            .buttonStyle(HubButtonStyle(small: true))
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HubLabel("What he can see")
                HubCard {
                    HubRow(title: "The app in front", detail: "Always. macOS needs no permission for it.") {
                        HubStatusLine(label: "", value: "allowed", color: NotchTheme.ok).fixedSize()
                    }
                    HubDivider()
                    HubRow(title: "Window titles",
                           detail: "Accessibility. Only used to guess the site in a browser he cannot read, like Firefox. There he tells you off but cannot close anything.") {
                        HubStatusLine(label: "", value: titlesAllowed ? "allowed" : "not allowed",
                                      color: titlesAllowed ? NotchTheme.ok : NotchTheme.muted).fixedSize()
                    }
                    ForEach(browsers, id: \.bundleID) { browser in
                        HubDivider()
                        let status = tabAccess[browser.bundleID] ?? .unknown
                        HubRow(title: "Tabs in \(browser.name)",
                               detail: "The address of the tab in front. Without it every site in \(browser.name) looks the same to him.") {
                            HubStatusLine(label: "", value: status == .unknown ? "open it to check" : status.word, color: status.color).fixedSize()
                        }
                    }
                    HubDivider()
                    HubRow(title: "Allow or refuse",
                           detail: "He never asks by himself. What he sees stays on this Mac: nothing is saved and nothing is sent anywhere.") {
                        Button("Permissions") { router.page = .permissions }
                            .buttonStyle(HubButtonStyle(small: true))
                    }
                }
            }

            if !manager.closedThings.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HubLabel("Closed since the app started")
                    HubCard {
                        ForEach(manager.closedThings) { thing in
                            HubRow(title: thing.name, detail: closedDetail(thing)) {
                                Button("Reopen") { manager.reopen(thing) }
                                    .buttonStyle(HubButtonStyle(small: true))
                            }
                            if thing != manager.closedThings.last { HubDivider() }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HubLabel("His rules")
                HubCard {
                    rule("He only closes something during a focus session you started.")
                    HubDivider()
                    rule("First a look, then a telling-off, then he walks over and counts down from 10. Go back to work at any point and he stops.")
                    HubDivider()
                    rule("He closes the tab in front, and only if it is still on the blocked site. Every other tab is left alone.")
                    HubDivider()
                    rule("An app is hidden, never quit, so nothing you were writing is lost.")
                    HubDivider()
                    rule("\"5 more minutes\" works twice a session. \"This is work\" lets a blocked site through until the session ends.")
                    HubDivider()
                    rule("Anything he closes can be reopened from here.")
                }
            }
        }
        .onAppear {
            now = Date()
            look()
        }
        .onChange(of: visible) { _, _ in now = Date() }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { tick in
            guard visible else { return }
            now = tick
            // System Settings may have changed something: look again now and then.
            if Int(tick.timeIntervalSinceReferenceDate) % 3 == 0 { look() }
        }
    }

    // MARK: The session card

    @ViewBuilder private var notRunning: some View {
        HubField(placeholder: "What are you working on?", text: $task, onSubmit: start)
        HStack(spacing: 6) {
            ForEach(Self.lengths, id: \.self) { length in
                HubChip(title: "\(length) min", selected: minutes == length, accent: true) { minutes = length }
            }
            Spacer(minLength: 8)
            Button("Start", action: start)
                .buttonStyle(HubButtonStyle(primary: true))
                .disabled(task.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        small("While it runs he watches the app and the tab in front. Stay on a blocked site and he gets cross, step by step, and in the end closes it.")
        if let report = manager.lastReport {
            HubDivider()
            HubRow(title: "Last session", detail: Lines.sessionOver(report)) { EmptyView() }
        }
    }

    @ViewBuilder private func running(_ session: Session) -> some View {
        HubRow(title: "“\(session.task)”", detail: "\(clock(session.left(at: now) * manager.speed)) left") {
            HStack(spacing: 10) {
                HubStatusLine(label: "now:", value: moodWord, color: moodColor).fixedSize()
                Button("End") { manager.endSession() }
                    .buttonStyle(HubButtonStyle(small: true))
            }
        }
        HubDivider()
        HubRow(title: "In front", detail: frontLine) {
            if manager.mood >= .scolding, manager.mood != .closing {
                HStack(spacing: 6) {
                    if session.snoozesLeft > 0 {
                        Button("5 more minutes") { manager.answer(.fiveMore) }
                            .buttonStyle(HubButtonStyle(small: true))
                    }
                    Button("This is work") { manager.answer(.thisIsWork) }
                        .buttonStyle(HubButtonStyle(small: true))
                    if manager.offence?.isGuess == true {
                        Button("Block it") { manager.answer(.blockIt) }
                            .buttonStyle(HubButtonStyle(small: true))
                    }
                }
            }
        }
        HubDivider()
        HubRow(title: "So far",
               detail: "\(session.tellingsOff) telling\(session.tellingsOff == 1 ? "" : "s")-off, \(session.closed) closed, \(session.snoozesLeft) of \"5 more minutes\" left") {
            EmptyView()
        }
        if !manager.lastLine.isEmpty {
            HubDivider()
            HubRow(title: "He said", detail: manager.lastLine) { EmptyView() }
        }
    }

    // MARK: Parts

    private func rule(_ text: String) -> some View {
        Text(text)
            .font(.plex(size: 12))
            .foregroundColor(NotchTheme.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 2)
    }

    /// A small grey note inside a card.
    private func small(_ text: String) -> some View {
        Text(text)
            .font(.plex(size: 11))
            .foregroundColor(NotchTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var cardNumbers: String {
        let card = manager.card
        guard card.sessions > 0 else { return "No sessions yet today." }
        return "\(card.sessions) session\(card.sessions == 1 ? "" : "s"), \(card.minutes) minutes, \(card.offTaskMinutes) off task, "
            + "\(card.tellingsOff) telling\(card.tellingsOff == 1 ? "" : "s")-off, \(card.closed) closed."
    }

    private func start() {
        manager.startSession(task: task, minutes: minutes)
    }

    private func add() {
        if manager.block(newEntry) { newEntry = "" }
    }

    private func look() {
        let trusted = AXIsProcessTrusted()
        if trusted != titlesAllowed { titlesAllowed = trusted }
        let found = BrowserTabs.installed()
        if found != browsers { browsers = found }
        for browser in found {
            Task {
                let status = await BrowserTabs.access(to: browser)
                if tabAccess[browser.bundleID] != status { tabAccess[browser.bundleID] = status }
            }
        }
    }

    private func clock(_ seconds: TimeInterval) -> String {
        let whole = max(0, Int(seconds.rounded(.up)))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }

    private func closedDetail(_ thing: ClosedThing) -> String {
        let time = thing.at.formatted(date: .omitted, time: .shortened)
        if let url = thing.url { return "\(time), in \(thing.app): \(url)" }
        return "\(time), hidden. It is still open."
    }

    /// What he sees in front, in a few words.
    private var frontLine: String {
        guard let seen = manager.seen else { return "Nothing yet." }
        if let address = seen.url, let host = URL(string: address)?.host { return "\(seen.app): \(host)" }
        if let title = seen.title, !title.isEmpty { return "\(seen.app): \(title)" }
        return seen.app
    }

    private var moodWord: String {
        switch manager.mood {
        case .off:        return "off"
        case .watching:   return "watching"
        case .suspicious: return "suspicious"
        case .scolding:   return "telling you off"
        case .marching:   return "coming over"
        case .countdown:  return "closing in \(manager.closesIn ?? 0)"
        case .closing:    return "closing"
        }
    }

    private var moodColor: Color {
        switch manager.mood {
        case .off:        return NotchTheme.muted
        case .watching:   return NotchTheme.ok
        case .suspicious: return NotchTheme.warn
        default:          return NotchTheme.accent
        }
    }
}
