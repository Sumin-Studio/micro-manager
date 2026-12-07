import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The conversation, full height: the same `AppState.chatHistory` and `ClaudeService` session as
/// the island, so what was asked from the notch continues here and the other way round.
struct ChatPage: View {
    @ObservedObject private var state = AppState.shared
    @State private var text = ""
    @State private var dropping = false
    @FocusState private var focused: Bool

    /// The CLI aliases offered, and the model id Settings keeps for each.
    static let models: [(alias: String, id: String)] = [
        ("sonnet", "claude-sonnet-4-6"),
        ("opus", "claude-opus-5-5"),
        ("haiku", "claude-haiku-4-5-20251001"),
    ]

    private var streaming: Bool { state.stateOverride != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HubPageHeader(page: .chat, trailing: AnyView(newButton))
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 14)

            conversation
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            composer
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
                .padding(.top, 10)
        }
        .overlay {
            if dropping {
                RoundedRectangle(cornerRadius: NotchTheme.cornerPanel, style: .continuous)
                    .strokeBorder(NotchTheme.ink, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    .padding(8)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropping) { providers in
            attach(providers)
            return true
        }
        .onAppear { focused = true }
    }

    private var newButton: some View {
        Button("New") {
            text = ""
            state.chatHistory = []
            state.promptContext = nil
            ClaudeService.shared.clearConversation()
            focused = true
        }
        .buttonStyle(HubButtonStyle(small: true))
        .disabled(state.chatHistory.isEmpty && state.promptContext == nil)
    }

    // MARK: Conversation

    @ViewBuilder private var conversation: some View {
        if state.chatHistory.isEmpty {
            VStack(spacing: 8) {
                Text("Ask me anything.")
                    .font(.plex(size: 13, weight: .medium))
                    .foregroundColor(NotchTheme.ink)
                Text("Drop a file here to talk about it. The notch sees the same conversation.")
                    .font(.plex(size: 12))
                    .foregroundColor(NotchTheme.muted)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: 360)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(state.chatHistory) { msg in
                            ChatBubble(message: msg,
                                       isStreaming: streaming && msg.role == .assistant && msg.id == state.chatHistory.last?.id)
                                .id(msg.id)
                        }
                        if streaming {
                            HStack { TypingDotsView(); Spacer(minLength: 32) }.id("typing")
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 4)
                    .frame(maxWidth: 720, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.automatic)
                .onChange(of: state.chatHistory) { _, _ in
                    if let last = state.chatHistory.last(where: { !$0.content.isEmpty }) {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
                .onChange(of: state.stateOverride) { _, v in
                    if v != nil {
                        withAnimation { proxy.scrollTo("typing", anchor: .bottom) }
                    } else if let last = state.chatHistory.last(where: { !$0.content.isEmpty }) {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
                .onAppear {
                    if let last = state.chatHistory.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
        }
    }

    // MARK: Composer

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let ctx = state.promptContext {
                HStack(spacing: 6) {
                    Image(systemName: "paperclip").font(.system(size: 10, weight: .medium)).foregroundColor(NotchTheme.muted)
                    Text(contextLabel(ctx)).font(.plex(size: 11.5)).foregroundColor(NotchTheme.ink).lineLimit(1)
                    Button { state.promptContext = nil } label: {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).foregroundColor(NotchTheme.muted)
                            .frame(width: 16, height: 16).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 9).padding(.vertical, 5)
                .background(Capsule().fill(NotchTheme.faintFill))
                .overlay(Capsule().strokeBorder(NotchTheme.faint, lineWidth: 0.5))
            }

            VStack(alignment: .leading, spacing: 6) {
                TextField(state.chatHistory.isEmpty ? "Ask me anything…" : "Continue…", text: $text, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...8)
                    .font(.plex(size: 13))
                    .foregroundColor(NotchTheme.ink)
                    .focused($focused)
                    .onSubmit { send() }

                HStack(spacing: 8) {
                    Menu {
                        ForEach(Self.models, id: \.alias) { m in
                            Button(m.alias) {
                                state.chatProvider = .anthropic
                                state.claudeModel = m.id
                            }
                        }
                    } label: {
                        HubMenuLabel(text: ClaudeService.cliModel(from: state.claudeModel))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()

                    Button("Attach") { pickFile() }
                        .buttonStyle(HubButtonStyle(small: true))

                    Spacer()

                    Text("⏎ send · ⌥⏎ new line")
                        .font(.plex(size: 10.5))
                        .foregroundColor(NotchTheme.muted)

                    Button(action: send) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(NotchTheme.paper)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(NotchTheme.ink))
                    }
                    .buttonStyle(.plain)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || streaming)
                    .opacity(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || streaming ? 0.4 : 1)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).fill(NotchTheme.pill))
            .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).strokeBorder(NotchTheme.rule, lineWidth: 0.5))
            .onTapGesture { focused = true }
        }
        .frame(maxWidth: 720, alignment: .leading)
    }

    private func contextLabel(_ ctx: PromptContext) -> String {
        switch ctx {
        case .file(let name, _): return name
        case .window(let app, let title, _): return title.isEmpty ? app : "\(app) — \(title)"
        }
    }

    // MARK: Actions

    private func send() {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, !streaming else { return }
        text = ""
        state.chatHistory.append(ChatMessage(role: .user, content: query))
        state.stateOverride = .thinking
        Task {
            await ClaudeService.shared.chat(query: query, context: state.promptContext, state: state)
            focused = true
        }
    }

    private func pickFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = "Attach a file to the conversation"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        state.promptContext = .file(name: url.lastPathComponent, fileURL: url)
    }

    private func attach(_ providers: [NSItemProvider]) {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else { return }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) { item, _ in
            let url: URL?
            if let data = item as? Data { url = URL(dataRepresentation: data, relativeTo: nil) }
            else { url = item as? URL }
            guard let url else { return }
            Task { @MainActor in
                state.promptContext = .file(name: url.lastPathComponent, fileURL: url)
                focused = true
            }
        }
    }
}
