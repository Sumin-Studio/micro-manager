import AppKit
import DeskPet
import ManagerKit
import SwiftUI

/// Where things sit in his call, in island points. The island's one `BotPlacement` reads
/// `photo` and `tile` (through `IslandConst.viewLayouts`) to put him in his picture, and
/// `ManagerCallView` draws round the same frames.
enum CallLayout {
    /// While it rings: a pill under the notch with a player bar in it, as the post's, and his
    /// picture at the bar's left end.
    static let ringSize = CGSize(width: 440, height: 96)
    static let ringBar = CGRect(x: 10, y: 32, width: 420, height: 56)
    static let photo = CGRect(x: 16, y: 36, width: 48, height: 48)
    static let photoCorner: CGFloat = 12

    /// On the call: the notch's own band on top, his picture on the left and the chat on the
    /// right, and the call's buttons in a bar along the bottom, as a call app has them.
    static let callSize = CGSize(width: IslandConst.expandedWidth, height: 298)
    static let band: CGFloat = 40
    static let tile = CGRect(x: 14, y: band, width: 212, height: 186)
    static let tileCorner: CGFloat = 24
    static let chat = CGRect(x: tile.maxX + 12, y: band, width: callSize.width - tile.maxX - 26, height: tile.height)
    static let controls = CGRect(x: 14, y: tile.maxY + 10, width: callSize.width - 28, height: 52)

    /// What he is cut to while he is in a call view: his picture. nil for any other view.
    static func botMask(for view: IslandView) -> (rect: CGRect, corner: CGFloat)? {
        switch view {
        case .incoming: return (photo, photoCorner)
        case .call:     return (tile, tileCorner)
        default:        return nil
        }
    }
}

/// His countdown, shown on his picture rather than said every second.
struct CallCountdown: Equatable {
    var what: String
    var seconds: Int
    /// Where this countdown started, so the dial's ring can run down.
    var from: Int

    init(what: String, seconds: Int, from: Int? = nil) {
        self.what = what
        self.seconds = seconds
        self.from = max(from ?? seconds, seconds)
    }
}

/// The call he makes when he notices you drifting and tells you off. `ManagerHost` decides
/// when he rings, what he says and when he hangs up (and he leaves it to come down to the desk). This keeps the call (`ManagerKit.Call`), times it (the ring, his
/// typing, the hang-up) and opens and folds the island for it.
@MainActor
final class ManagerCall: ObservableObject {
    static let shared = ManagerCall()
    private init() {}

    @Published private(set) var call: Call?
    /// What you can answer, as chips under the chat.
    @Published private(set) var replies: [BubbleButton] = []
    /// He is typing his next line.
    @Published private(set) var typing = false
    @Published private(set) var countdown: CallCountdown?
    /// Goes up each time you press your microphone, so the button can shake.
    @Published private(set) var micPresses = 0

    /// One of the answer chips was pressed.
    var onAnswer: (ManagerAnswer) -> Void = { _ in }
    /// He asks for a sound by name (`ManagerHost.sound`).
    var onSound: (String) -> Void = { _ in }
    /// The call is over (he hung up, you did, or it rang out).
    var onOver: () -> Void = {}
    /// A practice run is sped up, and so is the call.
    var speed: Double = 1

    /// Ringing, or on the call. Not once it is over.
    var isOn: Bool { call.map { $0.phase != .over } ?? false }
    /// The island stays open from the first ring until "Call ended" has been seen.
    var holdsTheIsland: Bool { call != nil }

    /// He hangs up by himself when nothing has been said on the call for this long. A guess
    /// stops at a telling-off, so without this a call about one would never end. It is longer
    /// than the longest wait on the ladder (30 seconds from the telling-off to the walk over),
    /// or he would hang up just before he set off.
    static let quietFor: TimeInterval = 45

    /// You hung up on him in this stretch off task. His next call starts with "We got cut off."
    private var cutOff = false
    private var quietTurn = 0
    private var whenPickedUp: [@MainActor @Sendable () -> Void] = []
    /// What runs once the call is over and the island has folded away.
    private var whenGone: [@MainActor @Sendable () -> Void] = []
    private var outbox: [(line: String, replies: [BubbleButton])] = []
    private var talking = false
    private var hangUpAfter: TimeInterval?
    /// Goes up with every new call, so the timers of an old one do nothing.
    private var turn = 0
    private var saidOnlyHost = false

    // MARK: Ringing

    /// He rings about `topic`. `then` runs once it is picked up, or at once if he is already on the call.
    func ring(about topic: String, then: @escaping @MainActor @Sendable () -> Void = {}) {
        if isOn {
            if call?.phase == .ringing { whenPickedUp.append(then) } else { then() }
            return
        }
        turn += 1
        let mine = turn
        call = Call(topic: topic, at: Date())
        replies = []
        typing = false
        countdown = nil
        outbox = []
        talking = false
        hangUpAfter = nil
        saidOnlyHost = false
        whenPickedUp = [then]
        whenGone = []
        if cutOff {
            cutOff = false
            call?.he(Lines.cutOff(), at: Date())
        }
        out("manager call: ringing")
        onSound("ring")
        open(.incoming)
        // Nobody says no to him: it rings out and he picks up for you.
        after(Call.ringsFor) { [weak self] in
            guard let self, self.turn == mine else { return }
            self.pickUp(.rangOut)
        }
    }

    /// Picked up: the green button, the red one, or nobody in time.
    func pickUp(_ how: Call.Pickup = .you) {
        guard call?.phase == .ringing else { return }
        call?.pickUp(at: Date(), how: how)
        out("manager call: picked up (\(how))")
        onSound("pickup")
        open(.call)
        keepAwake()
        let waiting = whenPickedUp
        whenPickedUp = []
        // The island takes a moment to open out before he gets going.
        after(0.35) { waiting.forEach { $0() } }
    }

    func decline() { pickUp(.declined) }

    // MARK: Talking

    /// He says a line, with what you can answer. While it rings it waits for the pick-up.
    /// On the call he types for a moment first, one line after another.
    func say(_ line: String, replies: [BubbleButton]) {
        guard let call, call.phase != .over else { return }
        if call.phase == .ringing {
            self.call?.he(line, at: Date())
            self.replies = replies
            return
        }
        outbox.append((line, replies))
        talk()
    }

    private func talk() {
        guard !talking else { return }
        guard !outbox.isEmpty else {
            if let wait = hangUpAfter {
                hangUpAfter = nil
                let mine = turn
                after(wait) { [weak self] in
                    guard let self, self.turn == mine else { return }
                    self.hangUp()
                }
            }
            return
        }
        talking = true
        typing = true
        let (line, next) = outbox.removeFirst()
        let mine = turn
        // Longer lines take a little longer to type, within reason.
        after(min(1.1, 0.45 + Double(line.count) * 0.008)) { [weak self] in
            guard let self, self.turn == mine else { return }
            self.typing = false
            self.call?.he(line, at: Date())
            self.replies = next
            self.talking = false
            self.keepAwake()
            self.talk()
        }
    }

    /// One of the chips. Your words go in the chat, then the host acts on them.
    func choose(_ reply: BubbleButton) {
        guard call?.phase == .live else { return }
        call?.you(reply.answer.yourWords, at: Date())
        replies = []
        keepAwake()
        onAnswer(reply.answer)
    }

    /// Your microphone. He muted you, and only he can undo that.
    func pressMic() {
        micPresses += 1
        guard call?.phase == .live, !saidOnlyHost else { return }
        saidOnlyHost = true
        call?.note(Lines.onlyHostCanUnmute, at: Date())
    }

    /// The closing countdown, on his picture in place of his name. nil takes it away.
    func count(_ seconds: Int?, of what: String) {
        let start = countdown?.what == what ? countdown?.from : nil
        let next = seconds.map { CallCountdown(what: what, seconds: $0, from: start) }
        guard next != countdown else { return }
        countdown = next
        keepAwake()
    }

    // MARK: Hanging up

    /// He hangs up `seconds` after his last line has gone out. `gone` runs once the island
    /// has folded away, or at once when there is no call.
    func hangUp(after seconds: TimeInterval, then gone: (@MainActor @Sendable () -> Void)? = nil) {
        if let gone {
            // Over already, "Call ended" still showing: it waits for the island to fold.
            guard call != nil else { return gone() }
            whenGone.append(gone)
        }
        guard isOn else { return }
        if call?.phase == .ringing {
            hangUp()
            return
        }
        hangUpAfter = seconds
        talk()
    }

    /// You hang up. He takes it personally, and rings back if there is more to say.
    func leave() {
        guard isOn else { return }
        cutOff = true
        hangUp(byYou: true)
    }

    /// This stretch off task is over: the next call starts afresh.
    func stretchOver() {
        cutOff = false
    }

    private func hangUp(byYou: Bool = false) {
        guard isOn else { return }
        call?.hangUp(at: Date(), byYou: byYou)
        out("manager call: over (\(byYou ? "you" : call?.answered == nil ? "missed" : "he") hung up)")
        onSound("hangup")
        onOver()
        replies = []
        typing = false
        countdown = nil
        outbox = []
        talking = false
        hangUpAfter = nil
        whenPickedUp = []
        // A missed call never opened out. The rest show "Call ended" for a moment.
        let mine = turn
        after(call?.answered == nil ? 0.9 : 1.6) { [weak self] in
            guard let self, self.turn == mine else { return }
            self.call = nil
            NotificationCenter.default.post(name: .islandCollapse, object: nil)
            let gone = self.whenGone
            self.whenGone = []
            // The fold takes a moment.
            self.after(0.3) { gone.forEach { $0() } }
        }
    }

    // MARK: Practice

    /// Practice only: a call with lines already in it, so the look can be checked
    /// (IslandRenderer, and the `/call` link).
    func pretend(_ phase: Call.Phase, topic: String, lines: [(Call.Who, String)], replies: [BubbleButton], countdown: CallCountdown?) {
        turn += 1
        let now = Date()
        var made = Call(topic: topic, at: now.addingTimeInterval(-47))
        if phase != .ringing { made.pickUp(at: now.addingTimeInterval(-42), how: .rangOut) }
        for (who, line) in lines {
            switch who {
            case .him: made.he(line, at: now)
            case .you: made.you(line, at: now)
            case .call: made.note(line, at: now)
            }
        }
        if phase == .over { made.hangUp(at: now) }
        call = made
        self.replies = replies
        self.countdown = countdown
        typing = false
    }

    func forget() {
        turn += 1
        whenGone = []
        onOver()
        call = nil
        replies = []
        countdown = nil
        typing = false
    }

    // MARK: Helpers

    /// Something happened on the call: the quiet hang-up starts over.
    private func keepAwake() {
        quietTurn += 1
        let mine = quietTurn, which = turn
        after(Self.quietFor) { [weak self] in
            guard let self, self.turn == which, self.quietTurn == mine,
                  self.call?.phase == .live, !self.talking else { return }
            self.hangUp()
        }
    }

    private func open(_ view: IslandView) {
        NotificationCenter.default.post(name: .hookExpand, object: view)
    }

    private func after(_ seconds: TimeInterval, _ work: @escaping @MainActor @Sendable () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds / max(speed, 1)) {
            MainActor.assumeIsolated { work() }
        }
    }
}

extension ManagerAnswer {
    /// What you said, as it shows on your side of the chat.
    var yourWords: String {
        switch self {
        case .fiveMore:   return "5 more minutes?"
        case .thisIsWork: return "This is work."
        case .blockIt:    return "Fair. Block it."
        case .reopen:     return "Can I have it back?"
        case .leaveIt:    return "Leave it."
        case .doItNow:    return "Do it now."
        }
    }
}
