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
                Canvas { context, size in
                    _ = frame
                    feedInputs(renderer)
                    MochiFrameClock.advance(renderer)
                    if native == nil { renderer.draw(context: context, size: size) }
                }
                if let native { AvatarNativeView(view: native).allowsHitTesting(false) }
                // The anger marks by his head while he is cross.
                AngerMarksLayer(count: model.showing ? marks.marks.count(for: model.state) : 0)
            }
        }
        .onChange(of: registry.generation) { _, _ in
            model.box.sync()
            model.box.renderer.setState(model.state, force: true)
            model.objectWillChange.send()
        }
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
    /// view of 80 points gives a body of 48, the size the walk was tuned for.
    override var size: CGSize { CGSize(width: 80, height: 80) }

    override var bodyRect: NSRect {
        let radius = size.width * 0.3
        return NSRect(x: size.width / 2 - radius, y: size.height / 2 - radius, width: radius * 2, height: radius * 2)
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        let hosting = NSHostingView(rootView: DeskAvatarView(model: model))
        hosting.frame = bounds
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
        case .stroll:
            model.walkingLeft = facesLeft
            model.state = .strolling
        case .watch:
            model.walkingLeft = nil
            model.state = .watching
        case .wait:
            model.walkingLeft = nil
            model.state = .waiting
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
