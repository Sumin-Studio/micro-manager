import AppKit
import SwiftUI

/// The Convert card after a drop: the targets as pills, then the result with Reveal / Copy.
/// Follows the existing island card style (CardBackground, PrimaryButton, SecondaryButton).
struct ConvertCardView: View {
    @ObservedObject var state: AppState
    @State private var targets: [FileConverter.Target] = []
    @State private var running: FileConverter.Target? = nil
    @State private var result: URL? = nil
    @State private var error: String? = nil

    private var source: URL? { state.droppedFile?.sourceURL ?? state.droppedFile?.url }

    var body: some View {
        ZStack(alignment: .leading) {
            CardBackground(wash: result != nil ? .green : nil)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(verbatim: "Convert").font(.plex(size: 14, weight: .semibold))
                    if let name = state.droppedFile?.name {
                        Text(verbatim: name).font(.plex(size: 12.5)).foregroundColor(NotchTheme.muted)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    Spacer()
                    Button { back() } label: {
                        Image(systemName: "chevron.left").font(.plex(size: 11, weight: .semibold))
                    }
                    .buttonStyle(.plain).foregroundColor(NotchTheme.muted)
                }

                if let result {
                    Text(verbatim: "Saved next to it as \(result.lastPathComponent)")
                        .font(.plex(size: 12.5)).foregroundColor(NotchTheme.ink)
                        .lineLimit(1).truncationMode(.middle)
                    HStack(spacing: 8) {
                        PrimaryButton(verbatim: "Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([result]) }
                        SecondaryButton(verbatim: "Copy") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.writeObjects([result as NSURL])
                        }
                        SecondaryButton(verbatim: "Open") { NSWorkspace.shared.open(result) }
                        SecondaryButton(verbatim: "Another") { self.result = nil; self.error = nil }
                    }
                } else if targets.isEmpty {
                    Text(verbatim: "Nothing to convert this file into yet.")
                        .font(.plex(size: 12.5)).foregroundColor(NotchTheme.muted)
                } else {
                    Text(verbatim: error ?? (running == nil ? "Make it a…" : "Working on \(running!.title)…"))
                        .font(.plex(size: 12.5))
                        .foregroundColor(error == nil ? NotchTheme.muted : NotchTheme.accent)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        ForEach(targets) { t in
                            Button { run(t) } label: {
                                Text(verbatim: t.title)
                                    .font(.plex(size: 12.5, weight: .medium))
                                    .padding(.horizontal, 12).padding(.vertical, 6)
                                    .background(running?.id == t.id ? NotchTheme.ink : NotchTheme.faintFill)
                                    .foregroundColor(running?.id == t.id ? NotchTheme.paper : NotchTheme.ink)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(running != nil)
                        }
                    }
                }
            }
            .padding(.leading, 98)
            .padding(.trailing, 18)
        }
        .onAppear { reload() }
        .onChange(of: state.droppedFile?.sourceURL ?? state.droppedFile?.url) { _, _ in reload() }
    }

    private func reload() {
        guard running == nil else { return }
        targets = source.map { FileConverter.targets(for: $0) } ?? []
        result = nil; error = nil; running = nil
    }

    private func back() {
        withAnimation(.easeInOut(duration: 0.22)) { state.view = state.droppedFile == nil ? .overview : .choose }
    }

    private func run(_ t: FileConverter.Target) {
        guard let src = source, running == nil else { return }
        running = t
        error = nil
        state.stateOverride = .working
        NotificationCenter.default.post(name: .botMorphTo, object: CGFloat(1))
        Task { @MainActor in
            do {
                let out = try await FileConverter.convert(src, to: t)
                result = out
                SoundEngine.shared.play("approve")
                NotificationCenter.default.post(name: .triggerEmote, object: BotEmote.happy)
            } catch {
                self.error = error.localizedDescription
                NotificationCenter.default.post(name: .triggerEmote, object: BotEmote.annoyed)
            }
            running = nil
            state.stateOverride = nil
            NotificationCenter.default.post(name: .botMorphTo, object: CGFloat(0))
        }
    }
}
