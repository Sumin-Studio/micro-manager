import Foundation

/// What he says, in his voice: a middle manager who is very polite and never lets go.
/// Every line he can say is here, so they can all be rewritten in one place.
///
/// Most lines have a few versions. `pick` chooses one. Leave it out and it is random.
public enum Lines {
    private static func one(of versions: [String], _ pick: Int?) -> String {
        versions[abs(pick ?? Int.random(in: 0..<versions.count)) % versions.count]
    }

    // MARK: A session

    public static func started(task: String, minutes: Int, pick: Int? = nil) -> String {
        one(of: [
            "Right. “\(task)”, \(minutes) minutes. I will be watching.",
            "“\(task)” for \(minutes) minutes. I have put it in my calendar. And yours.",
            "Kick-off: “\(task)”. \(minutes) minutes. I am right here.",
        ], pick)
    }

    /// Added to `started` when a browser is open that he may not read.
    public static func cannotSeeTabs(in browser: String) -> String {
        "I can't see tabs in \(browser) yet. Allow it on the Permissions page."
    }

    public static func sessionOver(_ report: Report, pick: Int? = nil) -> String {
        var parts = ["Time. “\(report.task)”: \(report.minutes) minute\(report.minutes == 1 ? "" : "s")"]
        if report.tellingsOff > 0 {
            parts.append("\(report.tellingsOff) telling\(report.tellingsOff == 1 ? "" : "s")-off")
        }
        if report.closed > 0 { parts.append("\(report.closed) closed") }
        let numbers = parts.joined(separator: ", ") + "."
        if report.tellingsOff == 0 && report.closed == 0 {
            return numbers + " " + one(of: [
                "Not one telling-off. I am almost disappointed.",
                "Nothing for me to do. Let's not make it awkward.",
            ], pick)
        }
        return numbers + " " + one(of: ["It is all in my notes.", "We will pick this up in your review."], pick)
    }

    // MARK: The ladder

    /// The first thing he says when he rings: he has noticed, and he wonders.
    public static func checkIn(_ offence: Offence, task: String, pick: Int? = nil) -> String {
        one(of: [
            "Hi. Just checking in. Is \(offence.name) part of “\(task)”?",
            "Quick question. What are we doing on \(offence.name)?",
            "Hey. Saw \(offence.name) come up. All good with “\(task)”?",
            "Sorry, is this a bad time? You're on \(offence.name).",
        ], pick)
    }

    public static func scold(_ offence: Offence, task: String, pick: Int? = nil) -> String {
        one(of: [
            "Quick one: \(offence.name) is not “\(task)”.",
            "I notice we are on \(offence.name). “\(task)” is not on \(offence.name).",
            "Help me understand how \(offence.name) gets “\(task)” done.",
        ], pick)
    }

    /// When all he has is a window title, he says so.
    public static func scoldBlind(_ offence: Offence, task: String) -> String {
        "That looks like \(offence.name), not “\(task)”. I can't see tabs in \(offence.app), so closing it is on you."
    }

    /// When Claude said it does not fit the task. `why` is Claude's reason.
    public static func scoldJudged(_ offence: Offence, task: String, pick: Int? = nil) -> String {
        let why = offence.why.map { " " + $0 } ?? ""
        return one(of: [
            "\(offence.name) does not look like “\(task)” to me.\(why)",
            "I asked around. \(offence.name) is not “\(task)”.\(why)",
        ], pick)
    }

    public static func scoldScrolling(_ offence: Offence, minutes: Int, task: String, pick: Int? = nil) -> String {
        one(of: [
            "\(minutes) minutes of scrolling \(offence.name). Is that “\(task)”?",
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
            return "I have put \(offence.name) away. Back to “\(task)”."
        }
        return one(of: [
            "I have gone ahead and closed \(offence.name). Back to “\(task)”.",
            "Closed \(offence.name). You're welcome. “\(task)”, please.",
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

    /// Now and then in a calm session he comes down and walks the floor. Said one time in two.
    public static func walkingTheFloor(task: String, pick: Int? = nil) -> String {
        one(of: [
            "Just walking the floor.",
            "Don't mind me.",
            "Carry on. I'm only looking.",
            "How is “\(task)” coming along?",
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
            : "If you say so. \(offence.name) counts as work until this session ends."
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
        guard let card else { return "No focus sessions today, so nothing to review. Suspicious in itself." }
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
