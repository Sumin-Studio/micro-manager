import AppKit
import SceneKit
import SwiftUI

/// The 3D renderer: a SceneKit view showing a USDZ model whose animation clips are named after
/// the avatar states (see docs/AVATAR.md). Without a model it shows a lit sphere that still
/// reacts to every state, so the boundary can be exercised before Simon's avatar arrives.
///
/// Model lookup order: the file picked in Settings → Avatar (`avatarModelPath`), then
/// `NotchBuddy/Resources/avatar.usdz` in the bundle, then the fallback sphere.
@MainActor
final class SceneAvatar: AvatarRendererBase, AvatarRenderer {
    let kind: AvatarKind = .scene
    static let modelPathKey = "avatarModelPath"

    private var state: BotState = .idle
    private(set) var morph: CGFloat = 0
    private var mouthOpen: CGFloat = 0
    private var listening = false

    // Scene graph
    private let scene = SCNScene()
    private let root = SCNNode()            // the model or the fallback sphere, named "avatar"
    private var eyeL: SCNNode?
    private var eyeR: SCNNode?
    private var fallbackMaterial: SCNMaterial?
    private var clipNodes: [SCNNode] = []   // nodes carrying animation players
    private var currentClip: String? = nil
    private var dizzySpinning = false
    private var morphScale: SCNVector3 { SCNVector3(1 + 0.12 * morph, 1 - 0.18 * morph, 1 + 0.12 * morph) }
    private(set) var loadedModelURL: URL? = nil

    private lazy var view: SCNView = {
        let v = SCNView(frame: .zero)
        v.scene = scene
        v.backgroundColor = .clear
        v.allowsCameraControl = false
        v.antialiasingMode = .multisampling4X
        v.autoenablesDefaultLighting = false
        v.isPlaying = true
        v.rendersContinuously = true
        v.preferredFramesPerSecond = 60
        return v
    }()

    override init() {
        super.init()
        buildScene()
    }

    // MARK: Scene

    static func modelURL() -> URL? {
        if let path = UserDefaults.standard.string(forKey: modelPathKey), !path.isEmpty,
           FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return Bundle.main.url(forResource: "avatar", withExtension: "usdz")
    }

    private func buildScene() {
        scene.background.contents = NSColor.clear
        scene.rootNode.addChildNode(root)
        root.name = "avatar"

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 32
        camera.position = SCNVector3(0, 0, 3.8)
        scene.rootNode.addChildNode(camera)

        let key = SCNNode()
        key.light = SCNLight(); key.light?.type = .directional; key.light?.intensity = 900
        key.eulerAngles = SCNVector3(-0.6, 0.5, 0)
        scene.rootNode.addChildNode(key)
        let fill = SCNNode()
        fill.light = SCNLight(); fill.light?.type = .ambient; fill.light?.intensity = 350
        scene.rootNode.addChildNode(fill)

        if let url = Self.modelURL(), let model = try? SCNScene(url: url, options: [.checkConsistency: false]),
           !model.rootNode.childNodes.isEmpty, model.rootNode.boundingBox.max.y - model.rootNode.boundingBox.min.y > 0 {
            loadedModelURL = url
            let holder = SCNNode()
            for child in model.rootNode.childNodes { holder.addChildNode(child) }
            // Normalise to about one unit tall, centred on the body.
            let (minB, maxB) = holder.boundingBox
            let h = max(0.001, CGFloat(maxB.y - minB.y))
            let s = 1.0 / h
            holder.scale = SCNVector3(s, s, s)
            holder.position = SCNVector3(-CGFloat(minB.x + maxB.x) / 2 * s,
                                         -CGFloat(minB.y + maxB.y) / 2 * s,
                                         -CGFloat(minB.z + maxB.z) / 2 * s)
            root.addChildNode(holder)
            eyeL = holder.childNode(withName: "eyeL", recursively: true)
            eyeR = holder.childNode(withName: "eyeR", recursively: true)
            holder.enumerateHierarchy { node, _ in
                if !node.animationKeys.isEmpty { clipNodes.append(node) }
            }
            // Attributes must be set before the players play: rebuild each player from its animation.
            for node in clipNodes {
                for k in node.animationKeys {
                    guard let old = node.animationPlayer(forKey: k) else { continue }
                    let anim = old.animation
                    anim.blendInDuration = 0.25
                    anim.blendOutDuration = 0.25
                    anim.repeatCount = Self.oneShotClips.contains(k) ? 1 : .greatestFiniteMagnitude
                    node.removeAnimation(forKey: k)
                    let player = SCNAnimationPlayer(animation: anim)
                    node.addAnimationPlayer(player, forKey: k)
                    player.stop()
                }
            }
            playClip(Self.clipName(for: .idle))
        } else {
            buildFallbackSphere()
        }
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
        root.addChildNode(body)
        // Two dark eyes so the look direction reads.
        func eye(_ x: CGFloat) -> SCNNode {
            let g = SCNSphere(radius: 0.08)
            let em = SCNMaterial(); em.diffuse.contents = NSColor(white: 0.07, alpha: 1)
            g.materials = [em]
            let n = SCNNode(geometry: g)
            n.position = SCNVector3(x, 0.12, 0.44)
            return n
        }
        let l = eye(-0.17), r = eye(0.17)
        body.addChildNode(l); body.addChildNode(r)
        eyeL = l; eyeR = r
    }

    static let oneShotClips: Set<String> = ["gulp", "blink", "greet", "squash", "happy", "surprised", "annoyed", "love", "listening", "box"]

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
        }
    }

    /// What plays when a model has no clip of that name. Anything not listed falls back to `idle`.
    static let fallbackClip: [String: String] = [
        "carry": "walk", "march": "walk", "walk": "work",
        "suspicious": "watch",
        "scold": "alert", "close": "alert",
    ]

    private func playClip(_ name: String) {
        guard !clipNodes.isEmpty, name != currentClip else { return }
        var found = false
        for node in clipNodes {
            for k in node.animationKeys {
                guard let p = node.animationPlayer(forKey: k) else { continue }
                if k == name {
                    p.play(); found = true
                } else if k == currentClip || currentClip == nil {
                    p.stop(withBlendOutDuration: 0.25)
                }
            }
        }
        currentClip = found ? name : currentClip
        if !found && name != "idle" { playClip(Self.fallbackClip[name] ?? "idle") }
    }

    private func playOneShot(_ name: String) {
        for node in clipNodes {
            if let p = node.animationPlayer(forKey: name) { p.play() }
        }
    }

    private func tint(for s: BotState) -> CGColor {
        switch s {
        case .working, .searching, .carrying: return PlaceholderAvatar.working
        case .thinking, .dizzy:    return PlaceholderAvatar.thinking
        case .approval, .question, .error, .ratelimit: return PlaceholderAvatar.alert
        case .scolding, .marching, .closing: return PlaceholderAvatar.alert
        case .suspicious:          return PlaceholderAvatar.suspicious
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
        playClip(Self.clipName(for: s))
        applyTint()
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
    override func setMouthOpen(_ fraction: CGFloat) { mouthOpen = fraction }
    func animateMorph(to target: CGFloat, duration: CGFloat) {
        morph = target
        SCNTransaction.begin(); SCNTransaction.animationDuration = Double(duration) / 1000
        // A box-ish squash: wider, shorter. A model may replace this with a "box" clip.
        root.scale = morphScale
        SCNTransaction.commit()
        if target > 0.5 { playOneShot("box") }
    }
    override func resetMorph() { animateMorph(to: 0, duration: 200) }
    func triggerEmote(_ emote: BotEmote, duration: Double, silent: Bool) {
        switch emote {
        case .happy, .proud, .love: hop(0.25); playOneShot("happy")
        case .surprised: squash(sx: 0.92, sy: 1.12); playOneShot("surprised")
        case .annoyed: shake(); playOneShot("annoyed")
        case .listening:
            root.runAction(.sequence([.rotateTo(x: 0.08, y: 0, z: 0, duration: 0.2), .wait(duration: 0.6), .rotateTo(x: 0, y: 0, z: 0, duration: 0.3)]), forKey: "lean")
            playOneShot("listening")
        case .yawn, .wink: break
        }
    }
    func gulp() {
        squash(sx: 1.14, sy: 0.82)
        playOneShot("gulp")
    }
    override func blink() { playOneShot("blink") }
    override func squash() { squash(sx: 1.1, sy: 0.9) }
    override func slap() { shake() }
    override func greet() { hop(0.4); playOneShot("greet") }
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
        // Eyes follow the pointer; the whole body leans a little.
        let yaw = CGFloat(lookX) * 0.45, pitch = -CGFloat(lookY) * 0.3
        for e in [eyeL, eyeR].compactMap({ $0 }) {
            e.eulerAngles = SCNVector3(pitch, yaw, 0)
        }
        if clipNodes.isEmpty && !dizzySpinning && root.action(forKey: "lean") == nil {
            root.eulerAngles = SCNVector3(pitch * 0.25, yaw * 0.5, 0)
        }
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
    override func makeNativeView() -> NSView? { view }
}
