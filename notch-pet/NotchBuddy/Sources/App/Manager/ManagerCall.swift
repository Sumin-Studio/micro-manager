import AppKit
import DeskPet
import ManagerKit
import SwiftUI

/// Where things sit in his call, in island points. The island's one `BotPlacement` reads
/// `photo` and `tile` (through `IslandConst.viewLayouts`) to put him in his picture, and
/// `ManagerCallView` draws round the same frames.
enum CallLayout {
    /// While it rings: a frosted pill under the notch, his picture on the left with his name
    /// and the meeting beside it, and decline and pick up on the right.
    static let ringSize = CGSize(width: 440, height: 104)
    static let ringBand: CGFloat = 36
    static let ringCorner: CGFloat = 32
    static let photo = CGRect(x: 22, y: 40, width: 52, height: 52)
    static let photoCorner: CGFloat = 16

    /// On the call, as Simon drew it (Figma "Island"): his picture on the left with his name tag
    /// on its corner and the call's buttons under it, and the chat pane on the right, its tabs
    /// up in the band beside the notch.
    static let callSize = CGSize(width: IslandConst.expandedWidth, height: 298)
    static let callCorner: CGFloat = Cosy.Corner.island
    static let band: CGFloat = 40
    static let tile = CGRect(x: 15, y: 43, width: 180, height: 185)
    static let tileCorner: CGFloat = Cosy.Corner.pane
    /// The tag's top left, before it leans.
    static let nameTag = CGPoint(x: 10, y: 31)
    static let controls = CGRect(x: 0, y: 235, width: 204, height: 54)
    /// The chat pane, from the top of its tabs to its bottom: the pane's body starts
    /// `Cosy.Size.tabHeight` down.
    static let pane = CGRect(x: 204, y: 8, width: callSize.width - 204 - Cosy.Space.inset, height: callSize.height - 8 - Cosy.Space.inset)
    /// Where each tab starts, from the pane's left: right-aligned, 6 apart, the last one
    /// level with the pane's right side, so that picked it runs straight down into it.
    static func tabX(_ place: Int, of count: Int) -> CGFloat {
        pane.width - CGFloat(count - place) * Cosy.Size.tabWidth - CGFloat(count - 1 - place) * 6
    }

    /// The cat in his picture: big, his head and shoulders filling it, as a face on a call.
    static let botDiameter: CGFloat = tile.height * 1.12
    static let botCentre = CGPoint(x: tile.midX, y: tile.midY + tile.height * 0.14)

    /// The island's bottom corners for a call view. nil for any other view.
    static func corner(for view: IslandView) -> CGFloat? {
        switch view {
        case .incoming: return ringCorner
        case .call:     return callCorner
        default:        return nil
        }
    }

    /// How big the island is for a call view. nil for any other view.
    static func size(for view: IslandView) -> CGSize? {
        switch view {
        case .incoming: return ringSize
        case .call:     return callSize
        default:        return nil
        }
    }

    /// What he is cut to while he is in a call view: his picture. nil for any other view.
    static func botMask(for view: IslandView) -> (rect: CGRect, corner: CGFloat)? {
        switch view {
        case .incoming: return (photo, photoCorner)
        case .call:     return (tile, tileCorner)
        default:        return nil
        }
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
    var holdsTheIsland: Bool { call != nil && !folding }
    /// The call is over and the island is folding away. The call is kept until it has, so
    /// the island folds with the chat still in it, not emptied first.
    private var folding = false

    /// He hangs up by himself when nothing has been said on the call for this long. A guess
    /// stops at a telling-off, so without this a call about one would never end. It is longer
    /// than the longest wait on the ladder (30 seconds from the telling-off to the walk over),
    /// or he would hang up just before he set off.
    static let quietFor: TimeInterval = 45
    /// On a call that asks you things (the setup call, the call you asked for) he waits
    /// this long instead: you are reading the answers.
    static let quietWhileAsking: TimeInterval = 150
    /// Set by whoever is asking. Back to false when the call is over.
    var asking = false
    /// Pictures only (`IslandRenderer`): the pane opens on its settings tab.
    var opensOnSettings = false
    /// The settings tab is showing. He waits longer before hanging up for quiet: you are
    /// reading, or typing a site in. Back to false when the call is over.
    var onSettings = false
    /// How long he waits with the settings showing and nothing pressed.
    static let quietOnSettings: TimeInterval = 300

    /// The ring that is on can be said no to: the red button hangs up, and so does letting
    /// it ring out. Only the run-through's scene where you keep hanging up on him rings
    /// like this (`RunThrough.Ignored`). Everywhere else nobody says no to him.
    private(set) var canRefuse = false
    /// How long the ring that is on lasts, before the practice speed-up.
    var ringsFor: TimeInterval { canRefuse ? RunThrough.Ignored.ringsFor : Call.ringsFor }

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
    /// `canRefuse`: this ring can be hung up on, and then `then` never runs.
    func ring(about topic: String, canRefuse: Bool = false, then: @escaping @MainActor @Sendable () -> Void = {}) {
        if isOn {
            if call?.phase == .ringing { whenPickedUp.append(then) } else { then() }
            return
        }
        turn += 1
        let mine = turn
        call = Call(topic: topic, at: Date())
        self.canRefuse = canRefuse
        folding = false
        replies = []
        typing = false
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
        // Nobody says no to him: it rings out and he picks up for you. (A ring that can
        // be refused rings out as a missed call.)
        after(ringsFor) { [weak self] in
            guard let self, self.turn == mine, self.call?.phase == .ringing else { return }
            if self.canRefuse { self.hangUp() } else { self.pickUp(.rangOut) }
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
        after(0.35) { [weak self] in
            // Seen once on the installed app (12 Dec 2026): a call picked up in the same
            // moment it rang (one you asked for, his goodbye before the office) went
            // through with the island still on the ringing card, his line never shown.
            // Why is not known. So the island is told again, now that it has opened out.
            if let self, self.call?.phase == .live { self.open(.call) }
            waiting.forEach { $0() }
        }
    }

    /// The red button while it rings. He picks up anyway, unless this ring can be refused.
    func decline() {
        guard canRefuse, call?.phase == .ringing else { return pickUp(.declined) }
        hangUp(byYou: true)
    }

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
        call?.you(reply.said, at: Date())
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

    /// You are doing something on the call that is not an answer (the settings page): he
    /// does not hang up for quiet while you are.
    func stay() {
        guard call?.phase == .live else { return }
        keepAwake()
    }

    // MARK: Hanging up

    /// He hangs up `seconds` after his last line has gone out. `gone` runs once the island
    /// has folded away, or at once when there is no call.
    func hangUp(after seconds: TimeInterval, then gone: (@MainActor @Sendable () -> Void)? = nil) {
        if let gone {
            // Over already, "Call ended" still showing: it waits for the island to fold.
            guard call != nil, !folding else { return gone() }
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
        asking = false
        onSettings = false
        replies = []
        typing = false
        outbox = []
        talking = false
        hangUpAfter = nil
        whenPickedUp = []
        // A missed call never opened out. The rest show "Call ended" for a moment.
        let mine = turn
        after(call?.answered == nil ? 0.9 : 1.6) { [weak self] in
            guard let self, self.turn == mine else { return }
            self.folding = true
            NotificationCenter.default.post(name: .islandCollapse, object: nil)
            let gone = self.whenGone
            self.whenGone = []
            // The fold takes a moment, on the real clock even in a sped-up practice run.
            DispatchQueue.main.asyncAfter(deadline: .now() + IslandWindowController.foldTime + 0.08) {
                MainActor.assumeIsolated {
                    if self.turn == mine {
                        self.call = nil
                        self.folding = false
                    }
                    gone.forEach { $0() }
                }
            }
        }
    }

    // MARK: Practice

    /// Practice only: a call with lines already in it, so the look can be checked
    /// (IslandRenderer, and the `/call` link).
    func pretend(_ phase: Call.Phase, topic: String, lines: [(Call.Who, String)], replies: [BubbleButton]) {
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
        typing = false
    }

    func forget() {
        turn += 1
        whenGone = []
        asking = false
        onSettings = false
        onOver()
        call = nil
        folding = false
        replies = []
        typing = false
    }

    // MARK: Helpers

    /// Something happened on the call: the quiet hang-up starts over.
    private func keepAwake() {
        quietTurn += 1
        let mine = quietTurn, which = turn
        after(onSettings ? Self.quietOnSettings : asking ? Self.quietWhileAsking : Self.quietFor) { [weak self] in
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
        case .quit:       return "I quit."
        case .leaveIt:    return "Leave it."
        case .doItNow:    return "Do it now."
        case .pick1, .pick2, .pick3, .pick4: return "That one."
        }
    }
}
