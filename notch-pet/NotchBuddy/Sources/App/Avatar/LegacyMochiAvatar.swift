import AppKit
import SwiftUI

/// Upstream Coucou's Mochi, wrapped. Mochi's design is © Louis Raillé and is not part of what
/// Notch Pet ships by default; this renderer exists so the boundary can be checked against the
/// original and so nothing upstream breaks. Selected with `avatarKind = legacyMochi`.
@MainActor
final class LegacyMochiAvatar: AvatarRenderer {
    let kind: AvatarKind = .legacyMochi
    let engine = BotEngine()

    var isMini: Bool {
        get { engine.isMini }
        set { engine.isMini = newValue }
    }
    var bodyColor: CGColor? {
        get { engine.bodyColor }
        set { engine.bodyColor = newValue }
    }
    var particleOverhang: CGFloat {
        get { engine.particleOverhang }
        set { engine.particleOverhang = newValue }
    }
    /// Mochi draws in his square; the room round it is not his.
    var room: CGFloat = 0
    var supportsOutfits: Bool { true }
    var lookX: CGFloat {
        get { engine.lookX }
        set { engine.lookX = newValue }
    }
    var lookY: CGFloat {
        get { engine.lookY }
        set { engine.lookY = newValue }
    }
    var morph: CGFloat { engine.morph }

    func setMouthOpen(_ fraction: CGFloat) {
        if engine.morph > 0.3 {
            engine.slotHTarget = fraction
        } else {
            engine.slotHTarget = 0
            if engine.morph < 0.05 { engine.slotH = 0; engine.slotHVel = 0 }
        }
    }
    func animateMorph(to target: CGFloat, duration: CGFloat) {
        engine.anim("morph", keys: [TweenKey(target: target, duration: duration, ease: Ease.inOut)])
    }
    func resetMorph() {
        engine.tweens.removeValue(forKey: "morph")
        engine.locks.remove("morph")
        engine.morph = 0
    }
    func setDancing(_ on: Bool) { engine.setDancing(on) }
    func setMood(_ mood: MochiMood) { engine.moodTarget = mood }
    func setOutfit(_ outfit: Outfit, animated: Bool) { engine.setOutfit(outfit, animated: animated) }
    func setUpdateHint(_ on: Bool) { engine.setUpdateHint(on) }
    func setListening(level: CGFloat, hasWords: Bool) {
        engine.listeningLevel += (level - engine.listeningLevel) * 0.12
        engine.listeningHasWords = hasWords
    }
    func setVoiceSubState(_ sub: BotVoiceSubState) {
        if engine.voiceSubState != sub { engine.voiceSubState = sub }
    }
    func setEyeScaleTarget(_ v: CGFloat) { engine.tgEs = v }

    func setState(_ state: BotState, force: Bool) { engine.setState(state.nearestForMochi, force: force) }
    func setPermanentEmote(_ emote: BotEmote?) { engine.setPermanentEmote(emote) }
    func setPermanentEye(_ eye: EyeShape?) {
        engine.permanentEye = eye
        engine.eyeOverride = eye
        engine.eyeOverrideUntil = eye == nil ? 0 : .greatestFiniteMagnitude
    }

    func triggerEmote(_ emote: BotEmote, duration: Double, silent: Bool) {
        engine.triggerEmote(emote, duration: duration, silent: silent)
    }
    func blink() { engine.blink() }
    func squash() { engine.squash() }
    func playClip(_ name: String) {}
    func gulp() { engine.gulp() }
    func slap() { engine.slap() }
    func greet() { engine.greet() }
    func interruptGreet() { engine.interruptGreet() }
    func doRoll(duration: CGFloat, turns: CGFloat) { engine.doRoll(duration: duration, turns: turns) }
    func enterListening() { engine.enterListening() }
    func exitListening(hadCommand: Bool) { engine.exitListening(hadCommand: hadCommand) }
    func enterVoiceCompact() { engine.enterVoiceCompact() }
    func exitVoiceCompact() { engine.exitVoiceCompact() }

    func update(dt: Double) { engine.update(dt: dt) }

    /// The full Mochi: dance offset, hands, outfit, body, particles and badge. When Mochi wears
    /// an outfit and rolls, body and accessories turn together around the body centre;
    /// particles and badge stay upright.
    func draw(context: GraphicsContext, size: CGSize) {
        var ctx = context
        engine.applyDance(&ctx, size: size)
        if engine.outfit != .none && engine.outfitPresence > 0.05 && abs(engine.roll) > 0.001 {
            let center = engine.bodyCenter(size: size)
            var rigid = ctx
            rigid.translateBy(x: center.x, y: center.y)
            rigid.rotate(by: .radians(engine.roll))
            rigid.translateBy(x: -center.x, y: -center.y)
            engine.drawHandsBehind(context: rigid, size: size)
            engine.drawOutfitBehind(context: rigid, size: size)
            engine.draw(context: rigid, size: size)
            engine.drawOutfitFront(context: rigid, size: size)
        } else {
            engine.drawHandsBehind(context: ctx, size: size)
            engine.drawOutfitBehind(context: ctx, size: size)
            engine.draw(context: ctx, size: size)
            engine.drawOutfitFront(context: ctx, size: size)
        }
        engine.drawHandsAndExtras(context: ctx, size: size)
    }
    func bodyCenter(size: CGSize) -> CGPoint { engine.bodyCenter(size: size) }

    /// Mochi's stills are drawn by the upload and greeting canvases themselves
    /// (`UploadCanvasView.drawMochi`, `GreetingCanvasView`); nothing to do here.
    func drawStill(context: inout GraphicsContext, pose: AvatarPose) {}
    func makeNativeView() -> NSView? { nil }
}

private extension BotState {
    /// Mochi was drawn before the desk and manager states existed.
    var nearestForMochi: BotState {
        switch self {
        case .walking, .carrying, .strolling: return .working
        case .waiting:            return .searching
        case .watching:           return .idle
        case .suspicious:         return .searching
        case .scolding, .marching, .closing: return .error
        default:                  return self
        }
    }
}
