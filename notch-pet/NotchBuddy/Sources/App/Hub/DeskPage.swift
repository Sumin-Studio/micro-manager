import SwiftUI

/// The desk pet's page: call him, put the last tidy back, and how he treats your files.
struct DeskPage: View {
    @ObservedObject private var desk = DeskPetHost.shared
    @ObservedObject private var manager = ManagerHost.shared
    @State private var voice = DeskPetHost.voice

    var body: some View {
        HubScrollPage(page: .desk) {
            if let folder = desk.practiceFolder {
                HubCard(wash: NotchTheme.warn) {
                    HubRow(title: "Practice folder",
                           detail: "He is tidying \(folder.path), not your real Desktop. Start the app without -deskPracticeFolder to go back.") {
                        EmptyView()
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HubLabel("Tidy the Desktop")
                HubCard {
                    HubRow(title: "Call him",
                           detail: "He comes out by the Dock with a small text box. Say or type how to tidy up, then press Return. Or hold \(DeskPetHost.shortcutName), talk, and let go.") {
                        HStack(spacing: 10) {
                            HubStatusLine(label: "now:", value: stateWord, color: stateColor)
                            Button("Call him") { desk.call() }
                                .buttonStyle(HubButtonStyle(primary: true, small: true))
                                .disabled(desk.state == .busy || desk.state == .visiting)
                        }
                    }
                    HubDivider()
                    HubRow(title: "Put it back", detail: putBackDetail) {
                        Button("Put it back") { desk.putBack() }
                            .buttonStyle(HubButtonStyle(small: true))
                            .disabled(desk.lastTidyCount == 0 || desk.state == .busy || desk.state == .visiting)
                    }
                    HubDivider()
                    HubRow(title: "Listen when he is called",
                           detail: "Off: typing only, and the microphone is never used.") {
                        HubToggle(on: Binding(get: { voice }, set: { voice = $0; DeskPetHost.voice = $0 }))
                    }
                    HubDivider()
                    HubRow(title: "Tidy without being asked",
                           detail: "With \(manager.tidyOver) or more loose files on the Desktop he says so, counts down from 10 and files them by kind. Never during a focus session, at most once every 6 hours, and “Put it back” undoes it.") {
                        HStack(spacing: 6) {
                            ForEach([15, 30, 50], id: \.self) { count in
                                HubChip(title: "\(count)", selected: manager.tidyOver == count) { manager.setTidyOver(count) }
                            }
                            HubToggle(on: Binding(get: { manager.tidiesUnasked }, set: { manager.setTidiesUnasked($0) }))
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HubLabel("How he treats your files")
                HubCard {
                    rule("He only moves files. He never deletes one: \"delete\" means the Trash.")
                    HubDivider()
                    rule("He never writes over a file. A name that is taken gets a new name.")
                    HubDivider()
                    rule("Every move is written down as it happens, so a tidy can always be put back.")
                    HubDivider()
                    rule("Claude only makes the plan, from the names on your Desktop. The app does the moving.")
                }
            }
        }
    }

    private func rule(_ text: String) -> some View {
        Text(text)
            .font(.plex(size: 12))
            .foregroundColor(NotchTheme.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 2)
    }

    private var putBackDetail: String {
        switch desk.lastTidyCount {
        case 0:  return "Nothing to put back."
        case 1:  return "The last tidy moved 1 item. This returns it to where it was."
        default: return "The last tidy moved \(desk.lastTidyCount) items. This returns each one to where it was."
        }
    }

    private var stateWord: String {
        switch desk.state {
        case .hidden:    return "away"
        case .listening: return "listening"
        case .busy:      return "busy"
        case .telling:   return "reporting"
        case .visiting:  return "telling you off"
        }
    }

    private var stateColor: Color {
        switch desk.state {
        case .hidden:    return NotchTheme.muted
        case .listening: return NotchTheme.info
        case .busy:      return NotchTheme.warn
        case .telling:   return NotchTheme.ok
        case .visiting:  return NotchTheme.accent
        }
    }
}
