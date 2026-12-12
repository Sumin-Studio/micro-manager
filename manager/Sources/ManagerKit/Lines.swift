import Foundation

/// What he says, in his voice: a blunt manager. A few words, straight to the point, and
/// he tells, he does not ask. The user (12 Dec 2026): "Is my manager giving me 10,000 outs?
/// No, he just calls me out and changes it. Even the writing style, it's very overly too
/// much. It's just: say straight to the point." (Before that he was a very polite middle
/// manager who explained himself. That is gone: do not bring the long lines back.)
/// Every line he can say is here, so they can all be rewritten in one place.
///
/// Most lines have a few versions. `pick` chooses one. Leave it out and it is random.
public enum Lines {
    private static func one(of versions: [String], _ pick: Int?) -> String {
        versions[abs(pick ?? Int.random(in: 0..<versions.count)) % versions.count]
    }

    // MARK: The day
    //
    // There is no task in his words: the user's rule is that this is not a focus session.
    // He keeps you working for the hours you gave him on the setup call. The `task` some
    // of these take is kept for the practice links and is not said.

    /// A practice run started by link. A real day starts with `dayStarted`.
    public static func started(task: String, minutes: Int, pick: Int? = nil) -> String {
        one(of: ["\(minutes) minutes. Go.", "\(minutes) minutes. Work."], pick)
    }

    /// The first thing he says on the desk once the setup call is done. `until` is "until 5 pm".
    public static func dayStarted(_ until: String, pick: Int? = nil) -> String {
        one(of: ["Watching \(until).", "Work \(until). Go."], pick)
    }

    /// The app was opened again in the middle of a day that is already set up.
    public static func dayResumed(_ until: String, pick: Int? = nil) -> String {
        one(of: ["Back. Watching \(until)."], pick)
    }

    /// Added to the kick-off when a browser is open that he may not read.
    public static func cannotSeeTabs(in browser: String) -> String {
        "Can't see \(browser) tabs. Click me."
    }

    /// `quit`: you ended the day yourself ("I quit"), so it is not the clock that says so.
    public static func sessionOver(_ report: Report, quit: Bool = false, pick: Int? = nil) -> String {
        let opening = quit ? "Done for today. " : "That's time. "
        var parts: [String] = []
        if report.tellingsOff > 0 { parts.append("\(report.tellingsOff) caught") }
        if report.closed > 0 { parts.append("\(report.closed) closed") }
        guard !parts.isEmpty else { return opening + "Clean day." }
        return opening + parts.joined(separator: ", ") + "."
    }

    // MARK: The ladder

    /// The first thing he says when he rings: he has noticed, and he wonders.
    public static func checkIn(_ offence: Offence, task: String, pick: Int? = nil) -> String {
        one(of: ["\(offence.name)?", "Is \(offence.name) work?"], pick)
    }

    public static func scold(_ offence: Offence, task: String, pick: Int? = nil) -> String {
        one(of: ["\(offence.name) is not work.", "Off \(offence.name)."], pick)
    }

    /// When all he has is a window title, he says so.
    public static func scoldBlind(_ offence: Offence, task: String) -> String {
        "That looks like \(offence.name). Close it."
    }

    /// When Claude said it does not fit the task. `why` is Claude's reason.
    public static func scoldJudged(_ offence: Offence, task: String, pick: Int? = nil) -> String {
        let why = offence.why.map { " " + $0 } ?? ""
        return one(of: ["\(offence.name) is not work.\(why)"], pick)
    }

    public static func scoldScrolling(_ offence: Offence, minutes: Int, task: String, pick: Int? = nil) -> String {
        one(of: ["\(minutes) minutes scrolling \(offence.name). Enough."], pick)
    }

    /// Caught on a banned site: the one thing he says, by your window, before he counts
    /// 3, 2, 1 and shuts it. A few words, and never a question.
    public static func caught(_ offence: Offence, pick: Int? = nil) -> String {
        one(of: [
            "\(offence.name). No.",
            "Off \(offence.name).",
            "Not \(offence.name).",
            "\(offence.name). Closing it.",
        ], pick)
    }

    /// Only the fork's way (he lives in the notch) says this now.
    public static func marching(_ offence: Offence, pick: Int? = nil) -> String {
        one(of: ["Coming over."], pick)
    }

    /// The count is the number and nothing else.
    public static func countdown(_ offence: Offence, seconds: Int) -> String {
        "\(seconds)"
    }

    /// Only the fork's way says this now: on the desk he shuts it and says nothing.
    public static func closed(_ offence: Offence, task: String, pick: Int? = nil) -> String {
        offence.kind == .app ? "Put \(offence.name) away." : "Closed \(offence.name)."
    }

    public static func couldNotClose(_ offence: Offence) -> String {
        "Can't close \(offence.name). You do it."
    }

    public static func backOnTask(pick: Int? = nil) -> String {
        one(of: ["Good.", "Better."], pick)
    }

    /// Out on the desk, just before he springs back up into the notch.
    public static func backUpstairs(pick: Int? = nil) -> String {
        one(of: ["As you were."], pick)
    }

    /// Back at his spot on the desk after a telling-off or a close, where he lives.
    public static func backToMySpot(pick: Int? = nil) -> String {
        one(of: ["As you were."], pick)
    }

    /// Now and then on a calm day he walks the floor. Said one time in two. Some of these
    /// tell you to hurry up, which is part of the job.
    public static func walkingTheFloor(task: String, pick: Int? = nil) -> String {
        one(of: ["Chop chop.", "Hurry up.", "Keep going.", "Don't mind me."], pick)
    }

    // MARK: Outside a session

    public static func nag(_ offence: Offence, minutes: Int, pick: Int? = nil) -> String {
        one(of: ["\(minutes) minutes on \(offence.name)."], pick)
    }

    public static func scrollingNag(_ offence: Offence, minutes: Int) -> String {
        "\(minutes) minutes scrolling \(offence.name)."
    }

    // MARK: Your answers

    public static func fiveMore(left: Int) -> String {
        left == 0 ? "Five minutes. Last one." : "Five minutes."
    }

    public static let noMoreMinutes = "No skips left."

    public static func thisIsWork(_ offence: Offence) -> String {
        offence.isGuess ? "\(offence.name) is fine." : "\(offence.name) is fine today."
    }

    public static func blocked(_ offence: Offence) -> String {
        "\(offence.name) is banned now."
    }

    public static let reopened = "Reopened."

    public static let cannotReachClaude = "Can't reach Claude. Block list only."

    // MARK: A call

    /// The name on his side of the call.
    public static let caller = "Manager"

    /// What the call is called, as if it were in your calendar.
    public static func callTopic(_ offence: Offence, pick: Int? = nil) -> String {
        one(of: [
            "Quick sync re: \(offence.name)",
            "Touching base on \(offence.name)",
            "Ad hoc 1:1: \(offence.name)",
            "Alignment on \(offence.name)",
            "Quick check-in: \(offence.name)",
        ], pick)
    }

    /// Under his name while it rings.
    public static let ringing = "is calling you…"

    /// The call's own line once it is picked up. He always mutes you.
    public static func pickedUp(_ how: Call.Pickup) -> String {
        switch how {
        case .you:      return "Manager muted you."
        case .rangOut:  return "Manager answered for you, and muted you."
        case .declined: return "Declining is turned off for this call. Manager muted you."
        }
    }

    /// When you press your own microphone.
    public static let onlyHostCanUnmute = "Only the host can unmute you."

    /// He rings back after you hung up on him, and starts with this.
    public static func cutOff(pick: Int? = nil) -> String {
        one(of: ["We got cut off."], pick)
    }

    public static let heLeft = "Manager left the call."
    public static let youLeft = "You left the call."
    public static let missedCall = "Missed call from Manager."
    /// Over the picture of him once the call is over.
    public static let callEnded = "Call ended"

    // MARK: The setup call

    /// What the setup call is called, as if it were in your calendar.
    public static let setupTopic = "Today's set-up"

    public static func setupHello(firstTime: Bool, hour: Int) -> String {
        if firstTime { return "I'm your manager now. Two questions." }
        let hello = hour < 12 ? "Morning." : hour < 18 ? "Afternoon." : "Evening."
        return hello + " Two questions."
    }

    public static let setupAskHours = "How long today?"

    public static func setupHours(_ hours: Hours) -> String {
        "Working \(hours.words)."
    }

    /// The banned sites as they stand: a few by name, and how many more.
    public static func setupAskSites(_ sites: [String], firstTime: Bool) -> String {
        guard !sites.isEmpty else { return "Nothing is banned. Pick some?" }
        let named = sites.prefix(3).joined(separator: ", ")
        let more = sites.count > 3 ? " and \(sites.count - 3) more" : ""
        return firstTime
            ? "Banned: \(named)\(more). Good?"
            : "Banned, same as last time: \(named)\(more). Keep?"
    }

    public static func setupKept(_ count: Int) -> String {
        count == 0 ? "Nothing banned." : "\(count) banned."
    }

    public static let setupPicking = "One kind at a time."

    public static func setupAskKind(_ kind: SiteKind) -> String {
        "\(kind.title)? \(kind.suchAs)."
    }

    public static func setupKind(_ kind: SiteKind, banned: Bool) -> String {
        banned ? "\(kind.title): banned." : "\(kind.title): allowed."
    }

    public static func setupPicked(_ count: Int) -> String {
        count == 0 ? "Nothing banned." : "\(count) banned."
    }

    public static let setupAskAccess = "macOS has to let me see your windows and tabs."

    public static func setupAccess(_ allowed: Bool) -> String {
        allowed ? "Say yes to macOS." : "Then I can't see much."
    }

    public static func setupDone(_ hours: Hours) -> String {
        "Done. Watching \(hours.words)."
    }

    /// The day's setup was hung up on before the end. He says it when he rings again.
    public static let setupAgain = "We did not finish. Two questions."

    // MARK: A call you asked for

    public static let askedTopic = "You called"

    public static func youCalled(pick: Int? = nil) -> String {
        one(of: ["Yes?", "What is it?"], pick)
    }

    /// You clicked him out on the desk: he asks right there, with no call.
    public static func youClicked(pick: Int? = nil) -> String {
        one(of: ["Yes?", "What is it?"], pick)
    }

    public static let tidyOnIt = "On it."
    /// The same, asked for on the desk: he is down already.
    public static let tidyOnItHere = "On it."
    /// Setting the day up is a call, so asked for on the desk he goes up and rings.
    public static let callingYou = "Calling you."
    public static let neverMind = "Fine."
    public static let accessOnIt = "Say yes to macOS."

    // MARK: The run-through
    //
    // The scenes the user films (`RunThrough`). Two of them are calls where he is cross,
    // which a call never is in a real day: they are here because the user asked for those
    // scenes ("They'll call me, and then it'll [berate] me for taking too long", and "he
    // keeps calling, we keep hanging up, and eventually he jumps out").

    /// What the call is about, while it rings.
    public static let lateTopic = "Quick sync re: the deadline"
    /// He tells you off for taking too long, one line after another, and hangs up.
    public static let late = ["Still not done.", "You said an hour.", "That was this morning.", "Hurry up."]
    /// What each ring is about, in the scene where you keep hanging up: crosser each time.
    public static func ignoredTopic(_ ring: Int) -> String {
        switch ring {
        case ...1: return "Quick sync"
        case 2:    return "Quick sync. Again."
        default:   return "Pick up."
        }
    }
    /// You picked up after all.
    public static func pickedUp(pick: Int? = nil) -> String {
        one(of: ["Finally.", "About time."], pick)
    }
    /// Out of the notch and stamping, after the last hang-up.
    public static func hungUpOnMe(pick: Int? = nil) -> String {
        one(of: ["You hung up on me.", "Pick up when I call.", "Three times. Three."], pick)
    }
    /// The end of his smoke.
    public static func backToWork(pick: Int? = nil) -> String {
        one(of: ["Back to work.", "Break's over."], pick)
    }

    // MARK: Back to the office

    /// A quiet minute at his spot, and he says this in his box on the desk, then jumps up
    /// into the notch. Never on a call: the user found a call for it made no sense.
    public static func backToTheOffice(pick: Int? = nil) -> String {
        one(of: ["Back to the office.", "Off to the office."], pick)
    }

    /// The call you ask for from the Manager page, to see what it looks like.
    public static let testCallTopic = "Line check"
    public static func testCall(pick: Int? = nil) -> String {
        one(of: ["Line works."], pick)
    }

    // MARK: The Desktop

    public static func tidyWarning(count: Int, seconds: Int) -> String {
        "\(count) files on your Desktop. Filing them in \(seconds)."
    }

    public static let tidyLeft = "Fine. Leaving it."
    public static let tidyStarted = "Filing them."

    // MARK: The report card

    /// A few words on the day. `card` is nil when there was nothing to grade.
    public static func review(grade: String, card: ReportCard?) -> String {
        guard let card else { return "Nothing to review yet today. Suspicious in itself." }
        let mostly = card.worst.map { ", mostly on \($0)" } ?? ""
        switch grade {
        case "A":
            return "\(card.minutes) minutes and hardly a wobble. I had very little to do. Don't make a habit of it."
        case "B":
            return "Solid. \(card.offTaskMinutes) minute\(card.offTaskMinutes == 1 ? "" : "s") went missing\(mostly). We can do better."
        case "C":
            return "Mixed. \(card.tellingsOff) telling\(card.tellingsOff == 1 ? "" : "s")-off and \(card.offTaskMinutes) minutes off task\(mostly). Let's circle back on that tomorrow."
        case "D":
            return "Not our best day. \(card.offTaskMinutes) of \(card.minutes) minutes off task\(mostly), and I closed \(card.closed) for you. I would like to see some ownership."
        default:
            return "We need to talk. \(card.offTaskMinutes) of \(card.minutes) minutes off task\(mostly)."
        }
    }
}
