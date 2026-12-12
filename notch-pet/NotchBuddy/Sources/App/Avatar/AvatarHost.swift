import SwiftUI
import AppKit

/// Owns one renderer and rebuilds it when the avatar kind changes in Settings.
@MainActor
final class AvatarBox: ObservableObject {
    private(set) var renderer: AvatarRenderer
    private var generation: Int
    let mini: Bool
    private let configure: ((AvatarRenderer) -> Void)?

    init(mini: Bool = false, configure: ((AvatarRenderer) -> Void)? = nil) {
        self.mini = mini
        self.configure = configure
        let reg = AvatarRegistry.shared
        renderer = reg.make(mini: mini)
        generation = reg.generation
        configure?(renderer)
    }

    /// Call from a view that observes `AvatarRegistry.shared`; swaps the renderer once per change.
    func sync() {
        let reg = AvatarRegistry.shared
        guard reg.generation != generation else { return }
        generation = reg.generation
        renderer = reg.make(mini: mini)
        configure?(renderer)
        objectWillChange.send()
    }
}

/// Hosts a SceneKit (or any NSView) renderer inside SwiftUI.
struct AvatarNativeView: NSViewRepresentable {
    let view: NSView
    func makeNSView(context: Context) -> NSView { view }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

/// The main character in the island (and the desktop companion, and the drag ghost).
/// Replaces upstream's BotCanvasView: same inputs, but every call goes through AvatarRenderer.
struct AvatarHost: View {
    @ObservedObject var state: AppState
    var particleOverhang: CGFloat = 0
    /// When set, overrides island-based eye-tracking (used by the desktop companion).
    var lookOriginOverride: (() -> CGPoint)? = nil
    /// Not drawn while true (e.g. the notch copy while the avatar is on the desktop).
    var paused: Bool = false
    /// Desktop companion: the controller owns the renderer and calls gestures on it.
    var external: AvatarRenderer? = nil

    @ObservedObject private var registry = AvatarRegistry.shared
    @ObservedObject private var marks = EffectBook.shared
    @StateObject private var box = AvatarBox()

    private var r: AvatarRenderer { external ?? box.renderer }

    var body: some View {
        let renderer = r
        let native = renderer.makeNativeView()   // renderers cache this view; see AvatarRenderer
        // The desktop companion (external renderer) runs even while the island is hidden.
        let pausedNow = external == nil ? (state.mode == .hidden || paused) : paused
        TimelineView(.animation(paused: pausedNow)) { timeline in
            let frame = timeline.date
            ZStack {
                Canvas { context, size in
                    _ = frame
                    feedInputs(renderer, size: size)
                    MochiFrameClock.advance(renderer)
                    if native == nil { renderer.draw(context: context, size: size) }
                }
                if let native { AvatarNativeView(view: native).allowsHitTesting(false) }
                // The anger marks by his head while he is cross. Not on a copy of him
                // that somebody else drives (the companion, the drag ghost).
                if external == nil {
                    AngerMarksLayer(count: pausedNow ? 0 : marks.marks.count(for: state.effectiveState), drop: particleOverhang / 2)
                }
            }
        }
        .onChange(of: registry.generation) { _, _ in
            box.sync()
            box.renderer.setState(state.effectiveState, force: true)
            box.renderer.setShowing(!pausedNow)
        }
        // A copy of him nobody can see stops drawing (the 3D view would go on by itself).
        .onChange(of: pausedNow, initial: true) { _, hidden in r.setShowing(!hidden) }
        .onChange(of: state.effectiveState) { _, newState in r.setState(newState) }
        .onChange(of: state.view) { oldView, newView in
            if state.mode == .expanded && newView == .upload {
                r.animateMorph(to: 1, duration: 550)
            } else if newView != .upload && newView != .uploading && r.morph > 0.01 {
                r.animateMorph(to: 0, duration: 550)
            }
        }
        .onChange(of: state.mode) { _, newMode in
            if newMode != .expanded { r.resetMorph() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .triggerEmote)) { notif in
            if let emote = notif.object as? BotEmote { r.triggerEmote(emote) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .triggerSlap)) { _ in r.slap() }
        .onReceive(NotificationCenter.default.publisher(for: .botBlink)) { _ in r.blink() }
        .onReceive(NotificationCenter.default.publisher(for: .botSetTgEs)) { notif in
            if let v = notif.object as? CGFloat { r.setEyeScaleTarget(v) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .botGulp)) { _ in r.gulp() }
        .onReceive(NotificationCenter.default.publisher(for: .botMorphTo)) { notif in
            if let target = notif.object as? CGFloat {
                r.animateMorph(to: target, duration: target > 0.5 ? 550 : 650)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .botGreet)) { _ in r.greet() }
        .onReceive(NotificationCenter.default.publisher(for: .avatarClip)) { notif in
            if let name = notif.object as? String { r.playClip(name) }
        }
        .onAppear {
            r.setState(state.effectiveState, force: true)
            r.setOutfit(outfitToShow(), animated: false)
        }
    }

    private func outfitToShow() -> Outfit {
        // The desktop companion is always the main character: always dressed.
        if external != nil { return state.resolvedOutfit }
        let isFocusMain = state.focusId == state.mainPillId || state.focusId == nil
        let show = isFocusMain || state.mode != .expanded
        return show ? state.resolvedOutfit : .none
    }

    /// Everything the renderer needs this frame, read from AppState (upstream's per-frame block).
    private func feedInputs(_ r: AvatarRenderer, size: CGSize) {
        let look = lookXY(state: state)
        r.lookX = look.x
        r.lookY = look.y
        r.particleOverhang = particleOverhang
        r.setMood(MachineVitals.shared.mood)
        r.setMouthOpen(state.fileDragOver ? 0.20 : 0)

        if state.showingPlanDetail {
            let hex = state.planDetailIsCodex
                ? CodexPlanGauge.color(state.codexPlanUsage)
                : ClaudePlanGauge.color(for: state.claudePlanUsage.flatMap { ClaudePlanGauge.dominantPct($0) })
            r.bodyColor = cgColorFromHex(hex)
        } else {
            r.bodyColor = (state.focusTask?.isIntegration == true) ? cgColorFromHex(state.focusTask!.color) : nil
        }
        r.setUpdateHint(false)

        // Music is gone (M9): the renderer's dance hook stays, never driven.
        r.setDancing(false)
        if r.supportsOutfits {
            r.setOutfit(outfitToShow(), animated: true)
        }

        // Voice is gone (M9): the renderer's listening hooks stay, never driven.
        r.setVoiceSubState(.none)
    }

    /// Where the avatar looks (the pointer), in -1…1 on both axes.
    private func lookXY(state: AppState) -> (x: CGFloat, y: CGFloat) {
        if let origin = lookOriginOverride?() {
            return (tanh((state.mousePosition.x - origin.x) / 260),
                    -tanh((state.mousePosition.y - origin.y) / 200))
        }
        let (islandW, islandH) = islandSize(mode: state.mode, view: state.view,
                                             progress: state.uploadProgress,
                                             nw: state.notchWidth, nh: state.notchHeight)
        let screen = IslandWindowController.islandScreen().frame
        let desktopTop = IslandWindowController.desktopTop
        let mouse = DesktopSpace.topDown(NSEvent.mouseLocation, desktopTop: desktopTop)
        func botPoint(islandH: CGFloat) -> CGPoint {
            let (botCx, botCy, _, _) = botPosition(mode: state.mode, view: state.view,
                                                    islandW: islandW, islandH: islandH,
                                                    uploadProgress: state.uploadProgress)
            return DesktopSpace.topDown(CGPoint(x: screen.midX - islandW / 2 + botCx,
                                                y: screen.maxY - botCy),
                                        desktopTop: desktopTop)
        }
        let botX = botPoint(islandH: islandH)
        let actualH: CGFloat = (state.mode == .expanded && state.view == .prompt)
            ? min(300, 240 + CGFloat(state.chatHistory.count) * 40)
            : islandH
        let botY = actualH == islandH ? botX : botPoint(islandH: actualH)
        return (tanh((mouse.x - botX.x) / 260),
                -tanh((mouse.y - botY.y) / 200))
    }
}

/// Mini avatar for agent pills and the compact grid. Replaces upstream's MiniBotCanvasView.
struct MiniAvatarHost: View {
    let task: AgentTask
    var isDancing: Bool = false
    @ObservedObject private var registry = AvatarRegistry.shared
    @StateObject private var box: AvatarBox
    @Environment(\.islandViewActive) private var viewActive

    init(task: AgentTask, isDancing: Bool = false) {
        self.task = task
        self.isDancing = isDancing
        let color = cgColorFromHex(task.color)
        _box = StateObject(wrappedValue: AvatarBox(mini: true) { $0.bodyColor = color })
    }

    var body: some View {
        let r = box.renderer
        TimelineView(.animation(paused: !viewActive)) { timeline in
            let frame = timeline.date
            Canvas { context, size in
                _ = frame
                r.setDancing(isDancing)
                MochiFrameClock.advance(r)
                r.draw(context: context, size: size)
            }
        }
        .onChange(of: registry.generation) { _, _ in box.sync(); applyTask(box.renderer) }
        .onChange(of: task.state) { _, newState in r.setState(newState) }
        .onChange(of: task.color) { _, newColor in r.bodyColor = cgColorFromHex(newColor) }
        .onAppear { applyTask(r) }
    }

    private func applyTask(_ r: AvatarRenderer) {
        r.bodyColor = cgColorFromHex(task.color)
        r.setState(task.state, force: true)
        if let emote = task.emote { r.setPermanentEmote(emote) }
        if let eye = task.miniEye { r.setPermanentEye(eye) }
    }
}

/// A small idle avatar with a fixed colour (the Flow pill, the share image).
struct IdleAvatarView: View {
    var colorHex: String? = "#F5F6F8"
    var active: Bool = true
    var animated: Bool = true
    @ObservedObject private var registry = AvatarRegistry.shared
    @StateObject private var box: AvatarBox

    init(colorHex: String? = "#F5F6F8", active: Bool = true, animated: Bool = true) {
        self.colorHex = colorHex
        self.active = active
        self.animated = animated
        let color: CGColor? = colorHex.flatMap { cgColorFromHex($0) }
        _box = StateObject(wrappedValue: AvatarBox(mini: true) { r in
            r.bodyColor = color
            r.setState(.idle, force: true)
        })
    }

    var body: some View {
        let r = box.renderer
        Group {
            if animated {
                TimelineView(.animation(paused: !active)) { timeline in
                    let frame = timeline.date
                    Canvas { context, size in
                        _ = frame
                        MochiFrameClock.advance(r)
                        r.draw(context: context, size: size)
                    }
                }
            } else {
                Canvas { context, size in r.draw(context: context, size: size) }
            }
        }
        .onChange(of: registry.generation) { _, _ in box.sync() }
    }
}
