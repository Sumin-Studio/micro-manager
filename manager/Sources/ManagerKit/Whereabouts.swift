import Foundation

/// Where he is. He is in one place at a time: in the notch (on a call with you, or not),
/// or out on the desk. Never on a call and walking about the screen at once.
///
/// He is a pet who lives on your screen. A call is for setting the day up, for when you
/// call him, and for saying he is off to his office (see `Office`). Everything else, the
/// telling-off and the close too, he does out on the desk. The notch with no call on is
/// his office: he is out of sight there.
public struct Whereabouts: Equatable, Sendable {
    public enum Place: String, Sendable {
        /// In the notch, not on a call.
        case notch
        /// In the notch, on a call with you (ringing or picked up).
        case call
        /// Leaving the call, and dropping out of the notch.
        case goingDown
        /// Out on the desk.
        case desk
        /// Springing back up into the notch.
        case goingUp
    }

    /// Where what he says goes.
    public enum Words: Sendable {
        /// The bubble under the notch.
        case bubble
        /// His call's chat.
        case call
        /// The box beside him on the desk.
        case desk
        /// Nowhere yet: he is on his way, and says it once he is there.
        case held
    }

    public private(set) var place = Place.notch

    public init() {}

    public var words: Words {
        switch place {
        case .notch: return .bubble
        case .call: return .call
        case .desk: return .desk
        case .goingDown, .goingUp: return .held
        }
    }

    /// He is drawn in the notch: in it, or in his picture on the call.
    public var inNotch: Bool { place == .notch || place == .call }
    /// Out of the notch: on the desk, or on the way down or back up.
    public var out: Bool { !inNotch }

    /// He rings, or he is already on the call. Only from the notch: false while he is out.
    public mutating func ring() -> Bool {
        guard inNotch else { return false }
        place = .call
        return true
    }

    /// The call is over. Nothing changes if he has already left it for the desk.
    public mutating func hungUp() {
        if place == .call { place = .notch }
    }

    /// He leaves the notch (and the call, if he is on one) for the desk. False if he is already out.
    public mutating func goDown() -> Bool {
        guard inNotch else { return false }
        place = .goingDown
        return true
    }

    /// He is on the desk.
    public mutating func landed() {
        if place == .goingDown { place = .desk }
    }

    /// The desk would not have him (it was busy): he stays in the notch.
    public mutating func stayed() {
        if place == .goingDown { place = .notch }
    }

    /// He springs back up. False unless he is out on the desk.
    public mutating func goUp() -> Bool {
        guard place == .desk else { return false }
        place = .goingUp
        return true
    }

    /// He is back in the notch.
    public mutating func home() {
        if place == .goingUp { place = .notch }
    }
}

/// Walking the floor: in a calm session he comes down now and then, has a look at what you
/// are doing, and goes back up. This says when.
public struct Rounds: Sendable {
    /// How long between two rounds, in real seconds.
    public static let every: ClosedRange<TimeInterval> = 8 * 60...14 * 60
    /// A round that is due while you are away or he is cross is tried again this much later.
    public static let retry: TimeInterval = 60

    /// 1 is real time. Practice runs set this higher.
    public var speed: Double
    public private(set) var nextAt: Date?

    public init(speed: Double = 1) {
        self.speed = max(speed, 1)
    }

    /// A session started, or he is back from a round or a telling-off: the next round is a
    /// while off. `pick` (0 to 1) chooses where in `every`. Leave it out and it is random.
    public mutating func reset(now: Date, pick: Double? = nil) {
        let share = min(max(pick ?? Double.random(in: 0...1), 0), 1)
        let wait = Self.every.lowerBound + (Self.every.upperBound - Self.every.lowerBound) * share
        nextAt = now.addingTimeInterval(wait / speed)
    }

    /// No more rounds until the next `reset`.
    public mutating func stop() {
        nextAt = nil
    }

    /// True once when a round is due: a session is on and all is well (`calm`), you are at
    /// the Mac (`here`), and he is in the notch with nothing to say. Not calm or not here,
    /// it waits a minute and asks again.
    public mutating func due(now: Date, calm: Bool, here: Bool) -> Bool {
        guard let next = nextAt, now >= next else { return false }
        guard calm, here else {
            nextAt = now.addingTimeInterval(Self.retry / speed)
            return false
        }
        nextAt = nil
        return true
    }
}

/// His office: the notch, where he sits small and watches. He lives on your screen while
/// something is going on. After a quiet minute at his spot he says he is going back to
/// the office and jumps up into the notch, so that he is not on the desktop all the time.
/// The user, 12 Dec 2026: "if nothing happens in a while ... 'Hey, I'm going back to the
/// office'", and after trying three minutes: "the pet should idle on the page for like a
/// minute, and then after a minute, it jumps back". He comes back down when you drift, on
/// his rounds, and after a call. This says when he goes.
public struct Office: Sendable {
    /// How long he sits at his spot with nothing happening before he goes, in real seconds.
    public static let quietFor: TimeInterval = 60
    /// Due while something is going on, he asks again this much later.
    public static let retry: TimeInterval = 30

    /// 1 is real time. Practice runs set this higher.
    public var speed: Double
    /// When he goes, if nothing happens before then. Nil: he is not sitting at his spot.
    public private(set) var leavesAt: Date?

    public init(speed: Double = 1) {
        self.speed = max(speed, 1)
    }

    /// He has just sat down at his spot with nothing to do.
    public mutating func sat(now: Date) {
        leavesAt = now.addingTimeInterval(Self.quietFor / speed)
    }

    /// Something happened on the desk, or he left his spot: the wait is off until he sits again.
    public mutating func stirred() {
        leavesAt = nil
    }

    /// True once, when he has sat long enough and all is quiet (`calm`). Not calm, he asks
    /// again a little later.
    public mutating func due(now: Date, calm: Bool) -> Bool {
        guard let at = leavesAt, now >= at else { return false }
        guard calm else {
            leavesAt = now.addingTimeInterval(Self.retry / speed)
            return false
        }
        leavesAt = nil
        return true
    }
}

