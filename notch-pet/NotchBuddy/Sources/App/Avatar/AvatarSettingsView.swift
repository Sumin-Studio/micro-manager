import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Settings → Avatar: pick the renderer, point the 3D renderer at a model, and preview every
/// state so a new avatar can be checked against docs/AVATAR.md without waiting for real events.
struct AvatarSettingsView: View {
    @ObservedObject private var registry = AvatarRegistry.shared
    @State private var modelPath: String = UserDefaults.standard.string(forKey: SceneAvatar.modelPathKey) ?? ""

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
                            Text(modelPath.isEmpty ? "No model picked: using the fallback sphere" : modelPath)
                                .font(.system(size: 11, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button("Choose USDZ…") { pickModel() }
                            if !modelPath.isEmpty {
                                Button("Clear") { setModel(nil) }
                            }
                        }
                        Text("Clips named idle, sleep, work, think, alert, error, celebrate, dizzy, walk, carry, watch, suspicious, scold, march, close, plus gulp, blink, greet, happy, surprised, annoyed, listening, box. Eye nodes eyeL and eyeR. See docs/AVATAR.md.")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(6)
                }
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
                    Text("Click a state to play it in the notch for a few seconds.")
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
        case .scene:       return "SceneKit. Loads a USDZ with animation clips named after the states; a lit sphere stands in until one is picked."
        case .legacyMochi: return "Upstream Coucou's Mochi, for comparison only. Mochi is © Louis Raillé and is not shipped by Micro Manager."
        }
    }

    private func pickModel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType.usdz, UTType(filenameExtension: "usdc") ?? .usdz, UTType(filenameExtension: "dae") ?? .usdz, UTType(filenameExtension: "obj") ?? .usdz]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url { setModel(url.path) }
    }

    private func setModel(_ path: String?) {
        modelPath = path ?? ""
        UserDefaults.standard.set(path ?? "", forKey: SceneAvatar.modelPathKey)
        // Rebuild every renderer so the new model loads.
        let k = registry.kind
        registry.kind = k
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
        let native = r.makeNativeView()
        TimelineView(.animation) { timeline in
            let frame = timeline.date
            ZStack {
                Canvas { context, size in
                    _ = frame
                    MochiFrameClock.advance(r)
                    if native == nil { r.draw(context: context, size: size) }
                }
                if let native { AvatarNativeView(view: native).allowsHitTesting(false) }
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
