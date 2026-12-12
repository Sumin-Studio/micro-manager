import AppKit
import DeskPet
import SwiftUI

// The character on the desk is the character in the notch: both ask AvatarRegistry for a
// renderer. Swap the avatar in Settings (placeholder, 3D model) and both change.

/// What the drawing needs to know about him this frame.
@MainActor
final class DeskAvatarModel: ObservableObject {
    /// His renderer, rebuilt when the avatar is switched in Settings.
    let box = AvatarBox()
    @Published var state: BotState = .idle
    /// Drawn only while the stage is on screen, so he costs nothing while hidden.
    @Published var showing = false
    /// Set while he walks: he looks where he is going. nil: he looks at the pointer.
    var walkingLeft: Bool?
    /// The middle of his body on screen (AppKit points, y grows upward).
    var centre: () -> NSPoint = { .zero }
    /// Points of view round his square on every side (`DeskAvatarCharacter.room`).
    var room: CGFloat = 0
}

struct DeskAvatarView: View {
    @ObservedObject var model: DeskAvatarModel
    @ObservedObject private var registry = AvatarRegistry.shared
    @ObservedObject private var marks = EffectBook.shared

    var body: some View {
        let renderer = model.box.renderer
        let native = renderer.makeNativeView()
        TimelineView(.animation(paused: !model.showing)) { timeline in
            let frame = timeline.date
            ZStack {
                // The 2D look and the anger marks keep to his square. The 3D view takes
                // the room round it too, so a reaching arm or a rising ear is not cut off.
                Canvas { context, size in
                    _ = frame
                    feedInputs(renderer)
                    MochiFrameClock.advance(renderer)
                    if native == nil { renderer.draw(context: context, size: size) }
                }
                .padding(model.room)
                if let native { AvatarNativeView(view: native).allowsHitTesting(false) }
                // The anger marks by his head while he is cross.
                AngerMarksLayer(count: model.showing ? marks.marks.count(for: model.state) : 0)
                    .padding(model.room)
            }
        }
        .onChange(of: registry.generation) { _, _ in
            model.box.sync()
            model.box.renderer.setState(model.state, force: true)
            model.box.renderer.setShowing(model.showing)
            model.objectWillChange.send()
        }
        // Off the screen (in his office, or on a call) he is not drawn at all.
        .onChange(of: model.showing, initial: true) { _, on in model.box.renderer.setShowing(on) }
        .onChange(of: model.state) { _, newState in model.box.renderer.setState(newState) }
        .onAppear { renderer.setState(model.state, force: true) }
    }

    /// Everything the renderer needs this frame.
    private func feedInputs(_ r: AvatarRenderer) {
        if let left = model.walkingLeft {
            r.lookX = left ? -0.9 : 0.9
            r.lookY = 0
        } else {
            let mouse = NSEvent.mouseLocation
            let centre = model.centre()
            r.lookX = tanh((mouse.x - centre.x) / 260)
            r.lookY = tanh((mouse.y - centre.y) / 200)
        }
        r.particleOverhang = 0
        r.room = model.room
        r.setMood(MachineVitals.shared.mood)
        r.setMouthOpen(0)
        r.bodyColor = nil
        r.setUpdateHint(false)
        r.setDancing(false)
        r.setVoiceSubState(.none)
    }
}

/// The app's avatar, standing on the desk pet's stage. It turns the desk pet's poses
/// (listen, think, walk, carry, bow, march, scold, close, emerge, retreat, stroll, watch,
/// wait, point, present) into the avatar's states and gestures.
///
/// Each pose maps to a state in docs/AVATAR.md, so the 3D character needs no clips of
/// its own for the desk.
final class DeskAvatarCharacter: CharacterView {
    private let model = DeskAvatarModel()

    /// The avatar draws its body at 0.3 of the view's width around the middle, so a
    /// view of 288 points gives a body of 173. Simon chose 160 over 80 and 120, then,
    /// after a day with it on his MacBook, asked for it bigger: "scale them up by 1.5"
    /// (12 Dec 2026), which was 240, and the same evening "its still too small scale him
    /// up 1.5 again", which was 360, and after that "reduce the size down a bit fo the
    /// cat by x 0.8", which is 288. Try another with a launch argument, which is not
    /// saved: `-deskSize 360`.
    static let side: CGFloat = {
        let asked = UserDefaults.standard.double(forKey: "deskSize")
        return asked >= 40 && asked <= 600 ? CGFloat(asked) : 288
    }()

    /// How far his 3D view reaches past his square on every side. His square is where
    /// he stands, what a click lands on and what his paw and his box are placed by; he is
    /// drawn the same size in it. But his clips reach past it (the arms spread wide as he
    /// lands, the stretch up as he springs into the notch, a shake on a hit, his smoke),
    /// and a view cuts off whatever goes past its edge: Simon saw "half his arms are cut
    /// off" (12 Dec 2026). Measured over every frame of every clip, the widest is 0.75 of
    /// half the square to a side and 0.98 to the top, so a fifth of the square on each side
    /// leaves room to spare.
    static let room: CGFloat = (side * 0.2).rounded()

    /// How fast he walks and marches, in points a second at 160 points, and how high the
    /// app hops him on top of the clip's own bounce (it grows and shrinks with him). Simon
    /// found the first pace (520 and 760 with a 7-point hop, about 11 hops a second) too
    /// fast and bouncy, then 160 and 288 with no hop too slow, then picked between the first
    /// and 320 and 460: about 80% of the first, and the bounce is in the walk clip, one per
    /// step. Try another with launch arguments, which are not saved: `-deskWalkSpeed 520
    /// -deskMarchSpeed 760 -deskHop 7` is the first, `-deskWalkSpeed 160 -deskMarchSpeed 288`
    /// the calm one.
    override var walkSpeed: CGFloat { Self.tuned("deskWalkSpeed", 420) * Self.side / 160 }
    override var marchSpeed: CGFloat { Self.tuned("deskMarchSpeed", 610) * Self.side / 160 }
    override var hopHeight: CGFloat { Self.tuned("deskHop", 0) * Self.side / 160 }

    private static func tuned(_ key: String, _ otherwise: CGFloat) -> CGFloat {
        guard UserDefaults.standard.object(forKey: key) != nil else { return otherwise }
        let asked = UserDefaults.standard.double(forKey: key)
        return asked.isFinite && asked >= 0 && asked <= 4000 ? CGFloat(asked) : otherwise
    }

    /// Where his right paw comes down in the cat's `close`, at its hit, measured from the
    /// model in the app's engine: 0.30 across and 0.35 up his view. He faces you as he bonks.
    override var slamSpot: NSPoint? { NSPoint(x: Self.side * 0.30, y: Self.side * 0.35) }

    override var size: CGSize { CGSize(width: Self.side, height: Self.side) }

    override var bodyRect: NSRect {
        let radius = size.width * 0.3
        return NSRect(x: size.width / 2 - radius, y: size.height / 2 - radius, width: radius * 2, height: radius * 2)
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        model.room = Self.room
        // Draws past his square by `room` on every side, and nothing here cuts it off.
        clipsToBounds = false
        let hosting = NSHostingView(rootView: DeskAvatarView(model: model))
        hosting.frame = bounds.insetBy(dx: -Self.room, dy: -Self.room)
        hosting.autoresizingMask = [.width, .height]
        addSubview(hosting)
        model.centre = { [weak self] in
            guard let self, let window = self.window else { return .zero }
            return window.convertPoint(toScreen: self.convert(NSPoint(x: self.bounds.midX, y: self.bounds.midY), to: nil))
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Clicks land on this view, not on the drawing inside it, so the right-click menu
    /// the stage gives him works.
    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func stageChanged(showing: Bool) {
        model.showing = showing
    }

    override var pose: Pose {
        didSet { apply(pose, after: oldValue) }
    }

    /// Between his paws, for the file he carries.
    override var hold: NSRect? {
        let renderer = model.box.renderer
        guard let native = renderer.makeNativeView(), native.window != nil, let spot = renderer.holdSpot() else { return nil }
        return native.convert(spot, to: self)
    }

    override var facesLeft: Bool {
        didSet { if pose == .walk || pose == .carry || pose == .march || pose == .stroll { model.walkingLeft = facesLeft } }
    }

    private func apply(_ pose: Pose, after old: Pose) {
        let renderer = model.box.renderer
        if old == .listen, pose != .listen { renderer.exitListening(hadCommand: pose == .think) }
        switch pose {
        case .idle:
            model.walkingLeft = nil
            model.state = .idle
        case .listen:
            model.walkingLeft = nil
            model.state = .idle
            renderer.enterListening()
        case .think:
            model.walkingLeft = nil
            model.state = .thinking
        case .walk:
            model.walkingLeft = facesLeft
            model.state = .walking
        case .carry:
            model.walkingLeft = facesLeft
            model.state = .carrying
        case .grab:
            model.state = .carrying
            renderer.squash()
        case .drop:
            renderer.blink()
        case .bow:
            model.walkingLeft = nil
            model.state = .finished
        case .march:
            model.walkingLeft = facesLeft
            model.state = .marching
        case .scold:
            model.walkingLeft = nil
            model.state = .scolding
        case .close:
            model.walkingLeft = nil
            model.state = .closing
        // Out of the notch and back into it: one-shots over him standing still. The stage
        // moves him; the clip is the squash and stretch (the app's own when there is no clip).
        // He drops in the mood of the visit (cross for a march), so the state stays as it is.
        case .emerge:
            model.walkingLeft = nil
            renderer.playClip("emerge")
        case .retreat:
            model.walkingLeft = nil
            model.state = .idle
            renderer.playClip("retreat")
        // The Dock went from under him: the little jump he does when he notices something,
        // which is the nearest he has to a surprised look. Then the stage drops him.
        case .startle:
            model.walkingLeft = nil
            renderer.playClip("notice")
        case .stroll:
            model.walkingLeft = facesLeft
            model.state = .strolling
        case .watch:
            model.walkingLeft = nil
            model.state = .watching
        case .wait:
            model.walkingLeft = nil
            model.state = .waiting
        case .suspect:
            model.walkingLeft = nil
            model.state = .suspicious
        case .point:
            model.walkingLeft = nil
            model.state = .watching
            renderer.playClip("point")
        case .present:
            model.walkingLeft = nil
            model.state = .idle
            renderer.playClip("present")
        }
    }
}
