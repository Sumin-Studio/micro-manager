import AppKit
import AvatarKit
import Combine
import SceneKit
import SwiftUI

/// The 3D renderer: a SceneKit view showing the model made in Blender.
///
/// The model and its clips are read by AvatarKit (the `avatar/` package, tested on its own).
/// This file only says which clip goes with which state, and adds the app's own stand-in
/// motion (a hop, a shake, a squash) for whatever the model has no clip for. Without a
/// model it shows a lit sphere that still reacts to every state.
///
/// Model lookup order: the file picked on the Avatar page (`avatarModelPath`), then the
/// model built into the app (`cat.usdz`, or `avatar.usdz`), then the sphere.
/// See docs/AVATAR.md.
@MainActor
final class SceneAvatar: AvatarRendererBase, AvatarRenderer {
    let kind: AvatarKind = .scene
    static let modelPathKey = "avatarModelPath"

    /// The numbers set by eye in the Studio: how big he is, how far he turns, how far his
    /// eyes go. Without a model they are the plain ones, which match the placeholder.
    private var tuning: Tuning { model?.tuning ?? Tuning() }
    private var tuningSink: AnyCancellable?

    private var state: BotState = .idle
    private(set) var morph: CGFloat = 0
    private var listening = false

    // The scene: root takes the app's own motion, leaner leans him toward the pointer,
    // turner faces him left and right.
    private let stage = Stage()
    private let root = SCNNode()
    private let leaner = SCNNode()
    private let turner = SCNNode()
    private var model: AvatarModel?
    private var built = false
    private var fallbackMaterial: SCNMaterial?
    private var sphereEyes: [SCNNode] = []
    private var dizzySpinning = false
    private var morphScale: SCNVector3 { SCNVector3(1 + 0.12 * morph, 1 - 0.18 * morph, 1 + 0.12 * morph) }

    // What was last sent to the scene, so a frame with nothing new costs nothing.
    private var framed: (size: CGSize, overhang: CGFloat, room: CGFloat) = (.zero, -1, -1)
    private var looked: (yaw: Float, pitch: Float) = (9, 9)
    private var headed: (yaw: Float, pitch: Float) = (9, 9)
    private var leaned: (across: CGFloat, up: CGFloat) = (9, 9)
    private var turned: CGFloat = 0
    private var nextBlink = CACurrentMediaTime() + 3
    /// When he was last poked, so that the thump that answers it can be told apart.
    private var slapped = 0.0

    /// How long after a clip starts its first big hit lands, for the model in use. The
    /// manager waits this long to shut a tab, so the tab goes as his arms come down.
    private(set) static var lands: [String: Double] = [:]
    /// How long each clip of the model in use plays for, at its speed.
    private(set) static var lengths: [String: Double] = [:]

    private lazy var view: SCNView = {
        let v = SCNView(frame: .zero)
        v.backgroundColor = .clear
        v.allowsCameraControl = false
        v.antialiasingMode = .multisampling4X
        v.autoenablesDefaultLighting = false
        v.preferredFramesPerSecond = 60
        put(showing, on: v)
        return v
    }()

    /// Whether anybody can see this copy of him. A SceneKit view goes on drawing 60 times
    /// a second whether or not it is on screen. With one copy in the notch and one on the
    /// desk, both always drawing, he cost a fifth of a processor core just standing there.
    /// So a copy that is not shown is stopped, and in his office nothing of him is drawn.
    private var showing = true

    func setShowing(_ on: Bool) {
        guard on != showing else { return }
        showing = on
        guard built else { return }
        // On the next turn, not now: this is called from inside SwiftUI's own update (the
        // host's onChange), and that is no place to swap a scene. Whatever was asked for
        // last by then is what happens.
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.put(self.showing, on: self.view)
            }
        }
    }

    /// Starts or stops a view. Stopping it means taking the scene off it. Nothing less
    /// works: a view told to stop playing, even with its scene paused, draws every frame
    /// for as long as the scene has a particle system in it, and his smoke is one (measured
    /// with the real cat, off screen: 181 frames in 3 seconds stopped, none with the scene
    /// off). And an empty view left playing still costs, so it is stopped as well. The
    /// scene goes back on in one frame, with his clip where it would have been.
    private func put(_ on: Bool, on view: SCNView) {
        guard on != (view.scene != nil) else { return }
        view.scene = on ? stage.scene : nil
        if on { view.pointOfView = stage.camera }
        view.isPlaying = on
        view.rendersContinuously = on
    }

    // MARK: Scene

    static func modelURL() -> URL? {
        if let path = UserDefaults.standard.string(forKey: modelPathKey), !path.isEmpty,
           FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return builtInModelURL()
    }

    /// The model built into the app: the cat. `avatar.usdz` is the older name for it.
    static func builtInModelURL() -> URL? {
        Bundle.main.url(forResource: "cat", withExtension: "usdz")
            ?? Bundle.main.url(forResource: "avatar", withExtension: "usdz")
    }

    /// Reads a model the way every part of the app must. A model somebody else made has
    /// no clip list next to it, so it plays the built-in model's clips on its own bones,
    /// matched by name (AvatarKit's Borrow). A nil tuning is read from next to the model.
    static func read(_ url: URL, exact: Bool = false, tuning: Tuning? = nil) throws -> AvatarModel {
        let lender = builtInModelURL()
        return try AvatarModel(contentsOf: url, exact: exact, tuning: tuning,
                               borrowing: lender, lenderTuning: lender.map { Self.tuning(for: $0) })
    }

    /// Where a model's tuning is kept: next to a model you picked. The built-in model's
    /// is in Application Support, because the app itself is not to be written into.
    static func tuningURL(for model: URL) -> URL {
        let beside = Tuning.url(beside: model)
        guard model.path.hasPrefix(Bundle.main.bundlePath) else { return beside }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("NotchBuddy", isDirectory: true).appendingPathComponent(beside.lastPathComponent)
    }

    /// The tuning in use for a model. A built-in model you have not tuned yet has the
    /// numbers it was built with.
    static func tuning(for model: URL) -> Tuning {
        let kept = tuningURL(for: model)
        return FileManager.default.fileExists(atPath: kept.path) ? Tuning.read(at: kept) : Tuning.read(beside: model)
    }

    /// The model is only read when somebody shows the 3D view. The small copies of him
    /// (agent pills, the share image) draw a disc and never need it.
    private func buildIfNeeded() {
        guard !built else { return }
        built = true
        root.name = "avatar"
        stage.scene.rootNode.addChildNode(root)
        root.addChildNode(leaner)
        leaner.addChildNode(turner)

        if let url = Self.modelURL() {
            do {
                let read = try Self.read(url, tuning: Self.tuning(for: url))
                model = read
                turner.addChildNode(read.node)
                stage.light(read.tuning)
                pace(read.tuning)
                read.onMark = { [weak self] clip, kind in self?.landed(clip, kind) }
                var lands: [String: Double] = [:]
                var lengths: [String: Double] = [:]
                for clip in read.clipNames {
                    if let hit = read.marks(of: clip).first(where: { $0.kind == "hit" }) {
                        lands[clip] = hit.at / read.tuning.speed(of: clip)
                    }
                    if let length = read.length(of: clip) { lengths[clip] = length / read.tuning.speed(of: clip) }
                }
                Self.lands = lands
                Self.lengths = lengths
                // A change in the Studio, or to the tuning file, shows at once.
                tuningSink = AvatarRegistry.shared.tunings.sink { [weak self] new in
                    MainActor.assumeIsolated { self?.retune(new) }
                }
                var words = "\(url.lastPathComponent), \(read.coverage.found) of \(read.coverage.wanted) clips"
                if let borrowed = read.borrowed {
                    words += borrowed.noBones ? ", borrowed from \(borrowed.from), no bones so he moves in one piece"
                        : ", borrowed from \(borrowed.from), \(borrowed.match.found.count) of \(Part.allCases.count) parts matched"
                }
                Self.log(words)
            } catch {
                // The Avatar page says why in full. Here the sphere stands in.
                Self.log("\(url.lastPathComponent) could not be used: \(error.localizedDescription)")
            }
        }
        if model == nil { buildFallbackSphere() }
        enter(state)
    }

    private func retune(_ new: Tuning) {
        model?.apply(new)
        stage.light(new)
        pace(new)
        // Sized, placed, looking and leaning again on the next frame.
        framed = (.zero, -1, -1)
        looked = (9, 9)
        headed = (9, 9)
        leaned = (9, 9)
    }

    /// How often he is drawn: as smooth as the screen, or stepped like hand-drawn animation.
    private func pace(_ tuning: Tuning) {
        view.preferredFramesPerSecond = tuning.frames >= 4 ? Int(tuning.frames) : 60
    }

    // MARK: When something lands

    /// A mark in the clip that is playing: he freezes for a moment, flashes white and
    /// shakes, and the rest of the app is told (the manager's burst lands on it).
    private func landed(_ clip: String, _ kind: String) {
        let share = kind == "hit" ? 1 : kind == "tap" ? tuning.tapShare : 0
        if share > 0, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let stop = tuning.hitStop * share
            model?.freeze(for: stop)
            model?.flash(tuning.hitFlash * share, for: max(stop, 1.0 / 24))
            jolt(tuning.hitShake * share)
        }
        let poked = clip == "annoyed" && CACurrentMediaTime() - slapped < 2
        Self.log("a \(kind) landed in \(clip)")
        NotificationCenter.default.post(name: .avatarHit, object: nil,
                                        userInfo: ["clip": clip, "kind": kind, "slap": poked])
    }

    /// A short hard shake, down first, a new place every 24th of a second, dying away.
    /// Only moves, no blocks: SceneKit runs actions on its own thread.
    private func jolt(_ amount: Double) {
        guard amount > 0 else { return }
        let far = CGFloat(amount) * 0.1
        let places: [(CGFloat, CGFloat)] = [(0.15, -1), (-0.5, 0.7), (0.4, -0.45), (-0.25, 0.28), (0.12, -0.14), (0, 0)]
        var steps: [SCNAction] = []
        for (across, up) in places {
            steps.append(.move(to: SCNVector3(across * far, up * far, 0), duration: 0.001))
            steps.append(.wait(duration: 1.0 / 24))
        }
        leaner.runAction(.sequence(steps), forKey: "jolt")
    }

    /// One line in the log each time a model is read, so a practice run can tell.
    private static func log(_ words: String) {
        FileHandle.standardOutput.write(Data("avatar: \(words)\n".utf8))
    }

    private func buildFallbackSphere() {
        let sphere = SCNSphere(radius: 0.5)
        sphere.segmentCount = 48
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = NSColor(cgColor: PlaceholderAvatar.amber)
        m.roughness.contents = 0.45
        m.metalness.contents = 0.05
        sphere.materials = [m]
        fallbackMaterial = m
        let body = SCNNode(geometry: sphere)
        turner.addChildNode(body)
        // Two dark eyes so the look direction reads.
        func eye(_ x: CGFloat) -> SCNNode {
            let g = SCNSphere(radius: 0.08)
            let em = SCNMaterial(); em.diffuse.contents = NSColor(white: 0.07, alpha: 1)
            g.materials = [em]
            let n = SCNNode(geometry: g)
            n.position = SCNVector3(x, 0.12, 0.44)
            return n
        }
        sphereEyes = [eye(-0.17), eye(0.17)]
        sphereEyes.forEach(body.addChildNode)
    }

    // MARK: Clips

    /// The clip that goes with each state. docs/AVATAR.md and AvatarKit's ClipList have the same names.
    static func clipName(for s: BotState) -> String {
        switch s {
        case .idle: return "idle"
        case .sleeping: return "sleep"
        case .working, .searching: return "work"
        case .thinking: return "think"
        case .approval, .question, .ratelimit: return "alert"
        case .error: return "error"
        case .finished: return "celebrate"
        case .dizzy: return "dizzy"
        case .walking: return "walk"
        case .carrying: return "carry"
        case .watching: return "watch"
        case .suspicious: return "suspicious"
        case .scolding: return "scold"
        case .marching: return "march"
        case .closing: return "close"
        case .strolling: return "stroll"
        case .waiting: return "wait"
        }
    }

    /// True when the model has a clip of exactly this name (not one standing in for it).
    private func has(_ clip: String) -> Bool { model?.clipNames.contains(clip) ?? false }

    /// Plays the model's own clip once. When it has none, the app's stand-in motion plays.
    private func once(_ clip: String, otherwise standIn: () -> Void) {
        if model?.playOnce(clip) != true { standIn() }
    }

    private func tint(for s: BotState) -> CGColor {
        switch s {
        case .working, .searching, .carrying: return PlaceholderAvatar.working
        case .thinking, .dizzy:    return PlaceholderAvatar.thinking
        case .approval, .question, .error, .ratelimit: return PlaceholderAvatar.alert
        case .scolding, .marching, .closing: return PlaceholderAvatar.alert
        case .suspicious, .waiting: return PlaceholderAvatar.suspicious
        case .finished:            return PlaceholderAvatar.happy
        default:                   return listening ? PlaceholderAvatar.listen : PlaceholderAvatar.amber
        }
    }

    private func applyTint() {
        guard let m = fallbackMaterial else { return }
        SCNTransaction.begin(); SCNTransaction.animationDuration = 0.35
        m.diffuse.contents = NSColor(cgColor: (state.keepsOwnColour ? nil : bodyColor) ?? tint(for: state))
        SCNTransaction.commit()
    }

    // MARK: Inputs

    func setState(_ s: BotState, force: Bool) {
        guard force || s != state else { return }
        state = s
        guard built else { return }
        enter(s)
    }

    private func enter(_ s: BotState) {
        let clip = Self.clipName(for: s)
        model?.play(clip)
        applyTint()
        // The app's own motion stands in only where the model has no clip of its own.
        guard !has(clip) else { return }
        switch s {
        case .finished: hop(0.35)
        case .approval, .question: hop(0.2); shake()
        case .error, .scolding, .marching: shake()
        case .closing: squash(sx: 1.2, sy: 0.75)
        case .dizzy:
            dizzySpinning = true
            root.runAction(.sequence([.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 1.2), .run { [weak self] _ in Task { @MainActor in self?.dizzySpinning = false } }]), forKey: "dizzy")
        default: break
        }
    }

    func animateMorph(to target: CGFloat, duration: CGFloat) {
        morph = target
        SCNTransaction.begin(); SCNTransaction.animationDuration = Double(duration) / 1000
        // A box-ish squash: wider, shorter. A model's "box" clip plays on top as he turns.
        root.scale = morphScale
        SCNTransaction.commit()
        if target > 0.5 { model?.playOnce("box") }
    }
    override func resetMorph() { animateMorph(to: 0, duration: 200) }
    func triggerEmote(_ emote: BotEmote, duration: Double, silent: Bool) {
        switch emote {
        case .happy, .proud, .love: once("happy") { hop(0.25) }
        case .surprised: once("surprised") { squash(sx: 0.92, sy: 1.12) }
        case .annoyed: once("annoyed") { shake() }
        case .listening:
            once("listening") {
                root.runAction(.sequence([.rotateTo(x: 0.08, y: 0, z: 0, duration: 0.2), .wait(duration: 0.6), .rotateTo(x: 0, y: 0, z: 0, duration: 0.3)]), forKey: "lean")
            }
        case .yawn, .wink: break
        }
    }
    func gulp() { once("gulp") { squash(sx: 1.14, sy: 0.82) } }
    /// One of the model's one-shot clips by name. "notice" is the start he gives when he
    /// catches you: without a clip for it he jumps a little. Without "emerge" he is thin as he
    /// drops out of the notch and flat as he lands; without "retreat" he crouches, then
    /// stretches up as he springs.
    override func playClip(_ name: String) {
        once(name) {
            switch name {
            case "notice":
                hop(0.18); squash(sx: 0.9, sy: 1.14)
            case "emerge":
                squash(sx: 0.82, sy: 1.22)
                later(Self.standInFall) { $0.squash(sx: 1.3, sy: 0.72) }
            case "retreat":
                squash(sx: 1.24, sy: 0.78)
                later(Self.standInCrouch) { $0.squash(sx: 0.8, sy: 1.28) }
            default:
                break
            }
        }
    }

    /// The drop out of the notch and the crouch before he springs back up, for a model
    /// with no `emerge` or `retreat` clip (and so no mark to time them by).
    static let standInFall = 0.45
    static let standInCrouch = 0.3

    /// How long he falls, and how long he crouches, for the model in use: to the hit mark in
    /// its clip, or the stand-in's time.
    static var fall: Double { AvatarRegistry.shared.kind == .scene ? lands["emerge"] ?? standInFall : standInFall }
    static var crouch: Double { AvatarRegistry.shared.kind == .scene ? lands["retreat"] ?? standInCrouch : standInCrouch }

    /// The model in use has a hit mark in this clip, so a moment can wait for it.
    static func marks(_ clip: String) -> Bool { AvatarRegistry.shared.kind == .scene && lands[clip] != nil }

    /// After he lands, the rest of his `emerge` clip: he gets his balance back before he goes on.
    static var settle: Double { rest(of: "emerge", after: fall) ?? 0.22 }
    /// After he takes off, the rest of his `retreat` clip: he is gone into the notch as it ends.
    static var rise: Double { rest(of: "retreat", after: crouch) ?? 0.32 }

    private static func rest(of clip: String, after mark: Double) -> Double? {
        guard AvatarRegistry.shared.kind == .scene, lands[clip] != nil, let length = lengths[clip] else { return nil }
        return max(0.1, length - mark)
    }

    private func later(_ seconds: Double, _ work: @escaping @MainActor (SceneAvatar) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            MainActor.assumeIsolated { if let self { work(self) } }
        }
    }
    override func blink() { model?.playOnce("blink") }
    override func squash() { squash(sx: 1.1, sy: 0.9) }
    override func slap() {
        slapped = CACurrentMediaTime()
        once("annoyed") { shake() }
    }
    override func greet() { once("greet") { hop(0.4) } }
    override func enterListening() { listening = true; applyTint() }
    override func exitListening(hadCommand: Bool) { listening = false; applyTint(); if hadCommand { hop(0.2) } }
    override func enterVoiceCompact() { enterListening() }
    override func exitVoiceCompact() { exitListening(hadCommand: false) }

    // Absolute moves, always ending at the rest position: a second gesture mid-flight never leaves the model offset.
    private func hop(_ amount: CGFloat) {
        root.removeAction(forKey: "shake")
        let up = SCNAction.move(to: SCNVector3(0, amount, 0), duration: 0.16); up.timingMode = .easeOut
        let down = SCNAction.move(to: SCNVector3(0, 0, 0), duration: 0.28); down.timingMode = .easeIn
        root.runAction(.sequence([up, down]), forKey: "hop")
    }
    private func shake() {
        root.removeAction(forKey: "hop")
        var steps: [SCNAction] = []
        for _ in 0..<3 {
            steps += [.move(to: SCNVector3(0.06, 0, 0), duration: 0.05), .move(to: SCNVector3(-0.06, 0, 0), duration: 0.08)]
        }
        steps.append(.move(to: SCNVector3(0, 0, 0), duration: 0.05))
        root.runAction(.sequence(steps), forKey: "shake")
    }
    private func squash(sx: CGFloat, sy: CGFloat) {
        let base = morphScale
        root.removeAction(forKey: "squash")
        let squashed = SCNVector3(CGFloat(base.x) * sx, CGFloat(base.y) * sy, CGFloat(base.z))
        let go = SCNAction.customAction(duration: 0.08) { node, t in node.scale = SCNVector3(
            CGFloat(base.x) + (CGFloat(squashed.x) - CGFloat(base.x)) * t / 0.08,
            CGFloat(base.y) + (CGFloat(squashed.y) - CGFloat(base.y)) * t / 0.08, CGFloat(base.z)) }
        let back = SCNAction.customAction(duration: 0.3) { node, t in let u = 1 - pow(1 - t / 0.3, 3); node.scale = SCNVector3(
            CGFloat(squashed.x) + (CGFloat(base.x) - CGFloat(squashed.x)) * u,
            CGFloat(squashed.y) + (CGFloat(base.y) - CGFloat(squashed.y)) * u, CGFloat(base.z)) }
        root.runAction(.sequence([go, back]), forKey: "squash")
    }

    // MARK: Step

    func update(dt: Double) {
        guard built else { return }
        frameCamera()

        // On duty his eyes sweep from side to side on their own, as the placeholder's do.
        let sweep = state == .watching
            ? CGFloat(sin(CACurrentMediaTime() * 2 * .pi / tuning.sweepTime) * tuning.sweep) : 0
        let lookAcross = max(-1, min(1, lookX + sweep))
        let yaw = Float(lookAcross) * Float(tuning.lookAcross * .pi / 180)
        let pitch = -Float(lookY) * Float(tuning.lookUp * .pi / 180)
        if abs(yaw - looked.yaw) > 0.002 || abs(pitch - looked.pitch) > 0.002 {
            looked = (yaw, pitch)
            model?.look(yaw: yaw, pitch: pitch)
            for eye in sphereEyes { eye.eulerAngles = SCNVector3(CGFloat(pitch), CGFloat(yaw), 0) }
        }

        // His head turns the same way, on top of the clip, as far as the tuning says.
        let headYaw = Float(lookAcross) * Float(tuning.headAcross * .pi / 180)
        let headPitch = -Float(lookY) * Float(tuning.headUp * .pi / 180)
        if abs(headYaw - headed.yaw) > 0.002 || abs(headPitch - headed.pitch) > 0.002 {
            headed = (headYaw, headPitch)
            model?.turnHead(yaw: headYaw, pitch: headPitch)
        }

        // And the whole of him leans that way.
        let lean = (across: lookAcross * CGFloat(tuning.leanAcross * .pi / 180), up: -lookY * CGFloat(tuning.leanUp * .pi / 180))
        if model != nil, abs(lean.across - leaned.across) > 0.002 || abs(lean.up - leaned.up) > 0.002 {
            leaned = lean
            leaner.eulerAngles = SCNVector3(lean.up, lean.across, 0)
        }

        // Walking, he faces where he is going. Otherwise he faces you.
        let going = state == .walking || state == .carrying || state == .marching
        let turn = CGFloat(tuning.turn * .pi / 180)
        let target: CGFloat = going ? (lookX < 0 ? -turn : turn) : 0
        if abs(target - turned) > 0.001 {
            turned += (target - turned) * CGFloat(tuning.turnQuick)
            turner.eulerAngles = SCNVector3(0, turned, 0)
        }

        // The sphere has no bones to lean with: the whole of it leans toward the pointer.
        if model == nil && !dizzySpinning && root.action(forKey: "lean") == nil {
            root.eulerAngles = SCNVector3(CGFloat(pitch) * 0.25, CGFloat(yaw) * 0.5, 0)
        }

        // A blink now and then. Not asleep, and not while he is staring at you.
        let now = CACurrentMediaTime()
        if now > nextBlink {
            // Never quite regular: between about six tenths and one and four tenths of the time set.
            nextBlink = now + tuning.blinkEvery * Double.random(in: 0.59...1.41)
            if tuning.blinks && state != .sleeping && state != .watching && state != .suspicious { model?.playOnce("blink") }
        }
    }

    /// The island's view is taller than what shows of it (room above for the hearts), so
    /// he sits lower than its middle, where the placeholder's body is.
    ///
    /// With `room` the view is bigger than his square by that much on every side. He is
    /// framed by the square, so he is the same size and in the same place, and whatever
    /// reaches past the square is drawn in the room round it instead of being cut off.
    private func frameCamera() {
        let size = view.bounds.size
        guard size != framed.size || particleOverhang != framed.overhang || room != framed.room else { return }
        framed = (size, particleOverhang, room)
        let square = max(1, size.width - 2 * room)
        // Lifting him moves the camera down by that much of his own size.
        let share = CGFloat(tuning.size)
        stage.frame(viewSize: size, share: share * square / size.width,
                    lower: particleOverhang / 2 + square * 0.018 - CGFloat(tuning.lift) * square * share)
    }

    /// Hosts overlay the native view and skip this; a plain canvas (the hub scene, the share
    /// image) gets the same tinted disc as the still.
    func draw(context: GraphicsContext, size: CGSize) {
        var ctx = context
        var pose = AvatarPose(x: size.width / 2, y: bodyCenter(size: size).y, radius: size.width * 0.3)
        pose.state = state
        drawStill(context: &ctx, pose: pose)
    }
    func drawStill(context: inout GraphicsContext, pose: AvatarPose) {
        // The drop sequence canvas cannot host SceneKit: a tinted disc stands in.
        let R = pose.radius
        var ctx = context
        ctx.translateBy(x: pose.x, y: pose.y + pose.hop)
        ctx.scaleBy(x: pose.scaleX, y: pose.scaleY)
        ctx.fill(Path(ellipseIn: CGRect(x: -R, y: -R, width: 2 * R, height: 2 * R)),
                 with: .color(Color(cgColor: tint(for: pose.state))))
    }
    override func makeNativeView() -> NSView? {
        buildIfNeeded()
        return view
    }

    /// His paws, found once per model: the middle of each paw (the bones as the model
    /// names them). A model without them holds nothing.
    private var paws: (model: ObjectIdentifier, left: SCNNode, right: SCNNode)?

    func holdSpot() -> CGRect? {
        guard let model, view.bounds.width > 1 else { return nil }
        if paws?.model != ObjectIdentifier(model) {
            guard let left = model.bone("LeftHandMiddle2"), let right = model.bone("RightHandMiddle2") else { return nil }
            paws = (ObjectIdentifier(model), left, right)
        }
        guard let paws else { return nil }
        let a = paws.left.presentation.worldPosition, b = paws.right.presentation.worldPosition
        let seenA = view.projectPoint(a), seenB = view.projectPoint(b)
        // How far apart they are when he faces you: the gap in the scene, laid across the screen.
        let middle = SCNVector3((a.x + b.x) / 2, (a.y + b.y) / 2, (a.z + b.z) / 2)
        let gap = CGFloat(simd_distance(simd_float3(a), simd_float3(b)))
        let across = view.projectPoint(SCNVector3(middle.x + gap, middle.y, middle.z))
        let seenMiddle = view.projectPoint(middle)
        let facing = abs(across.x - seenMiddle.x)
        let wide = abs(seenA.x - seenB.x)
        return CGRect(x: seenMiddle.x - wide / 2, y: (seenA.y + seenB.y) / 2 - facing / 2, width: wide, height: facing)
    }
}
