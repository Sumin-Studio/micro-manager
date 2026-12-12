import Foundation

/// How long each step takes. All in seconds of being off task.
///
/// For a banned site or app it is short, because the user asked for short (12 Dec 2026):
/// "If I get caught on X, 3, 2, 1, countdown, close ... It's giving me way too many
/// warnings, way too much, and then gives us way too much time." So: caught, he comes over
/// (that and his few words are the one warning), he counts 3, 2, 1, and it is shut.
public struct Ladder: Equatable, Sendable {
    /// Only for a guess, which he cannot close: a side-eye.
    public var doubt: TimeInterval = 10
    /// Only for a guess, which he cannot close: he tells you off, and that is all.
    public var scold: TimeInterval = 30
    /// He has seen you on a banned site: a look, and nothing said. It takes no time from
    /// the wait below. The user (12 Dec 2026) missed "the suspicious effects" once the
    /// side-eye step had gone, so the look is back without the step.
    public var notice: TimeInterval = 2
    /// Caught. This long on a banned site and he comes over to the window. Long enough
    /// that a tab going past is not being caught.
    public var march: TimeInterval = 5
    /// He starts counting down. The app holds him at the walk until he is by the window,
    /// so this is only the longest the walk can take before the count.
    public var countdown: TimeInterval = 7
    /// He closes it: three seconds after the count starts.
    public var close: TimeInterval = 10
    /// A close that did not work is tried again after this long, not at once.
    public var retry: TimeInterval = 60
    /// This long back on task and the slate is clean.
    public var forgive: TimeInterval = 20
    /// Outside a focus session: how long on a blocked site before he says something, and again after.
    public var nag: TimeInterval = 300
    /// No key or mouse for this long: you are not there, so he waits.
    public var away: TimeInterval = 120
    /// How long "5 more minutes" buys.
    public var snooze: TimeInterval = 300
    /// How many times a session he gives it.
    public var snoozes = 2
    /// Something he cannot place has been in front this long: time to ask Claude.
    public var wonder: TimeInterval = 20
    /// How many things a session he may ask Claude about.
    public var questions = 40
    /// Scrolling one site without a real pause for this long is doom-scrolling.
    public var scroll: TimeInterval = 180
    /// A pause this long and the scrolling starts from nothing again.
    public var scrollPause: TimeInterval = 15
    /// The longest gap between two looks that still counts as time passing.
    /// A longer one means the Mac was asleep. He looks every two seconds.
    public var longestGap: TimeInterval = 3
    /// 1 is real time. Practice runs set this higher so a whole ladder takes seconds.
    public private(set) var speed: Double = 1

    public init() {}

    /// The same ladder with every wait divided by `speed`.
    public func faster(by speed: Double) -> Ladder {
        guard speed > 0 else { return self }
        var ladder = self
        ladder.doubt /= speed
        ladder.notice /= speed
        ladder.scold /= speed
        ladder.march /= speed
        ladder.countdown /= speed
        ladder.close /= speed
        ladder.retry /= speed
        ladder.forgive /= speed
        ladder.nag /= speed
        ladder.snooze /= speed
        ladder.wonder /= speed
        ladder.scroll /= speed
        ladder.scrollPause /= speed
        ladder.speed = self.speed * speed
        return ladder
    }
}

/// How he feels about what you are doing, mildest first.
public enum Mood: Int, Comparable, Sendable {
    /// Not watching at all.
    case off
    /// On duty, nothing wrong.
    case watching
    case suspicious
    case scolding
    case marching
    case countdown
    case closing

    public static func < (a: Mood, b: Mood) -> Bool { a.rawValue < b.rawValue }
}

/// A focus session: what you said you would do, and until when.
public struct Session: Equatable, Sendable {
    public var task: String
    public var started: Date
    public var ends: Date
    public var snoozesLeft: Int
    public var snoozedUntil: Date?
    /// Block-list lines you said were work. They are fine until the session ends.
    public var allowed: Set<String> = []
    public var offTask: TimeInterval = 0
    /// Off-task seconds by what it was spent on.
    public var offBy: [String: TimeInterval] = [:]
    public var tellingsOff = 0
    public var closed = 0
    /// How many times you said "5 more minutes".
    public var snoozes = 0
    /// How many times you said "This is work".
    public var excuses = 0

    public func left(at now: Date) -> TimeInterval { max(0, ends.timeIntervalSince(now)) }
}

/// How a session went. This is all that is ever kept of one: no titles, no addresses.
public struct Report: Equatable, Sendable, Codable {
    public var task: String
    public var minutes: Int
    public var offTaskMinutes: Int
    public var tellingsOff: Int
    public var closed: Int
    public var snoozes = 0
    public var excuses = 0
    /// What took the most off-task time, by its block-list line or its name.
    public var worst: String?
}

/// Something he cannot place, for the app to put to Claude.
public struct Question: Equatable, Sendable {
    /// What he calls it: a site's host or an app's name.
    public var key: String
    public var app: String
    public var title: String?
    /// The page, without anything after a "?" or "#".
    public var address: String?
    public var task: String
}

/// Something that just happened, for the app to act on once.
public enum Event: Equatable, Sendable {
    case doubt(Offence)
    case scold(Offence)
    case march(Offence)
    /// Close it now. The app answers with `closed` or `couldNotClose`.
    case close(Offence)
    case backOnTask
    /// Outside a session: he only says something.
    case nag(Offence, minutes: Int)
    /// Outside a session: non-stop scrolling on a blocked site.
    case scrolling(Offence, minutes: Int)
    /// Ask Claude whether this fits the task. The app answers with `judged`.
    case wonder(Question)
    case sessionOver(Report)
}

/// What one look came to.
public struct Verdict: Equatable, Sendable {
    public var mood: Mood
    public var offence: Offence?
    /// Whole seconds left on the countdown, while there is one.
    public var closesIn: Int?
    public var events: [Event]
}

/// The manager's rules. Feed it what is in front every second or two with `look`,
/// and do what the events say. It holds no window and asks macOS for nothing.
///
/// While he is watching (the hours set on the setup call) he climbs the ladder. For something on the block list it ends
/// with closing the tab. For his own guesses (Claude's judgement, non-stop scrolling)
/// it ends at telling you off.
/// Outside one, and only if `onDuty`, he nags about a blocked site and does nothing else.
public struct Manager: Sendable {
    public var blockList: BlockList
    public var ladder: Ladder
    /// Watch outside a focus session too.
    public var onDuty = false
    /// Ask Claude about things that are not on the block list. Off until the user says so.
    public var asksClaude = false
    /// Things you have told him are work, for good.
    public var alwaysFine: Set<String> = []
    /// He is not out by your window: on a call, in the notch, or on his way down. The user's
    /// rule is that he cannot close anything from there, so the ladder waits at the walk over
    /// and the countdown starts in full once he is down. The app keeps this up to date.
    public var outOfReach = false

    public private(set) var session: Session?
    public private(set) var mood = Mood.off
    public private(set) var offence: Offence?

    /// Seconds off task in this stretch. Going back on task pauses it. Staying there wipes it.
    private var off: TimeInterval = 0
    private var on: TimeInterval = 0
    private var lastLook: Date?
    /// The close was asked for and the app has not answered yet.
    private var closing = false
    private var nagsGiven = 0

    // Grey areas, this session only.
    private struct Judgement: Sendable {
        var onTask: Bool
        var why: String
    }
    private var judgements: [String: Judgement] = [:]
    private var asked: Set<String> = []
    private var wonderKey: String?
    private var wondered: TimeInterval = 0

    // Scrolling.
    private var scrollKey: String?
    /// Seconds of scrolling this site with no real pause.
    private var scrolled: TimeInterval = 0
    /// Seconds since the wheel last moved.
    private var still: TimeInterval = 0
    private var scrollSaid = false

    public init(blockList: BlockList = BlockList(), ladder: Ladder = Ladder()) {
        self.blockList = blockList
        self.ladder = ladder
    }

    public var isWatching: Bool { session != nil || onDuty }

    // MARK: The session

    public mutating func start(task: String, minutes: Int, now: Date) {
        let length = TimeInterval(max(1, minutes)) * 60 / ladder.speed
        session = Session(task: task, started: now, ends: now.addingTimeInterval(length), snoozesLeft: ladder.snoozes)
        wipe()
        judgements = [:]
        asked = []
        mood = .watching
    }

    /// The day's watch: from now until `ends`, the end of the hours set on the setup call.
    /// A practice run is sped up, and so is how long it lasts.
    public mutating func start(until ends: Date, now: Date) {
        let length = max(60, ends.timeIntervalSince(now)) / ladder.speed
        session = Session(task: Self.work, started: now, ends: now.addingTimeInterval(length), snoozesLeft: ladder.snoozes)
        wipe()
        judgements = [:]
        asked = []
        mood = .watching
    }

    /// What a day's session is called in the day log. He never says it.
    public static let work = "Work"

    @discardableResult
    public mutating func end(now: Date) -> Report? {
        guard let s = session else { return nil }
        session = nil
        wipe()
        judgements = [:]
        asked = []
        mood = onDuty ? .watching : .off
        let length = now.timeIntervalSince(s.started) * ladder.speed
        return Report(
            task: s.task,
            minutes: Int((length / 60).rounded()),
            offTaskMinutes: Int((s.offTask * ladder.speed / 60).rounded()),
            tellingsOff: s.tellingsOff,
            closed: s.closed,
            snoozes: s.snoozes,
            excuses: s.excuses,
            worst: s.offBy.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }?.key
        )
    }

    private mutating func wipe() {
        off = 0
        on = 0
        closing = false
        nagsGiven = 0
        offence = nil
        wonderKey = nil
        wondered = 0
        scrolled = 0
        still = 0
        scrollSaid = false
    }

    // MARK: One look

    public mutating func look(now: Date, seen: Seen?) -> Verdict {
        var events: [Event] = []
        let gap = lastLook.map { min(max(now.timeIntervalSince($0), 0), ladder.longestGap) } ?? 0
        lastLook = now

        if let s = session, now >= s.ends, let report = end(now: now) {
            events.append(.sessionOver(report))
        }
        guard isWatching else {
            mood = .off
            offence = nil
            return Verdict(mood: .off, offence: nil, closesIn: nil, events: events)
        }

        let snoozed = session?.snoozedUntil.map { now < $0 } ?? false
        let away = (seen?.idle ?? 0) >= ladder.away
        let key = seen.flatMap(Things.key(for:))
        countScrolling(seen: seen, key: key, gap: gap)

        var found: Offence?
        if !snoozed, let seen {
            found = blockList.offence(in: seen, allowing: session?.allowed ?? [])
            if found == nil, let s = session, let key, !alwaysFine.contains(key), !s.allowed.contains(key) {
                found = guess(about: key, seen: seen, task: s.task, gap: gap, away: away, events: &events)
            }
        }
        let before = mood

        guard let found else {
            // On task. The clock stops, and after a while it is wiped.
            if before >= .suspicious { events.append(.backOnTask) }
            if off != 0 {
                on += gap
                if on >= ladder.forgive { off = 0; on = 0; nagsGiven = 0 }
            }
            closing = false
            offence = nil
            mood = .watching
            return Verdict(mood: .watching, offence: nil, closesIn: nil, events: events)
        }

        on = 0
        offence = found
        if !away && !closing {
            off += gap
            session?.offTask += gap
            session?.offBy[found.entry, default: 0] += gap
        }

        let rung: Mood
        if session == nil {
            // Outside a session he only says something: once every `nag`, and once
            // when the scrolling has gone on too long.
            let due = Int(off / ladder.nag)
            if due > nagsGiven {
                nagsGiven = due
                events.append(.nag(found, minutes: Int((off * ladder.speed / 60).rounded())))
            }
            if seen?.url != nil, scrolled >= ladder.scroll, !scrollSaid {
                scrollSaid = true
                events.append(.scrolling(found, minutes: Int((scrolled * ladder.speed / 60).rounded())))
            }
            rung = (off >= ladder.nag || scrollSaid) ? .suspicious : .watching
        } else if !found.canAct {
            // He cannot do anything about it, so he stops at telling you off.
            rung = off >= ladder.scold ? .scolding : off >= ladder.doubt ? .suspicious : .watching
        } else if off >= ladder.march, outOfReach || before < .marching {
            // Something he can close. No side-eye and no telling-off: he comes over.
            // One step at a time, however long since the last look, so nothing is ever
            // shut with no warning. And not by your window yet means no countdown and no
            // close: the time waits at the countdown's start.
            off = min(off, ladder.countdown - 0.001)
            rung = .marching
        } else if off >= ladder.countdown, before < .countdown {
            // The count always starts from the top.
            off = ladder.countdown
            rung = .countdown
        } else if off >= ladder.close {
            rung = .closing
        } else if off >= ladder.countdown {
            rung = .countdown
        } else if off >= ladder.march {
            rung = .marching
        } else {
            // Not caught yet, but seen: a look. No event, so nothing is said or counted.
            rung = off >= ladder.notice ? .suspicious : .watching
        }

        if session != nil {
            if found.canAct {
                // The one warning: he is on his way. It counts as a telling-off in the report.
                if before < .marching && rung >= .marching {
                    events.append(.march(found))
                    session?.tellingsOff += 1
                }
            } else {
                if before < .suspicious && rung >= .suspicious { events.append(.doubt(found)) }
                if before < .scolding && rung >= .scolding {
                    events.append(.scold(found))
                    session?.tellingsOff += 1
                }
            }
            if rung == .closing && !closing {
                closing = true
                events.append(.close(found))
            }
        }

        mood = rung
        // A hair off, so that three seconds left never reads as four.
        let closesIn = rung == .countdown ? max(1, Int(((ladder.close - off) * ladder.speed - 0.001).rounded(.up))) : nil
        return Verdict(mood: rung, offence: found, closesIn: closesIn, events: events)
    }

    /// Something that is not on the block list, in a session. He goes by what Claude said
    /// about it, then by the scrolling, and if he knows nothing yet he may ask Claude.
    private mutating func guess(
        about key: String, seen: Seen, task: String, gap: TimeInterval, away: Bool, events: inout [Event]
    ) -> Offence? {
        if let verdict = judgements[key] {
            guard !verdict.onTask else { return nil }
            return Offence(entry: key, name: key, kind: .judged, app: seen.app, bundleID: seen.bundleID, url: seen.url, why: verdict.why)
        }
        if seen.url != nil, scrolled >= ladder.scroll {
            return Offence(entry: key, name: key, kind: .scrolling, app: seen.app, bundleID: seen.bundleID, url: seen.url)
        }
        guard asksClaude, !away else { return nil }
        if key == wonderKey {
            wondered += gap
        } else {
            wonderKey = key
            wondered = 0
        }
        if wondered >= ladder.wonder, !asked.contains(key), asked.count < ladder.questions {
            asked.insert(key)
            events.append(.wonder(Question(key: key, app: seen.app, title: seen.title, address: seen.url.map(Self.bare), task: task)))
        }
        return nil
    }

    /// A page's address without what comes after "?" or "#": that part can hold private things.
    static func bare(_ url: String) -> String {
        guard let cut = url.firstIndex(where: { $0 == "?" || $0 == "#" }) else { return url }
        return String(url[..<cut])
    }

    /// Keeps count of scrolling one site. A short pause is part of it. A long one, or
    /// another site, starts it again.
    private mutating func countScrolling(seen: Seen?, key: String?, gap: TimeInterval) {
        guard let seen, seen.url != nil, let key, key == scrollKey else {
            scrollKey = seen?.url != nil ? key : nil
            scrolled = 0
            still = 0
            scrollSaid = false
            return
        }
        if seen.scrolling {
            scrolled += gap + still
            still = 0
        } else {
            still += gap
            if still >= ladder.scrollPause {
                scrolled = 0
                still = 0
                scrollSaid = false
            }
        }
    }

    /// How long the scrolling has gone on, in real minutes.
    public var scrolledMinutes: Int { Int((scrolled * ladder.speed / 60).rounded()) }

    // MARK: Answers

    /// "5 more minutes". False when he has none left to give, or there is no session.
    public mutating func fiveMoreMinutes(now: Date) -> Bool {
        guard var s = session, s.snoozesLeft > 0 else { return false }
        s.snoozesLeft -= 1
        s.snoozes += 1
        s.snoozedUntil = now.addingTimeInterval(ladder.snooze)
        session = s
        wipe()
        mood = .watching
        return true
    }

    /// "This is work". Something on the block list is fine until the session ends.
    /// One of his own guesses is fine for good (`alwaysFine`: the app saves it).
    /// Returns what was let through, or nil if there was nothing to let through.
    @discardableResult
    public mutating func thisIsWork() -> Offence? {
        guard session != nil, let current = offence else { return nil }
        if current.isGuess {
            alwaysFine.insert(current.entry)
            judgements[current.entry] = nil
        } else {
            session?.allowed.insert(current.entry)
        }
        session?.excuses += 1
        wipe()
        mood = .watching
        return current
    }

    /// "Block it": his guess was right, so it goes on the block list (the app saves it).
    /// The ladder carries on from where it is, and can now end in closing.
    @discardableResult
    public mutating func blockIt() -> Offence? {
        guard let current = offence, current.isGuess else { return nil }
        if !blockList.entries.contains(current.entry) { blockList.entries.append(current.entry) }
        judgements[current.entry] = nil
        return current
    }

    /// Claude's answer to a `wonder`.
    public mutating func judged(_ key: String, onTask: Bool, why: String) {
        guard session != nil else { return }
        judgements[key] = Judgement(onTask: onTask, why: why)
    }

    /// The app closed the tab, or put the app away.
    public mutating func closed() {
        session?.closed += 1
        wipe()
        mood = isWatching ? .watching : .off
    }

    /// The app could not close it. He leaves it for `retry`, then comes over again: the
    /// clock goes back that far, so a close that cannot work is not a bang every ten seconds.
    public mutating func couldNotClose() {
        closing = false
        off = -ladder.retry
        mood = isWatching ? .watching : .off
    }
}
