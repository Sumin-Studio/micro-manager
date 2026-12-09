import AvatarKit
import SwiftUI

/// The workbench: the model on a small platform, one clip at a time, and every number
/// that is set by eye. Then his effects, the same way.
///
/// What is changed here is saved at once and shows on him in the notch and on the desk.
struct StudioPage: View {
    @ObservedObject var router: HubRouter
    @StateObject private var stage = StudioStage()
    @ObservedObject private var registry = AvatarRegistry.shared
    @Environment(\.hubVisible) private var visible

    var body: some View {
        HubScrollPage(page: .studio) {
            platform
            if stage.coverage != nil {
                clips
                StudioClipNumbers(stage: stage)
                numbers
                StudioHits(stage: stage)
                StudioMoves(stage: stage)
                StudioLight(stage: stage)
                StudioRig(stage: stage)
            }
            StudioMarks()
            StudioEffects()
        }
        .onAppear {
            stage.load()
            if visible { stage.start() }
        }
        .onDisappear { stage.stop() }
        .onChange(of: visible) { _, on in
            if on { stage.start() } else { stage.stop() }
        }
        .onChange(of: registry.generation) { _, _ in stage.load() }
    }

    // MARK: The platform

    private var platform: some View {
        VStack(alignment: .leading, spacing: 8) {
            HubLabel("On the platform")
            HubCard {
                HStack(alignment: .top, spacing: 18) {
                    StudioSceneView(view: stage.view)
                        .frame(width: StudioStage.side, height: StudioStage.side)
                        .background(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).fill(NotchTheme.pill))
                        .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).strokeBorder(NotchTheme.rule, lineWidth: 0.5))
                    VStack(alignment: .leading, spacing: 12) {
                        about
                        if stage.coverage != nil {
                            StudioTransport(stage: stage, clock: stage.clock)
                            StudioSlider(title: "Speed of this clip", value: stage.speed, range: Tuning.speedRange,
                                         words: { String(format: "%.2f×", $0) }, plain: 1, stacked: true) { stage.setSpeed($0) }
                                .disabled(stage.showing == nil)
                            HubDivider()
                            picker("Facing", StudioFacing.allCases, stage.facing, title: \.title) { stage.facing = $0 }
                            picker("Eyes", StudioGaze.allCases, stage.gaze, title: \.rawValue) { stage.gaze = $0 }
                            HStack(spacing: 6) {
                                Text("View").font(.plex(size: 11.5)).foregroundColor(NotchTheme.muted).frame(width: 52, alignment: .leading)
                                HubChip(title: "From above", selected: !stage.straightOn) { stage.aim() }
                                HubChip(title: "As in the notch", selected: stage.straightOn) { stage.aim(straightOn: true) }
                            }
                            Text("Drag in the picture to walk round him.")
                                .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder private var about: some View {
        if let file = stage.file {
            VStack(alignment: .leading, spacing: 3) {
                Text(stage.coverage.map { "\(file): \($0.found) of \($0.wanted) clips" } ?? file)
                    .font(.plex(size: 12.5, weight: .medium))
                if let problem = stage.problem {
                    Text("It could not be read. \(problem)")
                        .font(.plex(size: 11)).foregroundColor(NotchTheme.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if registry.kind != .scene {
                    Text("The avatar in use is not the 3D model, so nothing here shows on him yet. Switch on the Avatar page.")
                        .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("No 3D model yet")
                    .font(.plex(size: 12.5, weight: .medium))
                Text("Pick one on the Avatar page. The stand-in octopus is avatar/blender/export/octopus.usdz in the project folder.")
                    .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Open Avatar") { router.page = .avatar }
                    .buttonStyle(HubButtonStyle(small: true))
            }
        }
    }

    private func picker<Choice: Identifiable & Equatable>(_ label: String, _ choices: [Choice], _ chosen: Choice,
                                                         title: KeyPath<Choice, String>, pick: @escaping (Choice) -> Void) -> some View {
        HStack(spacing: 6) {
            Text(label).font(.plex(size: 11.5)).foregroundColor(NotchTheme.muted).frame(width: 52, alignment: .leading)
            HubWrap(spacing: 6) {
                ForEach(choices) { choice in
                    HubChip(title: choice[keyPath: title], selected: choice == chosen) { pick(choice) }
                }
            }
        }
    }

    // MARK: The clips

    private var clips: some View {
        VStack(alignment: .leading, spacing: 8) {
            HubLabel("His animations")
            HubCard {
                clipRow("Loops, for as long as a state lasts", loops: true)
                HubDivider()
                clipRow("Played once, on top of a loop", loops: false)
                if stage.isOneShot {
                    picker("Under it", (stage.coverage?.rows ?? []).filter { $0.loops && $0.status == .found }.map { Named(name: $0.name) },
                           Named(name: stage.under), title: \.name) { stage.under = $0.name }
                }
                HubDivider()
                Text(clipWords)
                    .font(.plex(size: 11.5)).foregroundColor(NotchTheme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private struct Named: Identifiable, Equatable {
        let name: String
        var id: String { name }
    }

    private func clipRow(_ label: String, loops: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label).font(.plex(size: 11.5)).foregroundColor(NotchTheme.muted)
            HubWrap(spacing: 6) {
                ForEach((stage.coverage?.rows ?? []).filter { $0.loops == loops }) { row in
                    HubChip(title: chipTitle(row), selected: stage.clip == row.name, accent: true) { stage.select(row.name) }
                        .opacity(row.status == .found ? 1 : 0.55)
                }
            }
        }
    }

    private func chipTitle(_ row: Coverage.Row) -> String {
        guard stage.tuning.speeds[row.name] != nil else { return row.name }
        return row.name + String(format: " %.2f×", stage.tuning.speed(of: row.name))
    }

    /// What the clip picked is for, and what the model does about it.
    private var clipWords: String {
        guard let row = stage.coverage?.rows.first(where: { $0.name == stage.clip }) else { return "" }
        var words = "\(row.name): \(row.playsFor)."
        switch row.status {
        case .found: break
        case .standIn(let other): words += " The model has no clip of this name, so \(other) plays in its place."
        case .missing:
            words += row.loops ? " The model has no clip of this name. He holds still."
                               : " The model has no clip of this name. The app's own small motion plays in its place, in the notch and on the desk."
        }
        return words
    }

    // MARK: The numbers

    private var numbers: some View {
        VStack(alignment: .leading, spacing: 8) {
            HubLabel("Everywhere he shows")
            HubCard {
                StudioSlider(title: "Size", value: stage.tuning.size, range: Tuning.sizeRange,
                             words: { String(format: "%.0f%% of the width", $0 * 100) }, plain: Tuning().size) { new in stage.tune { $0.size = new } }
                StudioSlider(title: "Lift", value: stage.tuning.lift, range: Tuning.liftRange,
                             words: { String(format: "%+.0f%% of his size", $0 * 100) }, plain: Tuning().lift) { new in stage.tune { $0.lift = new } }
                StudioSlider(title: "Turn to walk", value: stage.tuning.turn, range: Tuning.turnRange,
                             words: { String(format: "%.0f°", $0) }, plain: Tuning().turn) { new in stage.tune { $0.turn = new } }
                StudioSlider(title: "Eyes across", value: stage.tuning.lookAcross, range: Tuning.lookRange,
                             words: { String(format: "%.0f°", $0) }, plain: Tuning().lookAcross) { new in stage.tune { $0.lookAcross = new } }
                StudioSlider(title: "Eyes up", value: stage.tuning.lookUp, range: Tuning.lookRange,
                             words: { String(format: "%.0f°", $0) }, plain: Tuning().lookUp) { new in stage.tune { $0.lookUp = new } }
                StudioSlider(title: "Fade", value: stage.tuning.fade, range: Tuning.fadeRange,
                             words: { String(format: "%.2f s", $0) }, plain: Tuning().fade) { new in stage.tune { $0.fade = new } }
                HubDivider()
                Text("Size and lift show on him in the notch and on the desk as you drag. Turn and eyes show here too: pick a facing or a look above. Fade is how long one loop takes to give way to the next: it shows on him, not here, where a clip can be stopped.")
                    .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if let file = stage.tuningFile {
                    Text("Kept in \(file.path)")
                        .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: - Play, pause, step

/// Drawn again on every frame, so it is kept small.
private struct StudioTransport: View {
    @ObservedObject var stage: StudioStage
    @ObservedObject var clock: StudioClock

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button(clock.playing ? "Pause" : "Play") { clock.playing.toggle() }
                    .buttonStyle(HubButtonStyle(primary: true, small: true))
                Button("Back a frame") { stage.step(-1) }
                    .buttonStyle(HubButtonStyle(small: true))
                Button("On a frame") { stage.step(1) }
                    .buttonStyle(HubButtonStyle(small: true))
            }
            Slider(value: Binding(get: { clock.time }, set: { clock.playing = false; stage.show($0) }),
                   in: 0...max(stage.length, 0.01))
                .controlSize(.small)
                .tint(NotchTheme.ink)
            Text(readout)
                .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
        }
        .disabled(stage.showing == nil)
    }

    private var readout: String {
        guard let showing = stage.showing else { return "Nothing to play for \(stage.clip)" }
        let frames = max(1, Int((stage.length * stage.framesPerSecond).rounded()))
        let frame = min(frames, Int((clock.time * stage.framesPerSecond).rounded()) + 1)
        let name = showing == stage.clip ? showing : "\(showing), in place of \(stage.clip)"
        let lands = stage.marks.isEmpty ? "" : "  ·  lands at " + stage.marks.map { String(format: "%.2f", $0.at) }.joined(separator: ", ") + " s"
        return String(format: "%@  ·  %.2f of %.2f s  ·  frame %d of %d", name, clock.time, stage.length, frame, frames) + lands
    }
}

/// A number set by dragging: its name, the slider, what it is now, and a way back.
struct StudioSlider: View {
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    let words: (Double) -> String
    /// The value it came with.
    let plain: Double
    /// For a narrow column: the name and the value on one line, the slider under them.
    var stacked = false
    let set: (Double) -> Void

    var body: some View {
        if stacked {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(title).font(.plex(size: 12)).foregroundColor(NotchTheme.ink)
                    Text(words(value)).font(.plex(size: 11.5)).foregroundColor(NotchTheme.inkSoft)
                    Spacer(minLength: 0)
                    Button("Reset") { set(plain) }
                        .buttonStyle(HubButtonStyle(small: true))
                        .opacity(abs(value - plain) < 0.0001 ? 0.35 : 1)
                }
                Slider(value: Binding(get: { value }, set: set), in: range)
                    .controlSize(.small)
                    .tint(NotchTheme.ink)
            }
        } else {
            row
        }
    }

    private var row: some View {
        HStack(spacing: 10) {
            Text(title).font(.plex(size: 12)).foregroundColor(NotchTheme.ink).frame(width: 96, alignment: .leading)
            Slider(value: Binding(get: { value }, set: set), in: range)
                .controlSize(.small)
                .tint(NotchTheme.ink)
            Text(words(value))
                .font(.plex(size: 11.5)).foregroundColor(NotchTheme.inkSoft)
                .frame(width: 128, alignment: .leading)
            Button("Reset") { set(plain) }
                .buttonStyle(HubButtonStyle(small: true))
                .opacity(abs(value - plain) < 0.0001 ? 0.35 : 1)
        }
    }
}

// MARK: - Anger marks

/// The anime anger marks by his head while he is cross: what they look like, throbbing,
/// and everything about them.
private struct StudioMarks: View {
    @ObservedObject private var book = EffectBook.shared
    @Environment(\.hubVisible) private var visible
    @State private var dark = false
    @State private var from = Date()

    private var marks: AngerMarks { book.marks }
    private static let plain = AngerMarks()

    private func change(_ edit: (inout AngerMarks) -> Void) {
        var next = marks
        edit(&next)
        book.set(next)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HubLabel("His anger marks")
            HubCard {
                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        TimelineView(.animation(minimumInterval: 1 / 24, paused: !visible)) { line in
                            StudioMarksPicture(marks: marks, time: line.date.timeIntervalSince(from).truncatingRemainder(dividingBy: 4))
                        }
                        .frame(width: 400, height: 170)
                        .background(dark ? Color.black : Color(white: 0.42))
                        .clipShape(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous))
                        HStack(spacing: 0) {
                            ForEach(["Tells you off", "Marches over", "Shuts it"], id: \.self) { title in
                                Text(title).font(.plex(size: 11)).foregroundColor(NotchTheme.muted).frame(maxWidth: .infinity)
                            }
                        }
                        .frame(width: 400)
                        HStack(spacing: 6) {
                            HubChip(title: marks.on ? "On" : "Off", selected: marks.on, accent: true) { change { $0.on.toggle() } }
                            Button("Pop in") { from = Date() }
                                .buttonStyle(HubButtonStyle(small: true))
                                .fixedSize()
                            Button("As they came") { book.set(AngerMarks()) }
                                .buttonStyle(HubButtonStyle(small: true))
                                .fixedSize()
                                .opacity(marks == Self.plain ? 0.35 : 1)
                            Spacer(minLength: 0)
                            HubChip(title: "Desk", selected: !dark) { dark = false }.fixedSize()
                            HubChip(title: "Notch", selected: dark) { dark = true }.fixedSize()
                        }
                        .frame(width: 400)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("They sit by his head for as long as he is cross, in the notch and out on the desk, and go where he goes. The crosser he is, the more there are.")
                            .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 14) {
                            well("Mark", marks.colour) { new in change { $0.colour = new } }
                            well("Its line", marks.edgeColour) { new in change { $0.edgeColour = new } }
                        }
                        StudioSlider(title: "At most", value: marks.most, range: AngerMarks.mostRange,
                                     words: { $0 < 1.5 ? "one" : $0 < 2.5 ? "two" : "three" }, plain: Self.plain.most, stacked: true) { new in change { $0.most = new.rounded() } }
                    }
                }
                HubDivider()
                StudioSlider(title: "Size", value: marks.size, range: AngerMarks.sizeRange,
                             words: { String(format: "%.0f%% of his body", $0 * 100) }, plain: Self.plain.size) { new in change { $0.size = new } }
                StudioSlider(title: "Thickness", value: marks.thick, range: AngerMarks.thickRange,
                             words: { String(format: "%.0f%% of the mark", $0 * 100) }, plain: Self.plain.thick) { new in change { $0.thick = new } }
                StudioSlider(title: "Strokes apart", value: marks.gap, range: AngerMarks.gapRange,
                             words: { String(format: "%.0f%% of the mark", $0 * 100) }, plain: Self.plain.gap) { new in change { $0.gap = new } }
                StudioSlider(title: "Bend", value: marks.bend, range: AngerMarks.bendRange,
                             words: { $0 < 0.03 ? "sharp corners" : String(format: "%.0f%% round", $0 * 100) }, plain: Self.plain.bend) { new in change { $0.bend = new } }
                StudioSlider(title: "Line round it", value: marks.edge, range: AngerMarks.edgeRange,
                             words: { $0 < 0.003 ? "none" : String(format: "%.0f%% of the mark", $0 * 100) }, plain: Self.plain.edge) { new in change { $0.edge = new } }
                HubDivider()
                StudioSlider(title: "Where", value: marks.angle, range: AngerMarks.angleRange,
                             words: { String(format: "%+.0f° from the top", $0) }, plain: Self.plain.angle) { new in change { $0.angle = new } }
                StudioSlider(title: "How far out", value: marks.out, range: AngerMarks.outRange,
                             words: { String(format: "%.2f (1 = edge)", $0) }, plain: Self.plain.out) { new in change { $0.out = new } }
                StudioSlider(title: "Tilt", value: marks.tilt, range: AngerMarks.tiltRange,
                             words: { String(format: "%+.0f°", $0) }, plain: Self.plain.tilt) { new in change { $0.tilt = new } }
                HubDivider()
                StudioSlider(title: "Throb", value: marks.throb, range: AngerMarks.throbRange,
                             words: { $0 < 0.005 ? "still" : String(format: "%.0f%%", $0 * 100) }, plain: Self.plain.throb) { new in change { $0.throb = new } }
                StudioSlider(title: "Beats", value: marks.beat, range: AngerMarks.beatRange,
                             words: { String(format: "%.1f a second", $0) }, plain: Self.plain.beat) { new in change { $0.beat = new } }
                StudioSlider(title: "Redrawn", value: marks.steps, range: AngerMarks.stepsRange,
                             words: { String(format: "%.0f times a second", $0) }, plain: Self.plain.steps) { new in change { $0.steps = new } }
                HubDivider()
                Text("Changes are saved as you make them, and show on him the next time he is cross. The dots stand in for him, close in.")
                    .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func well(_ label: String, _ paint: Paint, set: @escaping (Paint) -> Void) -> some View {
        HStack(spacing: 5) {
            ColorPicker(label, selection: Binding(get: { paint.color }, set: { set(Paint($0)) }), supportsOpacity: false)
                .labelsHidden()
            Text(label).font(.plex(size: 11.5)).foregroundColor(NotchTheme.ink)
        }
    }
}

/// Three stand-ins for him, with the marks he has when he tells you off, marches over
/// and shuts it. `time` is how long he has been cross.
struct StudioMarksPicture: View {
    let marks: AngerMarks
    let time: Double
    var calm = false

    var body: some View {
        Canvas { context, size in
            let radius = size.height * 0.22
            for index in 0..<3 {
                let middle = CGPoint(x: size.width * (CGFloat(index) + 0.47) / 3, y: size.height * 0.6)
                let dot = CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: dot), with: .color(Color(white: 0.16)))
                let count = marks.on ? min(index + 1, Int(marks.most)) : 0
                AngerMarkArt.draw(marks, times: AngerMarkArt.times(count: count, at: time), calm: calm,
                                  body: middle, radius: radius, context: context)
            }
        }
    }
}

// MARK: - Effects

/// One effect at a time: what it looks like at any moment of it, and everything about it.
private struct StudioEffects: View {
    @ObservedObject private var book = EffectBook.shared
    @ObservedObject private var manager = ManagerHost.shared
    @Environment(\.hubVisible) private var visible
    @State private var moment = Moment.scold
    @State private var time = 0.6
    @State private var playingFrom: Date?
    /// How fast the preview plays: 1 is as fast as on the screen.
    @State private var speed = 1.0
    @State private var onDesk = false
    @State private var fonts: [EffectFonts.Face] = []

    private var effect: Effect { book[moment] }

    /// An effect's height is so many times the room he takes, and that room is this share
    /// of his own size (see `EffectOverlay`): out on the desk he is 80 points, so 36.
    private static let him = 0.45
    private static let body = 36.0

    private func change(_ edit: (inout Effect) -> Void) {
        var next = effect
        edit(&next)
        book.set(next, for: moment)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HubLabel("His effects")
            HubCard {
                StudioSlider(title: "All of them", value: book.scale, range: EffectBook.scaleRange,
                             words: { String(format: "%.1f× his size", $0 * Self.him) }, plain: EffectBook.plainScale) { new in book.scale = new }
                Text("How big every effect is next to him. Each one is sized from him, not from the screen, so it stays round him wherever he is, in the notch or walking about on the desk. Every size further down is a share of this.")
                    .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                HubDivider()
                HubWrap(spacing: 6) {
                    ForEach(Moment.allCases) { one in
                        HubChip(title: one.title + (book.isChanged(one) ? " *" : ""), selected: one == moment, accent: true) {
                            moment = one
                            playingFrom = nil
                            time = min(0.6, book[one].seconds * 0.5)
                        }
                    }
                }
                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        preview
                            .frame(width: 400, height: 250)
                            .background(Color(white: 0.42))
                            .clipShape(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous))
                        HStack(spacing: 6) {
                            Button(playingFrom == nil ? "Play" : "Stop") { playingFrom = playingFrom == nil ? Date() : nil }
                                .buttonStyle(HubButtonStyle(primary: true, small: true))
                            Button("Show on screen") { manager.tryEffect(moment) }
                                .buttonStyle(HubButtonStyle(small: true))
                            Button("As it came") { book.reset(moment) }
                                .buttonStyle(HubButtonStyle(small: true))
                                .opacity(book.isChanged(moment) ? 1 : 0.35)
                        }
                        HStack(spacing: 6) {
                            Text("Speed").font(.plex(size: 11)).foregroundColor(NotchTheme.muted).fixedSize()
                            ForEach([1.0, 0.5, 0.25, 0.1], id: \.self) { one in
                                HubChip(title: one == 1 ? "Full speed" : one == 0.5 ? "Half" : one == 0.25 ? "Quarter" : "Tenth",
                                        selected: speed == one) { speed = one }
                                    .fixedSize()
                            }
                        }
                        HStack(spacing: 6) {
                            Button("Back a frame") { step(-1) }
                                .buttonStyle(HubButtonStyle(small: true))
                            Slider(value: Binding(get: { min(max(time, 0), effect.seconds) }, set: { playingFrom = nil; time = $0 }),
                                   in: 0...effect.seconds)
                                .controlSize(.small)
                                .tint(NotchTheme.ink)
                            Button("On a frame") { step(1) }
                                .buttonStyle(HubButtonStyle(small: true))
                        }
                        .frame(width: 400)
                        Text(time < 0
                             ? "Before it lands: he is winding up."
                             : String(format: "Frame %d. %.2f of %.2f s. He speaks at %.2f s.", Int(min(time, effect.seconds) * 24) + 1, min(time, effect.seconds), effect.seconds, effect.talk))
                            .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                        HStack(spacing: 6) {
                            Text("The dot is him, in the").font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                            HubChip(title: "Notch", selected: !onDesk) { onDesk = false }
                            HubChip(title: "Desk", selected: onDesk) { onDesk = true }
                        }
                        Text("The picture is close in on him. \"Show on screen\" plays it at its real size.")
                            .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                    }
                    words
                }
                HubDivider()
                strip
                HubDivider()
                lettering
                HubDivider()
                colours
                HubDivider()
                StudioSlider(title: "Size", value: effect.size, range: Effect.sizeRange,
                             words: { String(format: "%.0f%% of his size, %.0f pt", $0 * book.scale * Self.him * 100, $0 * book.scale * Self.body) },
                             plain: Effect.plain(moment).size) { new in change { $0.size = new } }
                StudioSlider(title: "Under it size", value: effect.smallSize, range: Effect.smallSizeRange,
                             words: { String(format: "%.0f%% of the big word", $0 * 100) }, plain: Effect.plain(moment).smallSize) { new in change { $0.smallSize = new } }
                StudioSlider(title: "Spreads", value: effect.reach, range: Effect.reachRange,
                             words: { String(format: "%.1f× his size", $0 * book.scale * Self.him) }, plain: Effect.plain(moment).reach) { new in change { $0.reach = new } }
                StudioSlider(title: "Tilt", value: effect.tilt, range: Effect.tiltRange,
                             words: { String(format: "%+.0f°", $0) }, plain: Effect.plain(moment).tilt) { new in change { $0.tilt = new } }
                StudioSlider(title: "Shake", value: effect.shake, range: Effect.shakeRange,
                             words: { String(format: "%.0f%%", $0 * 100) }, plain: Effect.plain(moment).shake) { new in change { $0.shake = new } }
                StudioSlider(title: "Whitens", value: effect.wash, range: Effect.washRange,
                             words: { String(format: "%.0f%%", $0 * 100) }, plain: Effect.plain(moment).wash) { new in change { $0.wash = new } }
                StudioSlider(title: "Stays for", value: effect.seconds, range: Effect.secondsRange,
                             words: { String(format: "%.2f s", $0) }, plain: Effect.plain(moment).seconds) { new in change { $0.seconds = new } }
                StudioSlider(title: "Speaks after", value: effect.talk, range: Effect.talkRange,
                             words: { String(format: "%.2f s", $0) }, plain: Effect.plain(moment).talk) { new in change { $0.talk = new } }
                HubDivider()
                hit
                HubDivider()
                Text(manager.bigEffects
                     ? "Changes are saved as you make them. The burst comes out of him wherever he is, and thins away to nothing. \"Show on screen\" plays it for real."
                     : "Big effects are switched off on the Manager page, so he does not play these by himself. \"Show on screen\" still does.")
                    .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// What makes the effect a hit: the impact frames and what flies out of where it lands.
    @ViewBuilder private var hit: some View {
        let plain = Effect.plain(moment)
        Text("As a hit").font(.plex(size: 12, weight: .medium)).foregroundColor(NotchTheme.ink)
        StudioSlider(title: "Impact frames", value: Double(effect.frames), range: 0...4,
                     words: { $0 < 0.5 ? "none" : String(format: "%.0f, %.0f ms", $0, $0 / 24 * 1000) }, plain: Double(plain.frames)) { new in
            change { $0.frames = Int(new.rounded()) }
        }
        HStack(spacing: 8) {
            Text("Their order").font(.plex(size: 12)).foregroundColor(NotchTheme.ink).frame(width: 96, alignment: .leading)
            HubField(placeholder: "wbc", text: Binding(get: { effect.order }, set: { new in change { $0.order = new } }))
                .frame(width: 110)
            Text("One letter a frame: w is white, b is black, c is the word's colour.")
                .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
            Spacer(minLength: 0)
        }
        StudioSlider(title: "Their black", value: effect.dark, range: Effect.darkRange,
                     words: { String(format: "%.0f%%", $0 * 100) }, plain: plain.dark) { new in change { $0.dark = new } }
        StudioSlider(title: "Spark", value: effect.spark, range: Effect.sparkRange,
                     words: { $0 < 0.005 ? "none" : String(format: "%.0f%% of his size", $0 * book.scale * Self.him * 100) }, plain: plain.spark) { new in change { $0.spark = new } }
        StudioSlider(title: "Ring", value: effect.ring, range: Effect.ringRange,
                     words: { $0 < 0.005 ? "none" : String(format: "%.0f%%", $0 * 100) }, plain: plain.ring) { new in change { $0.ring = new } }
        Text("Impact frames are the first frames of the effect, one 24th of a second each, in two tones and nothing between: white, then black, then the colour, with fat spikes, lines and the spark in the opposite tone, all pointing at where it landed. See them one at a time under Frame by frame. Shake kicks everything up and down while a hit lands. When he shuts a tab the screen round him also dims while his arms go up, as far as Their black says: that part only shows on the screen, with \"Show on screen\".")
            .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The letters: bubble print. How fat, how wide, how close, and how they wiggle.
    @ViewBuilder private var lettering: some View {
        let plain = Effect.plain(moment)
        // Each as a share of the letters' height.
        let share: (Double) -> String = { String(format: "%.1f%%", $0 * 100) }
        Text("The letters").font(.plex(size: 12, weight: .medium)).foregroundColor(NotchTheme.ink)
        HStack(spacing: 8) {
            Text("Font").font(.plex(size: 12)).foregroundColor(NotchTheme.ink).frame(width: 96, alignment: .leading)
            Menu {
                Button("Blocky (Hiragino Sans W9)") { change { $0.font = Effect.blockFont } }
                Button("Round (Hiragino Maru Gothic)") { change { $0.font = Effect.roundFont } }
                Divider()
                ForEach(fonts) { face in
                    Button(face.title) { change { $0.font = face.name } }
                }
            } label: {
                HubMenuLabel(text: fontTitle)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            Text(fonts.isEmpty ? "Looking for the fonts on this Mac that can draw these letters." : "\(fonts.count) fonts on this Mac can draw these letters.")
                .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
            Spacer(minLength: 0)
        }
        .task(id: effect.words + effect.small + effect.mark) {
            let text = effect.words + effect.small + effect.mark
            fonts = await Task.detached { EffectFonts.drawing(text) }.value
        }
        StudioSlider(title: "Swell", value: effect.puff, range: Effect.puffRange,
                     words: { $0 < 0.001 ? "none" : share($0) }, plain: plain.puff) { new in change { $0.puff = new } }
        StudioSlider(title: "Wide", value: effect.wide, range: Effect.wideRange,
                     words: { String(format: "%.0f%%", $0 * 100) }, plain: plain.wide) { new in change { $0.wide = new } }
        StudioSlider(title: "Lean", value: effect.slant, range: Effect.slantRange,
                     words: { String(format: "%+.0f°", $0) }, plain: plain.slant) { new in change { $0.slant = new } }
        StudioSlider(title: "Close together", value: effect.close, range: Effect.closeRange,
                     words: { $0 < 0 ? String(format: "apart by %.0f%%", -$0 * 100) : String(format: "over by %.0f%%", $0 * 100) },
                     plain: plain.close) { new in change { $0.close = new } }
        StudioSlider(title: "Top row", value: min(effect.topRow, Double(max(1, effect.words.count - 1))), range: 0...Double(max(1, effect.words.count - 1)),
                     words: { $0 < 0.5 ? "all in one row" : $0 < 1.5 ? "1 letter" : String(format: "%.0f letters", $0) }, plain: plain.topRow) { new in change { $0.topRow = new.rounded() } }
        StudioSlider(title: "Rows step", value: effect.rowStep, range: Effect.rowStepRange,
                     words: { $0 < 0 ? String(format: "left by %.0f%%", -$0 * 100) : String(format: "right by %.0f%%", $0 * 100) },
                     plain: plain.rowStep) { new in change { $0.rowStep = new } }
        StudioSlider(title: "Rows apart", value: effect.rowGap, range: Effect.rowGapRange,
                     words: { $0 < 0 ? String(format: "over by %.0f%%", -$0 * 100) : String(format: "apart by %.0f%%", $0 * 100) },
                     plain: plain.rowGap) { new in change { $0.rowGap = new } }
        StudioSlider(title: "Row 2 size", value: effect.rowSize, range: Effect.rowSizeRange,
                     words: { String(format: "%.0f%%", $0 * 100) }, plain: plain.rowSize) { new in change { $0.rowSize = new } }
        StudioSlider(title: "Line", value: effect.outlineWidth, range: Effect.outlineWidthRange,
                     words: { $0 < 0.001 ? "none" : share($0) }, plain: plain.outlineWidth) { new in change { $0.outlineWidth = new } }
        StudioSlider(title: "Bulge 1", value: effect.band1Width, range: Effect.bandWidthRange,
                     words: { $0 < 0.001 ? "none" : share($0) }, plain: plain.band1Width) { new in change { $0.band1Width = new } }
        StudioSlider(title: "Bulge 2", value: effect.band2Width, range: Effect.bandWidthRange,
                     words: { $0 < 0.001 ? "none" : share($0) }, plain: plain.band2Width) { new in change { $0.band2Width = new } }
        StudioSlider(title: "Bulge 3", value: effect.band3Width, range: Effect.bandWidthRange,
                     words: { $0 < 0.001 ? "none" : share($0) }, plain: plain.band3Width) { new in change { $0.band3Width = new } }
        StudioSlider(title: "Bulges step", value: effect.bandShift, range: Effect.bandShiftRange,
                     words: { $0 < 0.001 ? "none" : share($0) }, plain: plain.bandShift) { new in change { $0.bandShift = new } }
        StudioSlider(title: "Rays", value: effect.rays, range: Effect.raysRange,
                     words: { $0 < 0.005 ? "none" : String(format: "%.0f%%", $0 * 100) }, plain: plain.rays) { new in change { $0.rays = new } }
        StudioSlider(title: "Rays fade", value: effect.raysSoft, range: Effect.raysSoftRange,
                     words: { String(format: "%.0f%%", $0 * 100) }, plain: plain.raysSoft) { new in change { $0.raysSoft = new } }
        HubWrap(spacing: 6) {
            HubChip(title: "Sharp corners", selected: effect.sharp) { change { $0.sharp.toggle() } }
        }
        StudioSlider(title: "Shadow", value: effect.shadeDrop, range: Effect.shadeDropRange,
                     words: { $0 < 0.001 ? "none" : share($0) }, plain: plain.shadeDrop) { new in change { $0.shadeDrop = new } }
        StudioSlider(title: "Shine", value: effect.shine, range: Effect.shineRange,
                     words: { $0 < 0.005 ? "none" : String(format: "%.0f%%", $0 * 100) }, plain: plain.shine) { new in change { $0.shine = new } }
        StudioSlider(title: "Shine width", value: effect.shineWidth, range: Effect.shineWidthRange,
                     words: share, plain: plain.shineWidth) { new in change { $0.shineWidth = new } }
        StudioSlider(title: "Jumble", value: effect.jumble, range: Effect.jumbleRange,
                     words: { $0 < 0.005 ? "in a row" : String(format: "%.0f%%", $0 * 100) }, plain: plain.jumble) { new in change { $0.jumble = new } }
        StudioSlider(title: "Wiggle", value: effect.wiggle, range: Effect.wiggleRange,
                     words: { $0 < 0.005 ? "still" : String(format: "%.0f%%", $0 * 100) }, plain: plain.wiggle) { new in change { $0.wiggle = new } }
        StudioSlider(title: "Wiggle speed", value: effect.wiggleRate, range: Effect.wiggleRateRange,
                     words: { String(format: "%.1f a second", $0) }, plain: plain.wiggleRate) { new in change { $0.wiggleRate = new } }
        StudioSlider(title: "Drawn at", value: effect.steps, range: Effect.stepsRange,
                     words: { String(format: "%.0f a second", $0) }, plain: plain.steps) { new in change { $0.steps = new.rounded() } }
        Text("The words are block print: heavy, sharp letters in one solid colour, leaning. Top row puts the big word in two rows, that many letters on top and the rest under them, stepped across: none is all in one row. Behind them are up to three bulges in solid colours, each reaching further out than the last. Those colours are what say what kind of moment it is. Rays adds a cloud with fat rays behind him in the same colours, and is none to begin with. Swell, Line, the bulges and Shadow are shares of the letters' height. Jumble turns, lifts and sizes each letter a little for good, and Wiggle keeps them moving, the bulges a beat behind: press Play to see it. Drawn at steps the wiggle and what flies out of a hit, like hand-drawn animation: 12 is \"on twos\", 24 is smooth.")
            .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var fontTitle: String {
        if effect.font == Effect.blockFont { return "Blocky" }
        if effect.font == Effect.roundFont { return "Round" }
        return fonts.first { $0.name == effect.font }?.title ?? effect.font
    }

    /// Every colour of the effect, each with its own picker.
    @ViewBuilder private var colours: some View {
        Text("The colours").font(.plex(size: 12, weight: .medium)).foregroundColor(NotchTheme.ink)
        StudioSlider(title: "Muted", value: effect.dull, range: Effect.dullRange,
                     words: { $0 < 0.005 ? "as picked" : String(format: "%.0f%% grey", $0 * 100) }, plain: Effect.plain(moment).dull) { new in change { $0.dull = new } }
        StudioSlider(title: "Paler", value: effect.pale, range: Effect.paleRange,
                     words: { $0 < 0.005 ? "none" : String(format: "%.0f%% white", $0 * 100) }, plain: Effect.plain(moment).pale) { new in change { $0.pale = new } }
        HubWrap(spacing: 14) {
            well("Word", effect.colour) { new in change { $0.colour = new } }
            well("Word, lower", effect.fade) { new in change { $0.fade = new } }
            well("Line", effect.outline) { new in change { $0.outline = new } }
            well("Bulge 1", effect.band1) { new in change { $0.band1 = new } }
            well("Bulge 2", effect.band2) { new in change { $0.band2 = new } }
            well("Bulge 3", effect.band3) { new in change { $0.band3 = new } }
            well("Shadow", effect.shade) { new in change { $0.shade = new } }
            well("Under it", effect.underColour) { new in change { $0.underColour = new } }
            well("Mark", effect.markColour) { new in change { $0.markColour = new } }
            well("Dots", effect.dotColour) { new in change { $0.dotColour = new } }
            well("Burst, dark", effect.ink) { new in change { $0.ink = new } }
            well("Burst, light", effect.paper) { new in change { $0.paper = new } }
        }
        Text("Muted and Paler work on everything behind the words (the bulges, the rays, the dots, the line under the word and the mark). Muted mixes in each colour's own grey, which takes the neon out without making it lighter. Paler mixes in white: a little softens the colours, a lot makes them glow around the white letters. Every colour is one solid colour. Word, lower only matters if you want the word to fade from one colour to another: left the same as Word, it does not. Bulge 2 is also the colour of the third impact frame and of the spark. Burst, dark is the focus lines and the black impact frame. Burst, light is the flash and the white one.")
            .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
        Button("Use these letters and colours for every moment") { book.dressAll(like: moment) }
            .buttonStyle(HubButtonStyle(small: true))
            .fixedSize()
    }

    private func well(_ label: String, _ paint: Paint, set: @escaping (Paint) -> Void) -> some View {
        HStack(spacing: 5) {
            ColorPicker(label, selection: Binding(get: { paint.color }, set: { set(Paint($0)) }), supportsOpacity: false)
                .labelsHidden()
            Text(label).font(.plex(size: 11.5)).foregroundColor(NotchTheme.ink)
        }
    }

    /// One frame on or back: a 24th of a second, to the middle of that frame.
    private func step(_ by: Int) {
        playingFrom = nil
        let frame = Int((max(time, 0) * 24).rounded(.down)) + by
        let last = max(0, Int(effect.seconds * 24) - 1)
        time = (Double(min(max(frame, 0), last)) + 0.5) / 24
    }

    /// The start of the effect one frame at a time, each a 24th of a second: what goes by
    /// too fast to see. Under it, a switch for each part of it.
    @ViewBuilder private var strip: some View {
        let plain = Effect.plain(moment)
        Text("Frame by frame").font(.plex(size: 12, weight: .medium)).foregroundColor(NotchTheme.ink)
        HubWrap(spacing: 8) {
            // Only the shut winds up first: the screen round him dims while his arms go up.
            if moment == .shut, effect.hits, effect.dark > 0 { cell("Winding up", at: -0.3) }
            ForEach(0..<10, id: \.self) { index in
                cell(title(ofFrame: index), at: (Double(index) + 0.5) / 24)
            }
        }
        HubWrap(spacing: 6) {
            HubChip(title: "Impact frames", selected: effect.frames > 0) { change { $0.frames = $0.frames > 0 ? 0 : max(plain.frames, 2) } }
            HubChip(title: "Flash", selected: effect.flash) { change { $0.flash.toggle() } }
            HubChip(title: "Spark", selected: effect.spark > 0) { change { $0.spark = $0.spark > 0 ? 0 : (plain.spark > 0 ? plain.spark : 0.15) } }
            HubChip(title: "Ring", selected: effect.ring > 0) { change { $0.ring = $0.ring > 0 ? 0 : (plain.ring > 0 ? plain.ring : 0.6) } }
            HubChip(title: "Streaks fly out", selected: effect.shards) { change { $0.shards.toggle() } }
            HubChip(title: "Smears of his arms", selected: effect.smear) { change { $0.smear.toggle() } }
            HubChip(title: "Focus lines", selected: effect.lines) { change { $0.lines.toggle() } }
            HubChip(title: "Dots", selected: effect.tone) { change { $0.tone.toggle() } }
            HubChip(title: "Shake", selected: effect.shake > 0) { change { $0.shake = $0.shake > 0 ? 0 : (plain.shake > 0 ? plain.shake : 0.5) } }
            HubChip(title: "Whitens", selected: effect.wash > 0) { change { $0.wash = $0.wash > 0 ? 0 : (plain.wash > 0 ? plain.wash : 0.15) } }
        }
        Text("Each picture is one frame, a 24th of a second, from the first on. Click one to hold the big picture there. The switches turn each part of it on and off, and what you switch off goes from every picture at once. How much of each there is has its own slider further down. To watch it move, press Play, at full speed or slowed down.")
            .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// What a frame is: an impact frame says which tone it is.
    private func title(ofFrame index: Int) -> String {
        guard index < effect.frames else { return "\(index + 1)" }
        let order = Array(effect.order.isEmpty ? "w" : effect.order)
        switch order[index % order.count] {
        case "b": return "\(index + 1), black"
        case "c": return "\(index + 1), colour"
        default: return "\(index + 1), white"
        }
    }

    /// One frame of the strip. Clicking it holds the big picture there.
    private func cell(_ title: String, at moment: Double) -> some View {
        let held = playingFrom == nil && abs(time - moment) < 0.5 / 24
        return Button {
            playingFrom = nil
            time = moment
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                EffectStill(effect: effect, time: min(moment, effect.seconds - 0.001), saying: self.moment == .count ? "3" : nil,
                            avatar: onDesk ? EffectStill.desk : EffectStill.notch, room: EffectStill.close, scale: book.scale,
                            marks: book.marks, cross: book.marks.count(for: self.moment))
                    .frame(width: 152, height: 95)
                    .background(Color(white: 0.42))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(NotchTheme.ink, lineWidth: held ? 2 : 0))
                Text(title).font(.plex(size: 10.5, weight: held ? .semibold : .regular)).foregroundColor(NotchTheme.muted)
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var preview: some View {
        if let from = playingFrom {
            TimelineView(.animation(paused: !visible)) { line in
                // Round and round, with a short gap, until it is stopped.
                let passed = (line.date.timeIntervalSince(from) * speed).truncatingRemainder(dividingBy: effect.seconds + 0.6 * speed)
                EffectStill(effect: effect, time: passed, saying: moment == .count ? "3" : nil,
                            avatar: onDesk ? EffectStill.desk : EffectStill.notch, room: EffectStill.close, scale: book.scale,
                            marks: book.marks, cross: book.marks.count(for: self.moment))
            }
        } else {
            EffectStill(effect: effect, time: min(time, effect.seconds - 0.001), saying: moment == .count ? "3" : nil,
                        avatar: onDesk ? EffectStill.desk : EffectStill.notch, room: EffectStill.close, scale: book.scale,
                            marks: book.marks, cross: book.marks.count(for: self.moment))
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 8) {
            field("Big word", effect.words) { new in change { $0.words = new } }
            field("Under it", effect.small) { new in change { $0.small = new } }
            field("Mark", effect.mark) { new in change { $0.mark = new } }
            if moment == .count {
                Text("The big word here is the number as he counts: 3, 2, 1.")
                    .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HubWrap(spacing: 6) {
                ForEach(EffectPlace.allCases) { place in
                    HubChip(title: place.title, selected: effect.place == place) { change { $0.place = place } }
                }
            }
            HubWrap(spacing: 6) {
                HubChip(title: "On", selected: effect.on) { change { $0.on.toggle() } }
                HubChip(title: "Top to bottom", selected: effect.upright) { change { $0.upright.toggle() } }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func field(_ label: String, _ text: String, set: @escaping (String) -> Void) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.plex(size: 11.5)).foregroundColor(NotchTheme.muted).frame(width: 64, alignment: .leading)
            HubField(placeholder: "None", text: Binding(get: { text }, set: set))
        }
    }
}
