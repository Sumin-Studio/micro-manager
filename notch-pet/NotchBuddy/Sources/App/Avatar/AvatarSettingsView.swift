import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Settings → Avatar: pick the renderer, point the 3D renderer at a model, and preview every
/// state so a new avatar can be checked against docs/AVATAR.md without waiting for real events.
struct AvatarSettingsView: View {
    @ObservedObject private var registry = AvatarRegistry.shared
    @State private var modelPath: String = UserDefaults.standard.string(forKey: SceneAvatar.modelPathKey) ?? ""

    private let previewStates: [BotState] = [.idle, .working, .thinking, .approval, .finished, .error, .dizzy, .sleeping]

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
                        Text("Clips named idle, sleep, work, think, alert, error, celebrate, dizzy, plus gulp, blink, greet, happy, surprised, annoyed, listening, box. Eye nodes eyeL and eyeR. See docs/AVATAR.md.")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(6)
                }
            }

            GroupBox("States") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        ForEach(previewStates, id: \.self) { s in
                            VStack(spacing: 4) {
                                AvatarStatePreview(state: s)
                                    .frame(width: 56, height: 56)
                                    .background(Color.black, in: RoundedRectangle(cornerRadius: 12))
                                Text(s.rawValue)
                                    .font(.system(size: 9))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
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
        case .legacyMochi: return "Upstream Coucou's Mochi, for comparison only. Mochi is © Louis Raillé and is not shipped by Notch Pet."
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

    init(state: BotState) {
        self.state = state
        _box = StateObject(wrappedValue: AvatarBox(mini: true) { r in r.setState(state, force: true) })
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
