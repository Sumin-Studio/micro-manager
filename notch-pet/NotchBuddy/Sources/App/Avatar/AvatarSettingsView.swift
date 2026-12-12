import AppKit
import AvatarKit
import SwiftUI
import UniformTypeIdentifiers

/// Settings → Avatar: pick the renderer, point the 3D renderer at a model, and preview every
/// state so a new avatar can be checked against docs/AVATAR.md without waiting for real events.
struct AvatarSettingsView: View {
    @ObservedObject private var registry = AvatarRegistry.shared
    @State private var modelPath: String = UserDefaults.standard.string(forKey: SceneAvatar.modelPathKey) ?? ""
    @State private var report: ModelReport?

    /// Every state he has, grouped by who sets it. docs/AVATAR.md lists the same ones.
    private let stateGroups: [(title: String, states: [BotState], mini: Bool)] = [
        ("From your agents", [.idle, .working, .thinking, .approval, .finished, .error, .dizzy, .sleeping], true),
        ("On the desk", BotState.deskStates, false),
        ("The manager", BotState.managerStates, false),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            GroupBox("Renderer") {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Avatar", selection: $registry.kind) {
                        ForEach(AvatarKind.allCases) { k in Text(k.title).tag(k) }
                    }
                    .pickerStyle(.radioGroup)
                    Text(hint)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(6)
            }

            if registry.kind == .scene {
                GroupBox("3D model") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(modelPath.isEmpty ? "No model picked: using the cat built into the app" : modelPath)
                                .font(.system(size: 11, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button("Choose model…") { pickModel() }
                            if !modelPath.isEmpty {
                                Button("Clear") { setModel(nil) }
                            }
                        }
                        Text("Export from Blender with avatar/blender/export_avatar.py. It writes the model and its clip list side by side: pick the .usdz. He reads it again by himself when you export again. Any other USDZ or GLB works too: with no clip list next to it, he plays the built-in animations on its bones, matched by their names. See docs/AVATAR.md.")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let report { ModelReportView(report: report) }
                    }
                    .padding(6)
                }
                .onAppear { report = ModelReport.read() }
                .onChange(of: registry.generation) { _, _ in report = ModelReport.read() }
            }

            GroupBox("States") {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(stateGroups, id: \.title) { group in
                        HubLabel(group.title)
                            .padding(.top, 4)
                        HStack(spacing: 10) {
                            ForEach(group.states, id: \.self) { s in
                                Button { AvatarStatePlayer.play(s) } label: {
                                    VStack(spacing: 4) {
                                        AvatarStatePreview(state: s, mini: group.mini)
                                            .frame(width: 56, height: 56)
                                            .background(Color.black, in: RoundedRectangle(cornerRadius: 12))
                                        Text(s.rawValue)
                                            .font(.system(size: 9))
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .buttonStyle(.plain)
                                .help("Play \(s.rawValue) in the notch")
                            }
                        }
                    }
                    Text(registry.kind == .scene
                         ? "Click a state to play it in the notch for a few seconds. The 3D model only shows there and on the desk: here each state is a disc in its colour."
                         : "Click a state to play it in the notch for a few seconds.")
                        .fixedSize(horizontal: false, vertical: true)
                        .font(.system(size: 11)).foregroundColor(.secondary)
                        .padding(.bottom, 4)
                    HStack(spacing: 8) {
                        Button("Gulp") { NotificationCenter.default.post(name: .botGulp, object: nil) }
                        Button("Greet") { NotificationCenter.default.post(name: .botGreet, object: nil) }
                        Button("Happy") { NotificationCenter.default.post(name: .triggerEmote, object: BotEmote.happy) }
                        Button("Surprised") { NotificationCenter.default.post(name: .triggerEmote, object: BotEmote.surprised) }
                        Button("Slap") { NotificationCenter.default.post(name: .triggerSlap, object: nil) }
                        Text("Gestures play on the avatar in the island.")
                            .font(.system(size: 11)).foregroundColor(.secondary)
                    }
                    .controlSize(.small)
                }
                .padding(6)
            }
        }
    }

    private var hint: String {
        switch registry.kind {
        case .placeholder: return "The stand-in character. Its motion vocabulary is what the 3D avatar inherits."
        case .scene:       return "The cat built into the app, or a USDZ you pick below, with animation clips named after the states."
        case .legacyMochi: return "Upstream Coucou's Mochi, for comparison only. Mochi is © Louis Raillé and is not shipped by Meow-ager."
        }
    }

    private func pickModel() {
        let panel = NSOpenPanel()
        // A GLB is read by AvatarKit itself: SceneKit cannot open one.
        panel.allowedContentTypes = ["usdz", "glb", "usdc", "dae", "obj"].compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url { setModel(url.path) }
    }

    private func setModel(_ path: String?) {
        modelPath = path ?? ""
        UserDefaults.standard.set(path ?? "", forKey: SceneAvatar.modelPathKey)
        if let path { Self.faceFront(URL(fileURLWithPath: path)) }
        // Rebuild every renderer so the new model loads.
        let k = registry.kind
        registry.kind = k
    }
}

extension AvatarSettingsView {
    /// A model somebody else made may face away from us. Its bones say so (the ones named
    /// left are on its right), and then it is turned round once, as it is picked, in the
    /// tuning file next to it. Never for a model that already has a tuning file: from
    /// then on which way he faces is the Studio page's to say.
    static func faceFront(_ model: URL) {
        let file = SceneAvatar.tuningURL(for: model)
        guard !FileManager.default.fileExists(atPath: file.path),
              let read = try? SceneAvatar.read(model), let turn = read.suggestedFacing else { return }
        var tuning = read.tuning
        tuning.rig.faces = turn
        try? tuning.write(to: file)
    }
}

/// Which of the clips he can be asked for are in the model, and what plays for the rest.
struct ModelReportView: View {
    let report: ModelReport

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(headline).font(.system(size: 12, weight: .semibold))
                    if let from = report.from {
                        Text("From \(from)").font(.system(size: 11)).foregroundColor(.secondary)
                    }
                }
                Spacer()
                Button("Read again") { AvatarRegistry.shared.reload() }
                    .controlSize(.small)
            }
            if let borrowing = report.borrowing {
                Text(borrowing)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(report.notes, id: \.self) { note in
                Text(note)
                    .font(.system(size: 11))
                    .foregroundColor(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let coverage = report.coverage {
                if !coverage.unknown.isEmpty {
                    Text("In the model but never asked for: \(coverage.unknown.joined(separator: ", ")). Check the spelling against the list below.")
                        .font(.system(size: 11))
                        .foregroundColor(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 3) {
                    ForEach(coverage.rows) { row in
                        GridRow {
                            Text(row.name).font(.system(size: 11, design: .monospaced))
                            Text(row.loops ? "loop" : "once").font(.system(size: 11)).foregroundColor(.secondary)
                            Text(words(for: row))
                                .font(.system(size: 11))
                                .foregroundColor(row.status == .found ? .primary : .secondary)
                            Text(row.playsFor).font(.system(size: 11)).foregroundColor(.secondary)
                        }
                    }
                }
            }
        }
    }

    private var headline: String {
        if let problem = report.problem { return "\(report.file) could not be used, so the sphere is showing. \(problem)" }
        guard let coverage = report.coverage else { return report.file }
        return "\(report.file): \(coverage.found) of \(coverage.wanted) clips"
    }

    private func words(for row: Coverage.Row) -> String {
        switch row.status {
        case .found: return "In the model"
        case .standIn(let other): return "Plays \(other) for now"
        case .missing:
            // The app hops, shakes or squashes him itself for everything but these two.
            if row.name == "idle" { return "He holds still" }
            if row.name == "blink" { return "He does not blink" }
            return "The app's own motion"
        }
    }
}

/// One avatar frozen in a state, animating, for the preview strip.
struct AvatarStatePreview: View {
    let state: BotState
    @ObservedObject private var registry = AvatarRegistry.shared
    @StateObject private var box: AvatarBox

    /// `mini` draws him as a worker, the way the agent pills do. The boss is not mini.
    init(state: BotState, mini: Bool = true) {
        self.state = state
        _box = StateObject(wrappedValue: AvatarBox(mini: mini) { r in r.setState(state, force: true) })
    }

    var body: some View {
        let r = box.renderer
        // Always the flat drawing, never a 3D view: fifteen live copies of the model would
        // cost far more than they tell. For the 3D model a tile is a disc in the state's
        // colour, and a click plays the state on the real one in the notch.
        TimelineView(.animation) { timeline in
            let frame = timeline.date
            Canvas { context, size in
                _ = frame
                MochiFrameClock.advance(r)
                r.draw(context: context, size: size)
            }
        }
        .onChange(of: registry.generation) { _, _ in box.sync() }
    }
}

/// Plays one state on the character in the notch for a few seconds, then lets go.
/// Used by the Avatar page and by the link micromanager://avatar/<state>.
@MainActor
enum AvatarStatePlayer {
    private static var turn = 0
    private static var playing: BotState?

    static func play(_ state: BotState, seconds: Double = 4) {
        let app = AppState.shared
        // Leave a state the app set for real (a chat thinking, a file converting) alone.
        if let current = app.stateOverride, current != playing { return }
        turn += 1
        let mine = turn
        playing = state
        app.stateOverride = state
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard turn == mine else { return }
            if app.stateOverride == state { app.stateOverride = nil }
            playing = nil
        }
    }
}
