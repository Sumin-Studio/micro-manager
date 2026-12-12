import AppKit
import AvatarKit
import Combine
import SwiftUI

// MARK: - Notch Pet avatar boundary
//
// Everything that draws the character goes through `AvatarRenderer`. The island, the desktop
// companion, the pills, the upload sequence and the share image never touch `BotEngine`
// directly: they get a renderer from `AvatarRegistry` and feed it the inputs below.
//
// Renderers:
//   .legacyMochi  — upstream Coucou's Mochi (BotEngine), kept for reference, off by default.
//   .placeholder  — Notch Pet's stand-in, drawn in code. See PlaceholderAvatar.swift.
//   .scene        — a 3D model (USDZ) through SceneKit. See SceneAvatar.swift.
//
// States, emotes and gestures are documented in docs/AVATAR.md.

enum AvatarKind: String, CaseIterable, Identifiable {
    case legacyMochi, placeholder, scene
    var id: String { rawValue }
    var title: String {
        switch self {
        case .legacyMochi: return "Mochi (upstream, reference only)"
        case .placeholder: return "Placeholder"
        case .scene:       return "3D model"
        }
    }
}

/// A still pose, for canvases that draw the character inside their own timeline
/// (the drop sequence, the greeting). All lengths are in points; `radius` is the body's R.
struct AvatarPose {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var radius: CGFloat = 30
    /// 0 = the creature, 1 = the box it turns into to swallow a file.
    var morph: CGFloat = 0
    /// Mouth opening as a fraction of R (0 closed, ~0.5 wide open).
    var mouth: CGFloat = 0
    var eye: EyeShape = .pill
    var lookX: CGFloat = 0
    var lookY: CGFloat = 0
    var scaleX: CGFloat = 1
    var scaleY: CGFloat = 1
    var tilt: CGFloat = 0
    var hop: CGFloat = 0
    var state: BotState = .idle
}

@MainActor
protocol AvatarRenderer: AnyObject {
    var kind: AvatarKind { get }

    // Configuration
    var isMini: Bool { get set }
    var bodyColor: CGColor? { get set }
    var particleOverhang: CGFloat { get set }
    /// Points of extra view on every side of his square, so an arm, an ear or a puff of
    /// smoke that goes past it is still drawn. He stays the size the square makes him.
    /// Only the 3D view uses it: the 2D ones draw in the square itself.
    var room: CGFloat { get set }
    /// Outfits and the wardrobe only make sense for Mochi.
    var supportsOutfits: Bool { get }

    // Continuous inputs, set every frame by the host
    var lookX: CGFloat { get set }
    var lookY: CGFloat { get set }
    /// Current morph (0 creature … 1 box), read by the host to decide on the mouth.
    var morph: CGFloat { get }
    func setMouthOpen(_ fraction: CGFloat)
    func animateMorph(to target: CGFloat, duration: CGFloat)
    func resetMorph()
    func setDancing(_ on: Bool)
    func setMood(_ mood: MochiMood)
    func setOutfit(_ outfit: Outfit, animated: Bool)
    func setUpdateHint(_ on: Bool)
    func setListening(level: CGFloat, hasWords: Bool)
    func setVoiceSubState(_ sub: BotVoiceSubState)
    func setEyeScaleTarget(_ v: CGFloat)

    // State machine
    func setState(_ state: BotState, force: Bool)
    func setPermanentEmote(_ emote: BotEmote?)
    func setPermanentEye(_ eye: EyeShape?)

    // One-shot gestures
    func triggerEmote(_ emote: BotEmote, duration: Double, silent: Bool)
    func blink()
    func squash()
    func gulp()
    func slap()
    func greet()
    /// One of the 3D model's one-shot clips, by its name in docs/AVATAR.md.
    func playClip(_ name: String)
    func interruptGreet()
    func doRoll(duration: CGFloat, turns: CGFloat)
    func enterListening()
    func exitListening(hadCommand: Bool)
    func enterVoiceCompact()
    func exitVoiceCompact()

    // Stepping and drawing
    func update(dt: Double)
    /// The whole character for a frame: body, accessories, particles.
    func draw(context: GraphicsContext, size: CGSize)
    func bodyCenter(size: CGSize) -> CGPoint
    /// One still pose inside another canvas (drop sequence, greeting).
    func drawStill(context: inout GraphicsContext, pose: AvatarPose)
    /// A renderer that is not a Canvas (SceneKit) returns the view to overlay; the host
    /// still calls `update` every frame so inputs reach it. Called on every body pass:
    /// it must return the same cached view, never a new one.
    func makeNativeView() -> NSView?
    /// Whether anybody can see this copy of him right now. A renderer with a view of its own
    /// (SceneKit) stops drawing while nobody can: the host says so each time it changes.
    func setShowing(_ on: Bool)
    /// Where his paws are, in the native view's own points (y up): the space between them,
    /// as wide as it looks now and as tall as the gap is when he faces you. The desk puts
    /// a file he carries there. nil: no native view, or a model without paws.
    func holdSpot() -> CGRect?
}

// Defaults so a renderer only implements what it animates.
extension AvatarRenderer {
    func setState(_ state: BotState) { setState(state, force: false) }
    func triggerEmote(_ emote: BotEmote) { triggerEmote(emote, duration: 1.8, silent: false) }
    func triggerEmote(_ emote: BotEmote, duration: Double) { triggerEmote(emote, duration: duration, silent: false) }
    func triggerEmote(_ emote: BotEmote, silent: Bool) { triggerEmote(emote, duration: 1.8, silent: silent) }
    func setOutfit(_ outfit: Outfit) { setOutfit(outfit, animated: true) }
    func holdSpot() -> CGRect? { nil }
    func setShowing(_ on: Bool) {}
}

/// No-op defaults for inputs a renderer may not care about.
@MainActor
class AvatarRendererBase {
    init() {}
    var isMini: Bool = false
    var bodyColor: CGColor? = nil
    var particleOverhang: CGFloat = 0
    var room: CGFloat = 0
    var lookX: CGFloat = 0
    var lookY: CGFloat = 0
    var supportsOutfits: Bool { false }
    func setMouthOpen(_ fraction: CGFloat) {}
    func resetMorph() {}
    func setDancing(_ on: Bool) {}
    func setMood(_ mood: MochiMood) {}
    func setOutfit(_ outfit: Outfit, animated: Bool) {}
    func setUpdateHint(_ on: Bool) {}
    func setListening(level: CGFloat, hasWords: Bool) {}
    func setVoiceSubState(_ sub: BotVoiceSubState) {}
    func setEyeScaleTarget(_ v: CGFloat) {}
    func setPermanentEmote(_ emote: BotEmote?) {}
    func setPermanentEye(_ eye: EyeShape?) {}
    func blink() {}
    func squash() {}
    func slap() {}
    func greet() {}
    func playClip(_ name: String) {}
    func interruptGreet() {}
    func doRoll(duration: CGFloat, turns: CGFloat) {}
    func enterListening() {}
    func exitListening(hadCommand: Bool) {}
    func enterVoiceCompact() {}
    func exitVoiceCompact() {}
    func makeNativeView() -> NSView? { nil }
    func bodyCenter(size: CGSize) -> CGPoint {
        CGPoint(x: size.width / 2, y: (size.height - particleOverhang) / 2 + particleOverhang)
    }
}

// MARK: - Registry

/// Which avatar is on screen, and a factory for renderers. The choice persists in
/// UserDefaults (`avatarKind`) and can be switched live from Settings.
@MainActor
final class AvatarRegistry: ObservableObject {
    static let shared = AvatarRegistry()

    static let defaultsKey = "avatarKind"

    @Published var kind: AvatarKind {
        didSet {
            UserDefaults.standard.set(kind.rawValue, forKey: Self.defaultsKey)
            stillCache = nil
            generation += 1
            watch?.caughtUp()
        }
    }
    /// Bumped on every change so hosts rebuild their renderer.
    @Published private(set) var generation: Int = 0

    private var watch: ModelWatch?

    /// New numbers for the 3D model (see AvatarKit's Tuning). Every 3D copy of him takes
    /// them up at once, without reading the model again.
    let tunings = PassthroughSubject<Tuning, Never>()

    /// The Studio changed a number, or the tuning file was written by hand.
    func tuned(_ tuning: Tuning) {
        tunings.send(tuning)
        watch?.caughtUp()
    }

    private init() {
        let raw = UserDefaults.standard.string(forKey: Self.defaultsKey) ?? ""
        // A new user gets the 3D cat built into the app. A choice made before stays.
        kind = AvatarKind(rawValue: raw) ?? .scene
        watch = ModelWatch { [weak self] in self?.reload() }
    }

    /// Every renderer is built again, so a model that has changed on disk is read again.
    /// Nothing is saved.
    func reload() {
        stillCache = nil
        generation += 1
        watch?.caughtUp()
    }

    var supportsOutfits: Bool { kind == .legacyMochi }
    /// The launch greeting is a Mochi-specific canvas; other avatars greet with a gesture.
    var usesGreetingCanvas: Bool { kind == .legacyMochi }
    /// The drop sequence draws Mochi's own box; other avatars draw themselves through drawStill.
    var usesUploadCanvasBody: Bool { kind == .legacyMochi }

    func make(mini: Bool = false) -> AvatarRenderer {
        let r: AvatarRenderer
        switch kind {
        case .legacyMochi: r = LegacyMochiAvatar()
        case .placeholder: r = PlaceholderAvatar()
        case .scene:       r = SceneAvatar()
        }
        r.isMini = mini
        return r
    }

    private var stillCache: AvatarRenderer? = nil
    /// A renderer kept only for `drawStill` calls from other canvases.
    var still: AvatarRenderer {
        if let s = stillCache { return s }
        let s = make()
        stillCache = s
        return s
    }
}
