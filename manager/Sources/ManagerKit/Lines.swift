import Foundation

/// What he says, in his voice: a middle manager who is very polite and never lets go.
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
        one(of: [
            "Right. \(minutes) minutes. I will be watching.",
            "\(minutes) minutes. I have put it in my calendar. And yours.",
            "Kick-off. \(minutes) minutes. I am right here.",
        ], pick)
    }

    /// The first thing he says on the desk once the setup call is done. `until` is "until 5 pm".
    public static func dayStarted(_ until: String, pick: Int? = nil) -> String {
        one(of: [
            "Right. I am watching \(until).",
            "Working \(until). I have put it in my calendar. And yours.",
            "Kick-off. I am right here \(until).",
        ], pick)
    }

    /// The app was opened again in the middle of a day that is already set up.
    public static func dayResumed(_ until: String, pick: Int? = nil) -> String {
        one(of: ["Back. Still watching \(until).", "Where were we. Working \(until)."], pick)
    }

    /// Added to the kick-off when a browser is open that he may not read.
    public static func cannotSeeTabs(in browser: String) -> String {
        "I can't see tabs in \(browser) yet. Call me and I will ask macOS."
    }

    public static func sessionOver(_ report: Report, pick: Int? = nil) -> String {
        var parts: [String] = []
        if report.tellingsOff > 0 {
            parts.append("\(report.tellingsOff) telling\(report.tellingsOff == 1 ? "" : "s")-off")
        }
        if report.closed > 0 { parts.append("\(report.closed) closed") }
        guard !parts.isEmpty else {
            return "That's time. " + one(of: [
                "Not one telling-off. I am almost disappointed.",
                "Nothing for me to do. Let's not make it awkward.",
            ], pick)
        }
        return "That's time. " + parts.joined(separator: ", ") + ". "
            + one(of: ["It is all in my notes.", "We will pick this up in your review."], pick)
    }

    // MARK: The ladder

    /// The first thing he says when he rings: he has noticed, and he wonders.
    public static func checkIn(_ offence: Offence, task: String, pick: Int? = nil) -> String {
        one(of: [
            "Hi. Just checking in. Is \(offence.name) work?",
            "Quick question. What are we doing on \(offence.name)?",
            "Hey. Saw \(offence.name) come up. All good?",
            "Sorry, is this a bad time? You're on \(offence.name).",
        ], pick)
    }

    public static func scold(_ offence: Offence, task: String, pick: Int? = nil) -> String {
        one(of: [
            "Quick one: \(offence.name) is not work.",
            "I notice we are on \(offence.name). The work is not on \(offence.name).",
            "Help me understand how \(offence.name) gets the work done.",
        ], pick)
    }

    /// When all he has is a window title, he says so.
    public static func scoldBlind(_ offence: Offence, task: String) -> String {
        "That looks like \(offence.name), not work. I can't see tabs in \(offence.app), so closing it is on you."
    }

    /// When Claude said it does not fit the task. `why` is Claude's reason.
    public static func scoldJudged(_ offence: Offence, task: String, pick: Int? = nil) -> String {
        let why = offence.why.map { " " + $0 } ?? ""
        return one(of: [
            "\(offence.name) does not look like work to me.\(why)",
            "I asked around. \(offence.name) is not work.\(why)",
        ], pick)
    }

    public static func scoldScrolling(_ offence: Offence, minutes: Int, task: String, pick: Int? = nil) -> String {
        one(of: [
            "\(minutes) minutes of scrolling \(offence.name). Is that work?",
            "You have been scrolling \(offence.name) for \(minutes) minutes. I counted.",
        ], pick)
    }

    public static func marching(_ offence: Offence, pick: Int? = nil) -> String {
        one(of: [
            "Right. I am coming over.",
            "Don't get up. I will come to you.",
            "Let me come and look at that with you.",
        ], pick)
    }

    /// One version only: it changes every second as it is.
    public static func countdown(_ offence: Offence, seconds: Int) -> String {
        "Closing \(offence.name) in \(seconds)."
    }

    public static func closed(_ offence: Offence, task: String, pick: Int? = nil) -> String {
        if offence.kind == .app {
            return "I have put \(offence.name) away. Back to work."
        }
        return one(of: [
            "I have gone ahead and closed \(offence.name). Back to work.",
            "Closed \(offence.name). You're welcome. Back to it, please.",
        ], pick)
    }

    public static func couldNotClose(_ offence: Offence) -> String {
        "I could not close \(offence.name). I am going to need you to do that."
    }

    public static func backOnTask(pick: Int? = nil) -> String {
        one(of: ["Good.", "Better.", "There we go.", "Thank you."], pick)
    }

    /// Out on the desk, just before he springs back up into the notch.
    public static func backUpstairs(pick: Int? = nil) -> String {
        one(of: ["I'll be upstairs.", "As you were.", "Back to my notch. Call me if you need me. I'll call you anyway."], pick)
    }

    /// Back at his spot on the desk after a telling-off or a close, where he lives.
    public static func backToMySpot(pick: Int? = nil) -> String {
        one(of: ["As you were.", "I'll be over there.", "Carry on. I can see you from my spot."], pick)
    }

    /// Now and then on a calm day he walks the floor. Said one time in two. Some of these
    /// tell you to hurry up, which is part of the job.
    public static func walkingTheFloor(task: String, pick: Int? = nil) -> String {
        one(of: [
            "Just walking the floor.",
            "Don't mind me.",
            "Carry on. I'm only looking.",
            "How is it coming along?",
            "Chop chop.",
            "Hurry up. The day is not getting any longer.",
            "Love the energy in here.",
        ], pick)
    }

    // MARK: Outside a session

    public static func nag(_ offence: Offence, minutes: Int, pick: Int? = nil) -> String {
        one(of: [
            "\(minutes) minutes on \(offence.name). Just flagging it.",
            "\(minutes) minutes on \(offence.name). Is that the best use of your time?",
        ], pick)
    }

    public static func scrollingNag(_ offence: Offence, minutes: Int) -> String {
        "\(minutes) minutes of scrolling \(offence.name) without a break. Just flagging it."
    }

    // MARK: Your answers

    public static func fiveMore(left: Int) -> String {
        left == 0 ? "Fine. Five minutes. That was your last one, and I am writing it down." : "Fine. Five minutes. I am timing it."
    }

    public static let noMoreMinutes = "No. You have had your extra time. Both of them."

    public static func thisIsWork(_ offence: Offence) -> String {
        offence.isGuess
            ? "Noted. \(offence.name) is fine. I will not ask again."
            : "If you say so. \(offence.name) counts as work for today."
    }

    public static func blocked(_ offence: Offence) -> String {
        "Thought so. \(offence.name) is on the block list now."
    }

    public static let reopened = "Reopened. I am still watching."

    public static let cannotReachClaude = "I can't reach Claude, so I am going by the block list only."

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
        one(of: ["We got cut off.", "I think the line dropped.", "Looks like you dropped off. Anyway."], pick)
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
        if firstTime { return "Hi. I'm your manager now. Two questions and we can start." }
        let hello = hour < 12 ? "Morning." : hour < 18 ? "Afternoon." : "Evening."
        return hello + " Two questions and we can start."
    }

    public static let setupAskHours = "How long are we working today?"

    public static func setupHours(_ hours: Hours) -> String {
        "Working \(hours.words). Noted."
    }

    /// The banned sites as they stand: a few by name, and how many more.
    public static func setupAskSites(_ sites: [String], firstTime: Bool) -> String {
        guard !sites.isEmpty else { return "Nothing is banned right now. Want to pick what I keep you off?" }
        let named = sites.prefix(3).joined(separator: ", ")
        let more = sites.count > 3 ? " and \(sites.count - 3) more" : ""
        return firstTime
            ? "I keep you off these: \(named)\(more). Good?"
            : "Banned, same as last time: \(named)\(more). Keep them?"
    }

    public static func setupKept(_ count: Int) -> String {
        count == 0 ? "Nothing banned today. Bold." : "Kept. \(count) banned today."
    }

    public static let setupPicking = "One kind at a time, then."

    public static func setupAskKind(_ kind: SiteKind) -> String {
        "\(kind.title)? \(kind.suchAs)."
    }

    public static func setupKind(_ kind: SiteKind, banned: Bool) -> String {
        banned ? "\(kind.title): banned." : "\(kind.title): allowed."
    }

    public static func setupPicked(_ count: Int) -> String {
        count == 0 ? "Nothing banned today. Bold." : "That makes \(count) banned today."
    }

    public static let setupAskAccess = "One more thing. macOS has to let me see your windows and your browser tabs, or I can't tell what you are on."

    public static func setupAccess(_ allowed: Bool) -> String {
        allowed ? "Thanks. Say yes when macOS asks." : "Then I can't see much. Call me when you change your mind."
    }

    public static func setupDone(_ hours: Hours) -> String {
        "That's it. I'll be on your desk \(hours.words)."
    }

    /// The day's setup was hung up on before the end. He says it when he rings again.
    public static let setupAgain = "We did not finish. Two questions."

    // MARK: A call you asked for

    public static let askedTopic = "You called"

    public static func youCalled(pick: Int? = nil) -> String {
        one(of: ["You called. What do you need?", "Yes? Make it quick.", "I have a minute. What is it?"], pick)
    }

    public static let tidyOnIt = "On it. I'm coming down to sort your Desktop."
    public static let neverMind = "Then back to work. Both of us."
    public static let accessOnIt = "Say yes when macOS asks. I'll wait."

    // MARK: Back to the office

    /// A few quiet minutes at his spot, and he goes up into the notch and says this on a
    /// short call before he leaves the screen.
    public static let officeTopic = "Heading back"

    public static func backToTheOffice(pick: Int? = nil) -> String {
        one(of: [
            "All quiet. I'm going back to the office.",
            "You seem fine. I'll be in the office. Call me if you need me.",
            "Nothing for me here. Back to the office. I can still see you.",
            "Good. Keep it up. I'm off to the office.",
        ], pick)
    }

    /// The call you ask for from the Manager page, to see what it looks like.
    public static let testCallTopic = "Line check"
    public static func testCall(pick: Int? = nil) -> String {
        one(of: ["Just checking the line works. Carry on.", "Testing, testing. You look busy. Good."], pick)
    }

    // MARK: The Desktop

    public static func tidyWarning(count: Int, seconds: Int) -> String {
        "\(count) files on your Desktop. Filing them in \(seconds)."
    }

    public static let tidyLeft = "Fine. I will leave the mess. For now."
    public static let tidyStarted = "Filing them. Say “put it back” if you disagree."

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
