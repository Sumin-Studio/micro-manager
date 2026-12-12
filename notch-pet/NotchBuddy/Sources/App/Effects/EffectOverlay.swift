import AppKit
import SwiftUI

@MainActor
final class EffectPlay: ObservableObject {
    @Published var effect: Effect?
    @Published var saying: String?
    var started = Date()
    /// Set while he winds up for a hit: the screen round him dims until it lands.
    var winding: Date?
    var calm = false
    /// The middle of him in the panel, and how far round him to leave clear.
    var focus = CGPoint.zero
    var body: CGFloat = 30
}

private struct EffectStage: View {
    @ObservedObject var play: EffectPlay

    var body: some View {
        TimelineView(.animation(paused: play.effect == nil)) { line in
            Canvas { context, size in
                guard let effect = play.effect else { return }
                if let from = play.winding {
                    EffectArt.wind(effect, time: line.date.timeIntervalSince(from), scale: EffectBook.shared.scale,
                                   around: play.focus, body: play.body, context: context, size: size)
                } else {
                    EffectArt.draw(effect, time: line.date.timeIntervalSince(play.started), saying: play.saying,
                                   calm: play.calm, scale: EffectBook.shared.scale,
                                   around: play.focus, body: play.body, context: context, size: size)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Shows an effect for a moment, bursting out of him wherever he is: in the notch, or out
/// on the desk. The panel is the size of the screen and see-through, and the burst thins
/// away to nothing, so it has no edge. Clicks go straight through it, it never takes the
/// keyboard and never brings this app to the front.
@MainActor
final class EffectOverlay {
    static let shared = EffectOverlay()
    private init() {}

    private let play = EffectPlay()
    private var panel: NSPanel?
    private var turn = 0

    /// Plays the moment's effect. Returns how long he should wait before he speaks:
    /// nothing when the effect is switched off.
    @discardableResult
    func show(_ moment: Moment, saying: String? = nil) -> TimeInterval {
        let effect = EffectBook.shared[moment]
        guard effect.on, let panel = placed() else { return 0 }
        play.winding = nil
        play.started = Date()
        play.saying = saying
        play.effect = effect
        panel.orderFrontRegardless()
        followHim()
        hide(after: effect.seconds + 0.05)
        return effect.talk
    }

    /// Out on the desk an effect goes where he goes while it plays: he may be running to
    /// your window with it (the rumble of the walk over).
    private var following: Timer?
    private func followHim() {
        following?.invalidate()
        following = nil
        guard DeskPetHost.shared.whereHisBodyIs != nil else { return }
        let clock = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let panel = self.panel, let desk = DeskPetHost.shared.whereHisBodyIs else { return }
                self.play.focus = CGPoint(x: desk.midX - panel.frame.minX, y: panel.frame.maxY - desk.midY)
            }
        }
        RunLoop.main.add(clock, forMode: .common)
        following = clock
    }

    /// He is winding up for the moment's hit: the screen round him dims until `show` lands
    /// it. If nothing lands within `atMost` seconds it goes away again by itself.
    func windUp(_ moment: Moment, atMost seconds: TimeInterval) {
        let effect = EffectBook.shared[moment]
        guard effect.on, effect.hits, effect.dark > 0,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, let panel = placed() else { return }
        play.winding = Date()
        play.saying = nil
        play.effect = effect
        panel.orderFrontRegardless()
        hide(after: seconds)
    }

    /// Puts the panel over the screen he is on and says where he is in it. Nil with no screen.
    /// Where he is drawn while the island shows his call, in screen points: the island hangs
    /// from the top of the screen, centred. nil when there is no call on screen.
    private static func inHisCall(on screen: NSScreen) -> NSRect? {
        let state = AppState.shared
        guard state.mode == .expanded, state.view.isCall, let layout = IslandConst.viewLayouts[state.view],
              let botY = layout.botY else { return nil }
        let (width, _) = islandSize(mode: .expanded, view: state.view, nw: state.notchWidth, nh: state.notchHeight)
        let x = screen.frame.midX - width / 2 + layout.botX
        let y = screen.frame.maxY - botY
        let size = layout.botDiameter
        return NSRect(x: x - size / 2, y: y - size / 2, width: size, height: size)
    }

    private func placed() -> NSPanel? {
        guard let main = NSScreen.screens.first else { return nil }
        // Out on the desk, it comes from where he stands. Otherwise from the notch.
        var screen = main
        let notch = max(main.safeAreaInsets.top, 30)
        var middle = NSPoint(x: main.frame.midX, y: main.frame.maxY - notch / 2)
        // `body` is half his own height, wherever he is: the words sit against him, and
        // their size is a share of it (`EffectArt.unit`). It used to be the room round
        // him, half as much again, which left the words far off: the user (12 Dec 2026),
        // "It should be a lot closer to the actual model itself. It's very detached".
        var body = notch * 0.5
        if let desk = DeskPetHost.shared.whereHisBodyIs {
            middle = NSPoint(x: desk.midX, y: desk.midY)
            body = max(desk.width, desk.height) / 2
            screen = NSScreen.screens.first { $0.frame.contains(middle) } ?? main
        } else if let picture = Self.inHisCall(on: main) {
            // In his call he sits in his picture, a little way under the notch, and bigger.
            // He fills the middle 0.6 of his view there, as on the desk.
            middle = NSPoint(x: picture.midX, y: picture.midY)
            body = picture.height * 0.3
        }
        let panel = self.panel ?? make()
        panel.setFrame(screen.frame, display: false)
        play.focus = CGPoint(x: middle.x - screen.frame.minX, y: screen.frame.maxY - middle.y)
        play.body = body
        play.calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        return panel
    }

    private func hide(after seconds: TimeInterval) {
        turn += 1
        let mine = turn
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.turn == mine else { return }
                self.hide()
            }
        }
    }

    func hide() {
        turn += 1
        following?.invalidate()
        following = nil
        play.winding = nil
        play.effect = nil
        panel?.orderOut(nil)
    }

    private func make() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        // Over the island, under what he says (see ManagerBubble).
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 4)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: EffectStage(play: play))
        self.panel = panel
        return panel
    }

    /// One moment of an effect drawn into a PNG in the temporary folder, over a grey that
    /// stands in for a desktop, with a dot where he is. Nothing shows on screen.
    /// `trying` puts values in by name for this one picture, as `Effect.with` reads them,
    /// and `scale` is how big the effects are next to him, for this one picture.
    /// The picture is a 1280 by 800 screen with him about as big as he is on one.
    @discardableResult
    func picture(_ moment: Moment, at time: Double, saying: String? = nil, onDesk: Bool = false, trying: String? = nil,
                 scale: Double? = nil) -> URL? {
        var effect = EffectBook.shared[moment]
        if let trying { effect = effect.with(trying) }
        let still = EffectStill(effect: effect, time: time, saying: saying,
                                avatar: onDesk ? EffectStill.desk : EffectStill.notch,
                                room: onDesk ? EffectStill.onDesk : EffectStill.inNotch,
                                scale: scale ?? EffectBook.shared.scale,
                                marks: EffectBook.shared.marks, cross: EffectBook.shared.marks.count(for: moment))
            .frame(width: 1280, height: 800)
            .background(Color(white: 0.42))
        let renderer = ImageRenderer(content: still)
        renderer.scale = 1
        guard let image = renderer.cgImage else { return nil }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("micromanager-effect-\(moment.rawValue).png")
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: file)
        return file
    }

    /// The anger marks drawn into a PNG in the temporary folder, close in on three
    /// stand-ins for him: over a grey that stands in for a desktop, and over the black of
    /// the notch. `time` is how long he has been cross. `trying` puts values in by name
    /// for this one picture, as `AngerMarks.with` reads them. Nothing shows on screen.
    @discardableResult
    func marksPicture(at time: Double, trying: String? = nil) -> URL? {
        var marks = EffectBook.shared.marks
        if let trying { marks = marks.with(trying) }
        let still = VStack(spacing: 0) {
            StudioMarksPicture(marks: marks, time: time).frame(width: 720, height: 300).background(Color(white: 0.42))
            StudioMarksPicture(marks: marks, time: time).frame(width: 720, height: 300).background(Color.black)
        }
        let renderer = ImageRenderer(content: still)
        renderer.scale = 1
        guard let image = renderer.cgImage else { return nil }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("micromanager-marks.png")
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: file)
        return file
    }
}
