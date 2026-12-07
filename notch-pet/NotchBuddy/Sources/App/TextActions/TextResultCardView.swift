import AppKit
import SwiftUI

/// The island card for a text action: the action as header, the selection dimmed, the result,
/// then Replace / Copy. Same building blocks as the other cards.
struct TextResultCardView: View {
    @ObservedObject var state: AppState
    @FocusState private var focused: Bool

    var body: some View {
        ZStack(alignment: .leading) {
            CardBackground(wash: wash)
            if let job = state.textJob {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        Text(verbatim: job.action.title).font(.plex(size: 14, weight: .semibold))
                        Text(verbatim: subtitle(job)).font(.plex(size: 12)).foregroundColor(NotchTheme.muted)
                        Spacer()
                        Button { TextActionCenter.shared.dismiss() } label: {
                            Image(systemName: "xmark").font(.plex(size: 10, weight: .semibold))
                        }
                        .buttonStyle(.plain).foregroundColor(NotchTheme.muted)
                    }

                    Text(verbatim: job.input)
                        .font(.plex(size: 11.5))
                        .foregroundColor(NotchTheme.muted)
                        .lineLimit(1).truncationMode(.tail)

                    switch job.status {
                    case .running:
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(verbatim: "Chewing on it…").font(.plex(size: 12.5)).foregroundColor(NotchTheme.muted)
                        }
                        .frame(height: 44)
                    case .failed(let message):
                        Text(verbatim: message)
                            .font(.plex(size: 12))
                            .foregroundColor(NotchTheme.accent)
                            .lineLimit(2)
                            .frame(height: 44, alignment: .topLeading)
                        HStack(spacing: 8) {
                            SecondaryButton(verbatim: "Try again") {
                                TextActionCenter.shared.start(job.action, text: job.input, sourceBundleId: job.sourceBundleId)
                            }
                        }
                    case .done:
                        ScrollView(.vertical) {
                            Text(verbatim: job.output)
                                .font(.plex(size: 12.5))
                                .foregroundColor(NotchTheme.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        .frame(height: 44)
                        HStack(spacing: 8) {
                            PrimaryButton(verbatim: "Replace", kbd: "↩") { TextActionCenter.shared.replace() }
                            SecondaryButton(verbatim: "Copy") { TextActionCenter.shared.copy() }
                            Spacer()
                            Text(verbatim: "\(job.input.count) → \(job.output.count) chars")
                                .font(.plex(size: 10.5)).foregroundColor(NotchTheme.muted)
                        }
                    }
                }
                .padding(.leading, 98)
                .padding(.trailing, 18)
                .padding(.vertical, 10)
            }
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onAppear { focused = true }
        .onKeyPress(.return) {
            guard state.textJob?.status == .done else { return .ignored }
            TextActionCenter.shared.replace()
            return .handled
        }
    }

    private var wash: CardBackground<EmptyView>.Wash? {
        switch state.textJob?.status {
        case .done: return .green
        case .failed: return .red
        default: return .indigo
        }
    }

    private func subtitle(_ job: TextActionJob) -> String {
        if let id = job.sourceBundleId, let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first, let name = app.localizedName {
            return "from \(name)"
        }
        return ""
    }
}
