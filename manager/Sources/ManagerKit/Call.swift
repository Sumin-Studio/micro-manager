import Foundation

/// One call from him, from the ring to the hang-up. When he has something to say about what
/// you are doing he rings, and the telling-off happens in the call, as a chat.
///
/// It keeps no clock of its own: every change says when it happened, so it can be tested.
/// How long things take on screen (the typing, the wait before he hangs up) is the app's.
public struct Call: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        /// He is ringing. Nobody has picked up.
        case ringing
        /// Picked up. Words go back and forth.
        case live
        /// Someone hung up, or nobody picked up.
        case over
    }

    /// How the call got picked up. Every way ends with him on the line.
    public enum Pickup: Equatable, Sendable {
        /// You pressed the green button.
        case you
        /// It rang out, so he picked up for you.
        case rangOut
        /// You pressed the red one. Declining is off.
        case declined
    }

    /// Who a line in the chat is from. `call` is the call itself: "Manager muted you."
    public enum Who: String, Equatable, Sendable {
        case him, you, call
    }

    public struct Message: Equatable, Sendable, Identifiable {
        /// Counts up through the call, so a view can tell a new line from an old one.
        public let id: Int
        public let who: Who
        public let text: String
        public let at: Date
    }

    /// He picks up for you after ringing this long.
    public static let ringsFor: TimeInterval = 2.5
    /// The chat keeps this many lines. The window shows the last few.
    public static let keeps = 20

    /// What the call is about, as a meeting title: "Quick sync re: reddit.com".
    public let topic: String
    public let rang: Date
    public private(set) var phase: Phase = .ringing
    public private(set) var answered: Date?
    public private(set) var ended: Date?
    /// True if you were the one who hung up.
    public private(set) var youHungUp = false
    public private(set) var messages: [Message] = []
    /// What he said while it rang. It goes in the chat once the call is picked up.
    public private(set) var waiting: [String] = []
    private var count = 0

    public init(topic: String, at now: Date) {
        self.topic = topic
        rang = now
    }

    /// Picked up, one way or another. What he said while it rang comes right after.
    public mutating func pickUp(at now: Date, how: Pickup = .you) {
        guard phase == .ringing else { return }
        phase = .live
        answered = now
        add(.call, Lines.pickedUp(how), at: now)
        for line in waiting { add(.him, line, at: now) }
        waiting = []
    }

    /// He says something. While it rings it waits for the pick-up.
    public mutating func he(_ line: String, at now: Date) {
        switch phase {
        case .ringing: waiting.append(line)
        case .live: add(.him, line, at: now)
        case .over: break
        }
    }

    /// What you answered: the words on the button you pressed.
    public mutating func you(_ line: String, at now: Date) {
        guard phase == .live else { return }
        add(.you, line, at: now)
    }

    /// A line from the call itself, not from either of you.
    public mutating func note(_ line: String, at now: Date) {
        guard phase == .live else { return }
        add(.call, line, at: now)
    }

    /// Someone hung up. A call nobody picked up is a missed call.
    public mutating func hangUp(at now: Date, byYou: Bool = false) {
        guard phase != .over else { return }
        let line = phase == .ringing ? Lines.missedCall : byYou ? Lines.youLeft : Lines.heLeft
        add(.call, line, at: now)
        phase = .over
        ended = now
        youHungUp = byYou
        waiting = []
    }

    /// How long it has been picked up, for the clock. Nothing while it rings, and it stops at the hang-up.
    public func length(at now: Date) -> TimeInterval {
        guard let answered else { return 0 }
        return max(0, (ended ?? now).timeIntervalSince(answered))
    }

    /// The call's clock as a call app shows it: "00:42", "01:05", "1:02:03".
    public static func clock(_ seconds: TimeInterval) -> String {
        let whole = max(0, Int(seconds))
        let hours = whole / 3600, minutes = whole / 60 % 60, rest = whole % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, rest) }
        return String(format: "%02d:%02d", minutes, rest)
    }

    private mutating func add(_ who: Who, _ text: String, at now: Date) {
        messages.append(Message(id: count, who: who, text: text, at: now))
        count += 1
        if messages.count > Self.keeps { messages.removeFirst(messages.count - Self.keeps) }
    }
}
