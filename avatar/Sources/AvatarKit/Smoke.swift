import AppKit
import SceneKit

/// Real smoke, made with SceneKit's particles: a thin stream that rises from the lit end
/// of his cigarette, curls, widens and thins away, and a breath of it out of his mouth.
///
/// Two marks in a clip time it: at "drag" the cigarette is at his mouth and the stream
/// stops (it would only cloud his face); at "puff" he breathes out and it starts again.
///
/// The model only says where: a bone at the lit end (`cig_tip`) and one at his mouth
/// (`smoke_mouth`), or the bones the rig names. Nothing is made unless the tuning turns
/// smoke on and the model has the bone. It rises only while one of `smokeClips` plays;
/// when another clip starts, what is already in the air thins away by itself.
///
/// With `smokeRate` at 0 there is no stream at all, only the breath out at each "puff"
/// (the cat's tuning: Simon wants smoke only when he breathes out).
///
/// All the numbers are in his own size (his longest side is 1), so the smoke is the same
/// on the desk and in the notch.
@MainActor
final class Smoke {
    /// Each follows its bone's place, but not its turn or size.
    private let stream = SCNNode()
    private let breath = SCNNode()
    /// Where the stream leaves: a little nearer the viewer than the lit end, so that his
    /// fingers, which are right behind it, do not hide the first of it.
    private let sway = SCNNode()
    /// Where his breath leaves: in front of his lips, clear of the fur on his cheeks, so
    /// that it is seen in front of his face and never from behind his head.
    private let lips = SCNNode()
    /// Slow, soft random pushes, so the stream breaks into curls and wisps as it rises.
    private let curl = SCNNode()
    private let rising = SCNParticleSystem()
    private let blown = SCNParticleSystem()
    private let hasMouth: Bool
    private var tuning: Tuning
    private var clip: String?
    /// Between a "drag" mark and the "puff" after it.
    private var drawing = false
    /// How big one of his units is in the scene, read when the smoke starts.
    private var unit: CGFloat = 1

    /// Nil when there is nothing to make: smoke is off, or the model has no lit end.
    init?(tip: SCNNode?, mouth: SCNNode?, under parent: SCNNode, tuning: Tuning) {
        guard tuning.smoke, let tip else { return nil }
        self.tuning = tuning
        hasMouth = mouth != nil
        let image = Self.puffImage
        for system in [rising, blown] {
            system.particleImage = image
            system.blendMode = .alpha
            system.isLightingEnabled = false
            system.sortingMode = .none
            system.orientationMode = .billboardScreenAligned
            system.isLocal = false
            system.loops = true
            system.birthRate = 0
            system.particleAngleVariation = 360
            system.particleAngularVelocityVariation = 40
            system.isAffectedByPhysicsFields = true
        }
        for (node, bone) in [(stream, tip), (breath, mouth)] {
            guard let bone else { continue }
            let follow = SCNReplicatorConstraint(target: bone)
            follow.replicatesOrientation = false
            follow.replicatesScale = false
            node.constraints = [follow]
            parent.addChildNode(node)
        }
        stream.addChildNode(sway)
        breath.addChildNode(lips)
        sway.addParticleSystem(rising)
        curl.physicsField = SCNPhysicsField.noiseField(smoothness: 0.3, animationSpeed: 0.6)
        parent.addChildNode(curl)
        shape()
    }

    /// New numbers from the tuning, taken up at once.
    func apply(_ new: Tuning) {
        tuning = new
        shape()
        playing(clip)
    }

    /// The clip that plays now. The stream rises only while it is one of `smokeClips`.
    func playing(_ name: String?) {
        if name != clip { drawing = false }
        clip = name
        let on = !drawing && (name.map { tuning.smokeClips.contains($0) } ?? false)
        if on, rising.birthRate == 0 { measure() }
        rising.birthRate = on ? CGFloat(tuning.smokeRate) : 0
    }

    /// A mark in the clip that is playing: "drag" or "puff". Others say nothing here.
    func mark(_ kind: String) {
        switch kind {
        case "drag":
            drawing = true
            playing(clip)
        case "puff":
            drawing = false
            playing(clip)
            puff()
        default:
            break
        }
    }

    /// Takes the smoke out of the scene, and what is in the air with it.
    func remove() {
        playing(nil)
        stream.removeFromParentNode()
        breath.removeFromParentNode()
        curl.removeFromParentNode()
    }

    /// True while the stream is rising.
    var isRising: Bool { rising.birthRate > 0 }
    /// True while one of `smokeClips` plays, even when the stream is held for a drag.
    private var smoking: Bool { clip.map { tuning.smokeClips.contains($0) } ?? false }

    /// A breath out: smoke from his lips, toward the viewer and a little to his left,
    /// slowing, billowing up past his ear and fading. It is seen from his lips on, in
    /// front of his face: the user saw the one before, which was hidden until it was
    /// clear of his face, as coming from behind his head. Each is a copy of `blown`
    /// that runs once; the one before, long gone by then, is taken off first.
    private func puff() {
        guard hasMouth, tuning.smokePuff > 0, smoking, let once = blown.copy() as? SCNParticleSystem else { return }
        once.loops = false
        once.emissionDuration = 1
        once.birthRate = 380 * CGFloat(tuning.smokePuff)
        lips.removeAllParticleSystems()
        lips.addParticleSystem(once)
    }

    /// His size in the scene, so the app squashing or growing him grows the smoke too.
    private func measure() {
        guard let parent = stream.parent else { return }
        let column = parent.presentation.simdWorldTransform.columns.0
        let size = simd_length(simd_make_float3(column))
        unit = size.isFinite && size > 0 ? CGFloat(size) : 1
        shape()
    }

    private func shape() {
        let rise = CGFloat(tuning.smokeRise) * unit
        let size = CGFloat(tuning.smokeSize) * unit
        let colour = Self.colour(tuning.smokeColour)
        sway.position = SCNVector3(0, 0, 0.1 * unit)
        lips.position = SCNVector3(0, 0, 0.06 * unit)
        curl.physicsField?.strength = CGFloat(tuning.smokeCurl) * 0.2 * unit

        rising.particleColor = colour
        rising.particleLifeSpan = CGFloat(tuning.smokeLife)
        rising.particleLifeSpanVariation = CGFloat(tuning.smokeLife) * 0.25
        rising.emittingDirection = SCNVector3(0, 1, 0)
        // It leaves slowly and speeds up as it rises, as warm smoke does, so it thins
        // into a line instead of piling up into a ball over the lit end.
        rising.spreadingAngle = 3
        rising.particleVelocity = rise * 0.75
        rising.particleVelocityVariation = rise * 0.15
        rising.dampingFactor = 0
        rising.acceleration = SCNVector3(CGFloat(tuning.smokeDrift) * unit, rise * 0.35, 0)
        rising.particleSize = size
        rising.particleSizeVariation = size * 0.3
        rising.propertyControllers = [
            // Thin for its first half, so a fresh stream has no round cap; wide at the end.
            .size: Self.over([1, 1.5, 6], at: [0, 0.45, 1]),
            .opacity: Self.over([0, 1, 0.55, 0.22, 0].map { $0 * tuning.smokeOpacity }, at: [0, 0.03, 0.25, 0.6, 1]),
        ]

        blown.particleColor = colour
        blown.particleLifeSpan = CGFloat(tuning.smokeLife) * 0.75
        blown.particleLifeSpanVariation = CGFloat(tuning.smokeLife) * 0.15
        // Toward the viewer more than anything, and out to his left (the viewer's right), a
        // little down, fast at first; it slows, billows and rises. It has to come forward:
        // blown mostly sideways it went through the fur on his cheek and was seen coming
        // out from behind his head (the user saw that). Many small faint puffs, so it has
        // soft swirls in it rather than one round cloud.
        blown.emittingDirection = SCNVector3(0.75, -0.12, 1)
        blown.spreadingAngle = 18
        blown.particleVelocity = rise * 2.6
        blown.particleVelocityVariation = rise * 1.5
        blown.dampingFactor = 1
        blown.acceleration = SCNVector3(CGFloat(tuning.smokeDrift) * unit, rise * 1.1, 0)
        blown.particleSize = size * 2.6
        blown.particleSizeVariation = size * 0.6
        blown.propertyControllers = [
            .size: Self.over([1, 3.5, 6.5], at: [0, 0.3, 1]),
            // Seen from his lips on, faint at first, so it reads as his breath and not as a
            // cloud that turns up beside him. Thinning early, so it is gone before it can
            // settle into one round cloud.
            .opacity: Self.over([0, 0.26, 0.075, 0.03, 0].map { $0 * tuning.smokeOpacity }, at: [0, 0.04, 0.2, 0.45, 1]),
        ]
    }

    /// A value that changes over each particle's life.
    private static func over(_ values: [Double], at times: [Double]) -> SCNParticlePropertyController {
        let change = CAKeyframeAnimation()
        change.values = values.map { NSNumber(value: $0) }
        change.keyTimes = times.map { NSNumber(value: $0) }
        change.timingFunctions = values.dropFirst().map { _ in CAMediaTimingFunction(name: .easeInEaseOut) }
        return SCNParticlePropertyController(animation: change)
    }

    private static func colour(_ hex: String) -> NSColor {
        let value = UInt32(Tuning.colour(hex) ?? Tuning().smokeColour, radix: 16) ?? 0xD8D5D1
        return NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                       blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }

    /// One soft round puff: white, thinning smoothly to nothing at its edge, with no line
    /// round it, so many of them overlap into one soft stream.
    static let puffImage: CGImage? = {
        let side = 64
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let steps = 9
        var colours: [CGColor] = []
        var places: [CGFloat] = []
        for step in 0...steps {
            let along = CGFloat(step) / CGFloat(steps)
            // Smooth all the way: full in the middle, half at a third of the way out, none at the edge.
            let alpha = pow(cos(along * .pi / 2), 2.2)
            colours.append(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha))
            places.append(along)
        }
        guard let gradient = CGGradient(colorsSpace: space, colors: colours as CFArray, locations: places) else { return nil }
        let middle = CGPoint(x: CGFloat(side) / 2, y: CGFloat(side) / 2)
        context.drawRadialGradient(gradient, startCenter: middle, startRadius: 0, endCenter: middle,
                                   endRadius: CGFloat(side) / 2, options: [])
        return context.makeImage()
    }()
}
