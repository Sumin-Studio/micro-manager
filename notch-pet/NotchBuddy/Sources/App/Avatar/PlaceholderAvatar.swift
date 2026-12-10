import AppKit
import SwiftUI

/// Notch Pet's stand-in character: an amber capsule with a dark visor and two eyes. It is
/// deliberately simple to draw and expressive through motion only, because the motion is what
/// carries over to Simon's 3D avatar (see docs/AVATAR.md and design.md). Springs everywhere.
@MainActor
final class PlaceholderAvatar: AvatarRendererBase, AvatarRenderer {
    let kind: AvatarKind = .placeholder

    // MARK: Palette
    static let amber    = CGColor(red: 1.00, green: 0.69, blue: 0.13, alpha: 1)
    static let working  = CGColor(red: 0.30, green: 0.60, blue: 1.00, alpha: 1)
    static let thinking = CGColor(red: 0.65, green: 0.55, blue: 1.00, alpha: 1)
    static let alert    = CGColor(red: 1.00, green: 0.36, blue: 0.36, alpha: 1)
    static let happy    = CGColor(red: 0.49, green: 0.85, blue: 0.34, alpha: 1)
    static let listen   = CGColor(red: 0.73, green: 0.55, blue: 1.00, alpha: 1)
    static let suspicious = CGColor(red: 1.00, green: 0.50, blue: 0.12, alpha: 1)
    static let visor    = CGColor(red: 0.067, green: 0.067, blue: 0.067, alpha: 1)

    // MARK: Simulation
    private struct Spring {
        var v: CGFloat; var vel: CGFloat = 0
        mutating func step(to target: CGFloat, response: CGFloat, damping: CGFloat, dt: CGFloat) {
            // Semi-implicit (damping applied implicitly): stable at the fixed 0.05 s step.
            let k = pow(2 * .pi / response, 2)
            let c = 2 * damping * sqrt(k)
            vel = (vel + k * (target - v) * dt) / (1 + c * dt)
            v += vel * dt
        }
    }

    private(set) var state: BotState = .idle
    private var time: CGFloat = 0
    private var sx = Spring(v: 1), sy = Spring(v: 1)
    private var sxTarget: CGFloat = 1, syTarget: CGFloat = 1
    private var lean = Spring(v: 0)
    private var hopS = Spring(v: 0)
    private var mouth = Spring(v: 0)
    private var mouthTarget: CGFloat = 0      // from the host (file hovering)
    private var emoteMouth: CGFloat = 0       // from a yawn
    private var morphS = Spring(v: 0)
    private var morphTarget: CGFloat = 0
    private var tintMix = Spring(v: 0)
    private var tintFrom: CGColor = PlaceholderAvatar.amber
    private var tintTo: CGColor = PlaceholderAvatar.amber
    private var blinkT: CGFloat = -1          // -1 idle, else 0…1 progress
    private var nextBlink: CGFloat = 3
    private var shake: CGFloat = 0
    private var dizzy: CGFloat = 0
    private var emote: BotEmote? = nil
    private var emoteUntil: CGFloat = 0
    private var permanentEmote: BotEmote? = nil
    private var permanentEye: EyeShape? = nil
    private var listening = false
    private var listenLevel: CGFloat = 0
    private var dancing = false
    private var chewT: CGFloat = -1
    private var asleep = false
    private var scoldT: CGFloat = 0           // time since the last jolt while scolding
    private var slamT: CGFloat = 0            // time since the last slam while closing

    var morph: CGFloat { morphS.v }

    // MARK: Inputs

    func setState(_ newState: BotState, force: Bool) {
        guard force || newState != state else { return }
        let old = state
        state = newState
        asleep = newState == .sleeping
        retint(for: newState)
        switch newState {
        case .finished: hop(0.7); tintFlash(Self.happy)
        case .error:    shake = 1
        case .approval, .question: hop(0.45); shake = 0.6
        case .dizzy:    dizzy = 1
        case .scolding: hop(0.35); shake = 0.8; scoldT = 0
        case .marching: shake = 0.3
        case .closing:  syTarget = 0.7; sxTarget = 1.22; slamT = 0
        case .watching, .suspicious, .waiting: break   // he is staring: no blink
        default:        if old != .idle { blink() }
        }
    }
    private func retint(for s: BotState) {
        let c: CGColor
        switch s {
        case .working, .searching, .carrying: c = Self.working
        case .thinking:            c = Self.thinking
        case .approval, .question, .error, .ratelimit: c = Self.alert
        case .scolding, .marching, .closing: c = Self.alert
        case .suspicious, .waiting: c = Self.suspicious
        case .finished:            c = Self.happy
        case .dizzy:               c = Self.thinking
        default:                   c = listening ? Self.listen : Self.amber
        }
        tintFrom = currentTint()
        tintTo = c
        tintMix.v = 0; tintMix.vel = 0
    }
    private func tintFlash(_ c: CGColor) { tintFrom = c; tintMix.v = 0 }

    override func setMouthOpen(_ fraction: CGFloat) { mouthTarget = fraction }
    func animateMorph(to target: CGFloat, duration: CGFloat) { morphTarget = target }
    override func resetMorph() { morphTarget = 0; morphS.v = 0; morphS.vel = 0 }
    override func setDancing(_ on: Bool) { dancing = on }
    override func setListening(level: CGFloat, hasWords: Bool) { listenLevel += (level - listenLevel) * 0.2 }
    override func setVoiceSubState(_ sub: BotVoiceSubState) {
        let on = sub != .none
        if on != listening { listening = on; retint(for: state) }
    }
    override func setPermanentEmote(_ e: BotEmote?) { permanentEmote = e }
    override func setPermanentEye(_ eye: EyeShape?) { permanentEye = eye }

    func triggerEmote(_ e: BotEmote, duration: Double, silent: Bool) {
        emote = e
        emoteUntil = time + CGFloat(duration)
        switch e {
        case .happy, .proud, .love: hop(0.5)
        case .surprised:            syTarget = 1.12; sxTarget = 0.92
        case .annoyed:              shake = 0.5
        case .yawn:                 emoteMouth = 0.5
        case .listening:            lean.vel = 2
        case .wink:                 break
        }
        if !silent, e == .happy { SoundEngine.shared.play("happy") }
    }
    override func blink() { if blinkT < 0 { blinkT = 0 } }
    override func squash() { syTarget = 0.82; sxTarget = 1.14 }
    func gulp() {
        // Suck in, close, two chews: the squeeze keyframes of the upload timeline, as springs.
        sxTarget = 1.14; syTarget = 0.82
        mouthTarget = 0
        chewT = 0
    }
    /// He has no clips. The start he gives when he catches you is his surprised face. Out of
    /// the notch he is thin as he falls and flat as he lands; back up, a crouch, then a stretch.
    override func playClip(_ name: String) {
        switch name {
        case "notice":
            triggerEmote(.surprised, duration: 1.0, silent: true)
        case "emerge":
            sxTarget = 0.8; syTarget = 1.24
            later(SceneAvatar.standInFall) { $0.sxTarget = 1.3; $0.syTarget = 0.72 }
        case "retreat":
            sxTarget = 1.24; syTarget = 0.78
            later(SceneAvatar.standInCrouch) { $0.sxTarget = 0.8; $0.syTarget = 1.28 }
        case "point":
            triggerEmote(.wink, duration: 0.8, silent: true)
        case "present":
            hop(0.4)
        default:
            break
        }
    }

    private func later(_ seconds: Double, _ work: @escaping @MainActor (PlaceholderAvatar) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            MainActor.assumeIsolated { if let self { work(self) } }
        }
    }
    override func slap() { shake = 1; dizzy = min(1, dizzy + 0.5); triggerEmote(.annoyed, duration: 1.0, silent: true) }
    override func greet() { hop(0.8); blink() }
    override func doRoll(duration: CGFloat, turns: CGFloat) { hop(0.6) }
    /// A hop of `amount` × R upward that springs back with a bounce.
    private func hop(_ amount: CGFloat) { hopS.v = -amount; hopS.vel = -amount * 6 }
    override func enterListening() { listening = true; retint(for: state) }
    override func exitListening(hadCommand: Bool) { listening = false; retint(for: state); if hadCommand { hop(0.25) } }
    override func enterVoiceCompact() { enterListening() }
    override func exitVoiceCompact() { exitListening(hadCommand: false) }

    // MARK: Step

    func update(dt: Double) {
        let d = CGFloat(dt)
        time += d
        // Squash returns to rest; one-shot targets decay toward 1.
        sxTarget += (1 - sxTarget) * 0.18
        syTarget += (1 - syTarget) * 0.18
        sx.step(to: sxTarget, response: 0.32, damping: 0.55, dt: d)
        sy.step(to: syTarget, response: 0.32, damping: 0.55, dt: d)
        hopS.step(to: 0, response: 0.42, damping: 0.62, dt: d)
        mouth.step(to: max(mouthTarget, emoteMouth), response: 0.3, damping: 0.8, dt: d)
        if emote == .yawn && time > emoteUntil { emoteMouth = 0 }
        morphS.step(to: morphTarget, response: 0.5, damping: 0.85, dt: d)
        // He leans further toward what he is eyeing, or toward where he is marching.
        let stateLean: CGFloat = (state == .suspicious ? 0.10 : state == .marching ? 0.12 : 0) * lookX
        let leanTarget = (listening ? 0.07 : 0) + lookX * 0.10 + stateLean
        lean.step(to: leanTarget, response: 0.45, damping: 0.75, dt: d)
        tintMix.step(to: 1, response: 0.6, damping: 1, dt: d)
        shake = max(0, shake - d * 2.2)
        dizzy = max(0, dizzy - d * 0.25)
        if chewT >= 0 {
            chewT += d
            if chewT > 0.9 { chewT = -1 }
        }
        // Telling off repeats its jolt, and closing repeats its slam, for as long as they last.
        if state == .scolding {
            scoldT += d
            if scoldT > 0.75 { scoldT = 0; shake = 0.7; hop(0.16) }
        }
        if state == .closing {
            slamT += d
            if slamT > 0.95 { slamT = 0; syTarget = 0.72; sxTarget = 1.2 }
        }
        // Blinks
        if blinkT >= 0 {
            blinkT += d / 0.16
            if blinkT >= 1 { blinkT = -1; nextBlink = time + CGFloat.random(in: 2.5...6) }
        } else if time > nextBlink && !asleep && state != .watching && state != .suspicious {
            blinkT = 0
        }
        if emote != nil && time > emoteUntil { emote = nil }
    }

    // MARK: Draw

    private func currentTint() -> CGColor { mix(tintFrom, tintTo, tintMix.v) }

    private func mix(_ a: CGColor, _ b: CGColor, _ t: CGFloat) -> CGColor {
        let ca = a.components ?? [1, 1, 1, 1], cb = b.components ?? [1, 1, 1, 1]
        func ch(_ i: Int) -> CGFloat { (ca.count > i ? ca[i] : 1) * (1 - t) + (cb.count > i ? cb[i] : 1) * t }
        return CGColor(red: ch(0), green: ch(1), blue: ch(2), alpha: 1)
    }

    override func bodyCenter(size: CGSize) -> CGPoint {
        let R = size.width * 0.3
        return CGPoint(x: size.width / 2, y: size.height / 2 + particleOverhang / 2 + R * 0.06)
    }

    func draw(context: GraphicsContext, size: CGSize) {
        let R = size.width * 0.3
        let c = bodyCenter(size: size)
        var pose = AvatarPose(x: c.x, y: c.y, radius: R)
        pose.morph = morphS.v
        pose.mouth = mouth.v
        // On duty his eyes sweep from side to side on their own.
        pose.lookX = max(-1, min(1, lookX + (state == .watching ? sin(time * 0.9) * 0.5 : 0)))
        pose.lookY = lookY
        pose.scaleX = sx.v
        // Two chews after a gulp: a quick jaw pulse on the vertical scale.
        let chew: CGFloat = chewT >= 0 ? 1 + 0.07 * sin(chewT / 0.9 * .pi * 4) * (1 - chewT / 0.9) : 1
        // Steps: a bounce and a rock while he is on the move. Carrying is slower and heavier.
        let (rate, bounce, rock): (CGFloat, CGFloat, CGFloat) = {
            switch state {
            case .walking:  return (7, 0.10, 0.05)
            case .carrying: return (5.5, 0.06, 0.03)
            case .marching: return (9, 0.16, 0.07)
            case .strolling: return (4.5, 0.05, 0.04)
            default:        return (0, 0, 0)
            }
        }()
        pose.scaleY = sy.v * chew * (state == .carrying ? 0.95 : 1)
        pose.tilt = lean.v + sin(time * rate) * rock
        pose.hop = hopS.v * R - abs(sin(time * rate)) * bounce * R
        pose.state = state
        var ctx = context
        drawBody(context: &ctx, pose: pose, live: true)
    }

    func drawStill(context: inout GraphicsContext, pose: AvatarPose) {
        drawBody(context: &context, pose: pose, live: false)
    }

    /// `live` adds breathing, blinks and emotes from the simulation; a still pose draws only
    /// what the pose says.
    private func drawBody(context: inout GraphicsContext, pose: AvatarPose, live: Bool) {
        let R = pose.radius
        let m = max(0, min(1, pose.morph))
        var ctx = context
        // Shake and dizzy wobble
        let wob: CGFloat = live ? (shake > 0 ? sin(time * 60) * 3 * shake : 0) : 0
        let breath: CGFloat = live && !isActiveState ? 1 + 0.025 * sin(time * 2.6) : 1
        ctx.translateBy(x: pose.x + wob, y: pose.y + pose.hop)
        ctx.rotate(by: .radians(pose.tilt + (live ? dizzy * sin(time * 7) * 0.18 : 0)))
        ctx.scaleBy(x: pose.scaleX, y: pose.scaleY * breath)

        // Body: capsule that squares off into a box as it morphs
        let w = R * (2.3 - 0.3 * m), h = R * (1.75 + 0.45 * m)
        let radius = R * (0.9 - 0.55 * m)
        let bodyRect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
        let body = Path(roundedRect: bodyRect, cornerRadius: radius)
        let pillColour = live && state.keepsOwnColour ? nil : bodyColor
        let tint = Color(cgColor: pillColour ?? (live ? currentTint() : Self.amber))
        ctx.fill(body, with: .linearGradient(
            Gradient(colors: [tint.opacity(1), tint.opacity(0.82)]),
            startPoint: CGPoint(x: 0, y: -h / 2), endPoint: CGPoint(x: 0, y: h / 2)))
        // Soft top highlight
        ctx.fill(Path(ellipseIn: CGRect(x: -w * 0.32, y: -h * 0.48, width: w * 0.5, height: h * 0.18)),
                 with: .color(.white.opacity(0.18)))
        // Workers (the minis in the pills and the office) wear a dark hard-hat band; the boss doesn't.
        if isMini {
            var hat = ctx
            hat.clip(to: body)
            hat.fill(Path(CGRect(x: -w / 2, y: -h / 2, width: w, height: h * 0.16)), with: .color(Color(cgColor: Self.visor).opacity(0.85)))
            hat.fill(Path(roundedRect: CGRect(x: -w * 0.18, y: -h / 2 - R * 0.06, width: w * 0.36, height: R * 0.12), cornerRadius: R * 0.06), with: .color(Color(cgColor: Self.visor)))
        }

        // Mouth: a slot at the top edge, open while a file hovers or is being swallowed
        let mh = pose.mouth * R * (live ? max(0.35, m) : 1)
        if mh > 0.4 {
            let mw = w * 0.62
            let slot = Path(roundedRect: CGRect(x: -mw / 2, y: -h / 2 + R * 0.08, width: mw, height: mh),
                            cornerRadius: min(mw / 2, mh / 2))
            var mc = ctx
            mc.clip(to: body)
            mc.fill(slot, with: .color(Color(red: 0.16, green: 0.10, blue: 0.02)))
        }

        // Visor across the upper middle
        let vw = w * 0.74, vh = h * (0.42 - 0.10 * m)
        let visorRect = CGRect(x: -vw / 2, y: -h * 0.12 + R * 0.3 * m, width: vw, height: vh)
        var vctx = ctx
        vctx.clip(to: body)
        vctx.fill(Path(roundedRect: visorRect, cornerRadius: vh / 2), with: .color(Color(cgColor: Self.visor)))

        // Eyes inside the visor
        let eyeShape: EyeShape = (live ? (permanentEye ?? emoteEye()) : pose.eye)
        let blinkScale: CGFloat = {
            guard live, blinkT >= 0 else { return asleep && live ? 0.12 : 1 }
            return abs(cos(blinkT * .pi))
        }()
        // Narrowed eyes: a lot when he doubts you, a little when he is angry.
        let squint: CGFloat = !live ? 1 : (state == .suspicious ? 0.42 : state.isAngry ? 0.6 : 1)
        let ew = vh * 0.26, eh = vh * 0.62 * blinkScale * squint
        let sep = vw * 0.22
        let lx = pose.lookX * vw * 0.12, ly = pose.lookY * vh * 0.14
        let ey = visorRect.midY + ly
        let eyeColor = Color(white: 0.96)
        for side: CGFloat in [-1, 1] {
            let ex = side * sep + lx
            switch eyeShape {
            case .happy, .cup:
                var arc = Path()
                arc.addArc(center: CGPoint(x: ex, y: ey + eh * 0.2), radius: ew * 0.9,
                           startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
                vctx.stroke(arc, with: .color(eyeColor), style: StrokeStyle(lineWidth: ew * 0.5, lineCap: .round))
            case .closed, .line, .flat:
                vctx.fill(Path(roundedRect: CGRect(x: ex - ew * 0.9, y: ey - ew * 0.18, width: ew * 1.8, height: ew * 0.36), cornerRadius: ew * 0.18), with: .color(eyeColor))
            case .wide:
                vctx.fill(Path(ellipseIn: CGRect(x: ex - ew * 0.75, y: ey - eh * 0.6, width: ew * 1.5, height: eh * 1.2)), with: .color(eyeColor))
            case .spiral:
                var sp = Path()
                for i in 0..<40 {
                    let a = CGFloat(i) * 0.5 + (live ? time * 6 : 0), r = CGFloat(i) * ew * 0.03
                    let p = CGPoint(x: ex + cos(a) * r, y: ey + sin(a) * r)
                    if i == 0 { sp.move(to: p) } else { sp.addLine(to: p) }
                }
                vctx.stroke(sp, with: .color(eyeColor), lineWidth: ew * 0.25)
            default:
                vctx.fill(Path(roundedRect: CGRect(x: ex - ew / 2, y: ey - eh / 2, width: ew, height: max(eh, ew * 0.3)), cornerRadius: ew / 2), with: .color(eyeColor))
            }
        }

        // Brows: both slant down to the middle when he is angry. One low and one high when he doubts you.
        if live, state.isAngry || state == .suspicious {
            for side: CGFloat in [-1, 1] {
                let ex = side * sep + lx
                let outer: CGFloat = state.isAngry ? 0.41 : (side < 0 ? 0.23 : 0.40)
                let inner: CGFloat = state.isAngry ? 0.27 : outer
                var brow = Path()
                brow.move(to: CGPoint(x: ex + side * ew * 1.15, y: ey - vh * outer))
                brow.addLine(to: CGPoint(x: ex - side * ew * 0.95, y: ey - vh * inner))
                vctx.stroke(brow, with: .color(eyeColor), style: StrokeStyle(lineWidth: ew * 0.42, lineCap: .round))
            }
        }

        // State props (the office vocabulary): hand up = needs you; Z = asleep; glint = finished.
        // The manager's: a blinking light = on duty; ! = telling you off; × = closing; arms up = carrying.
        if live {
            switch state {
            case .watching:
                let on = (time * 1.2).truncatingRemainder(dividingBy: 1) < 0.6
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.34, y: -h * 0.5 - R * 0.08, width: R * 0.24, height: R * 0.24)),
                         with: .color(Color(cgColor: Self.alert).opacity(on ? 1 : 0.25)))
            case .scolding:
                let bob = sin(time * 10) * R * 0.05
                let mark = Text("!").font(.system(size: R * 0.8, weight: .heavy)).foregroundColor(Color(cgColor: Self.alert))
                ctx.draw(mark, at: CGPoint(x: w * 0.42, y: -h * 0.5 - R * 0.1 + bob))
            case .closing:
                let mark = Text("×").font(.system(size: R * 0.8, weight: .heavy)).foregroundColor(Color(cgColor: Self.alert))
                ctx.draw(mark, at: CGPoint(x: w * 0.40, y: -h * 0.5 - R * 0.1))
            case .carrying:
                for side: CGFloat in [-1, 1] {
                    ctx.fill(Path(roundedRect: CGRect(x: side * w * 0.34 - R * 0.1, y: -h * 0.5 - R * 0.3, width: R * 0.2, height: R * 0.42), cornerRadius: R * 0.1),
                             with: .color(tint))
                }
            case .approval, .question:
                let wave = sin(time * 9) * 0.12
                var hand = ctx
                hand.translateBy(x: w * 0.46, y: -h * 0.28)
                hand.rotate(by: .radians(-0.35 + wave))
                hand.fill(Path(roundedRect: CGRect(x: -R * 0.11, y: -R * 0.5, width: R * 0.22, height: R * 0.55), cornerRadius: R * 0.1),
                          with: .color(Color(cgColor: bodyColor ?? Self.alert)))
                hand.fill(Path(ellipseIn: CGRect(x: -R * 0.17, y: -R * 0.68, width: R * 0.34, height: R * 0.3)),
                          with: .color(Color(cgColor: bodyColor ?? Self.alert)))
            case .sleeping:
                let t = (time * 0.7).truncatingRemainder(dividingBy: 1)
                let z = Text("z").font(.system(size: R * 0.42, weight: .bold)).foregroundColor(Color(cgColor: Self.visor).opacity(0.7 * (1 - t)))
                ctx.draw(z, at: CGPoint(x: w * 0.42 + R * 0.25 * t, y: -h * 0.55 - R * 0.6 * t))
            case .finished:
                let p = (time * 1.6).truncatingRemainder(dividingBy: 1)
                let s = R * (0.12 + 0.1 * sin(p * .pi))
                var star = Path()
                star.move(to: CGPoint(x: w * 0.5, y: -h * 0.5 - s))
                star.addLine(to: CGPoint(x: w * 0.5 + s * 0.3, y: -h * 0.5 - s * 0.3))
                star.addLine(to: CGPoint(x: w * 0.5 + s, y: -h * 0.5))
                star.addLine(to: CGPoint(x: w * 0.5 + s * 0.3, y: -h * 0.5 + s * 0.3))
                star.addLine(to: CGPoint(x: w * 0.5, y: -h * 0.5 + s))
                star.addLine(to: CGPoint(x: w * 0.5 - s * 0.3, y: -h * 0.5 + s * 0.3))
                star.addLine(to: CGPoint(x: w * 0.5 - s, y: -h * 0.5))
                star.addLine(to: CGPoint(x: w * 0.5 - s * 0.3, y: -h * 0.5 - s * 0.3))
                star.closeSubpath()
                ctx.fill(star, with: .color(Color(cgColor: Self.happy)))
            case .working, .thinking, .searching:
                // A worker at the bench: a tiny tool tapping on the right.
                if isMini {
                    let tap = abs(sin(time * 7)) * R * 0.12
                    ctx.fill(Path(roundedRect: CGRect(x: w * 0.42, y: -R * 0.1 - tap, width: R * 0.12, height: R * 0.42), cornerRadius: R * 0.05),
                             with: .color(Color(cgColor: Self.visor).opacity(0.75)))
                    ctx.fill(Path(roundedRect: CGRect(x: w * 0.36, y: -R * 0.28 - tap, width: R * 0.3, height: R * 0.18), cornerRadius: R * 0.05),
                             with: .color(Color(cgColor: Self.visor).opacity(0.75)))
                }
            default: break
            }
        }

        // Listening pulse ring
        if live && listening {
            let ring = Path(roundedRect: bodyRect.insetBy(dx: -R * 0.12, dy: -R * 0.12), cornerRadius: radius + R * 0.12)
            ctx.stroke(ring, with: .color(Color(cgColor: Self.listen).opacity(0.35 + 0.4 * listenLevel)), lineWidth: 2)
        }
    }

    /// States with their own motion or a held stare: the idle breath is off.
    private var isActiveState: Bool {
        switch state {
        case .working, .thinking, .searching: return true
        case .walking, .carrying, .watching, .scolding, .marching, .closing: return true
        case .strolling, .waiting: return true
        default: return false
        }
    }

    private func emoteEye() -> EyeShape {
        if let e = emote ?? permanentEmote {
            switch e {
            case .happy, .proud, .love: return .happy
            case .surprised, .listening: return .wide
            case .yawn: return .closed
            case .annoyed: return .flat
            case .wink: return .wink
            }
        }
        switch state {
        case .dizzy: return .spiral
        case .finished: return .happy
        case .sleeping: return .closed
        case .watching: return .wide
        case .thinking, .searching: return .pill
        default: return .pill
        }
    }
}
