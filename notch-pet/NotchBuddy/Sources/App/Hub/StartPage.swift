import SwiftUI

/// The first page he ever shows: what he does, what each thing needs from you, and where
/// each one stands. It opens by itself once, the first time the app is opened by hand, and
/// stays first in the sidebar after that.
///
/// Nothing is asked by itself. Every macOS prompt comes from a button on this page (or on
/// Permissions, which lists the same things without the grouping).
struct StartPage: View {
    @ObservedObject var router: HubRouter
    @StateObject private var model = PermissionsModel()
    @ObservedObject private var status = HubStatus.shared
    @Environment(\.hubVisible) private var visible

    var body: some View {
        HubScrollPage(page: .start) {
            HubCard {
                note("Nothing is asked by itself. Each Ask now button shows one macOS prompt, and you can leave any of them: the line beside it says what you lose.")
            }

            group("Claude", opens: .settings) {
                HubRow(title: "Your Claude Code login",
                       detail: "He plans a tidy, answers the chat and judges grey areas through the claude command on this Mac. He has no key of his own.") {
                    HubStatusLine(label: "", value: status.claude.word, color: status.claude.color)
                        .fixedSize()
                }
                if let fix = status.claude.fix {
                    HubDivider()
                    note(fix)
                }
            }

            group("He tidies your Desktop", opens: .desk) {
                PermissionRow(kind: .finder, model: model)
                HubDivider()
                PermissionRow(kind: .folders, model: model)
                HubDivider()
                PermissionRow(kind: .accessibility, model: model,
                              why: "Optional. To find the Trash on the Dock. Without it he guesses where it is.")
                HubDivider()
                PermissionRow(kind: .microphone, model: model,
                              why: "Optional. Only to talk to him. You can type instead.")
                HubDivider()
                PermissionRow(kind: .speech, model: model,
                              why: "Optional. Turns what you say into text, on this Mac.")
            }

            group("He keeps you on task", opens: .manager) {
                PermissionRow(kind: .accessibility, model: model,
                              why: "To read the title of the window in front. Without it he only knows which app it is.")
                ForEach(model.browsers, id: \.bundleID) { browser in
                    HubDivider()
                    BrowserRow(browser: browser, model: model)
                }
                HubDivider()
                note("Allow the browser you really use. Without one, he cannot tell one site from another in it, and cannot close a tab there.")
            }

            if Features.agents {
                group("He watches your agents", opens: .agents) {
                    HubRow(title: "Claude Code hooks",
                           detail: "Claude Code tells the notch about its sessions through hooks in ~/.claude/settings.json. Nothing is written before you confirm, on the Agents page.") {
                        HubStatusLine(label: "",
                                      value: status.hooksInstalled ? (status.hooksOutdated ? "installed, outdated" : "installed") : "not installed",
                                      color: status.hooksInstalled ? (status.hooksOutdated ? NotchTheme.warn : NotchTheme.ok) : NotchTheme.muted)
                            .fixedSize()
                    }
                }
            }

            group("Now and then", opens: .screen) {
                PermissionRow(kind: .screen, model: model)
                HubDivider()
                PermissionRow(kind: .accessibility, model: model,
                              why: "To paste a fixed text back where it came from. Without it the text is copied and you paste it.")
            }
        }
        .onAppear {
            model.refresh()
            status.refresh()
        }
        // You may have changed something in System Settings: look again while the page shows.
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            if visible { model.refresh() }
        }
    }

    /// One thing he does: its name, a way to its own page, and what it needs.
    private func group<Content: View>(_ title: String, opens page: HubPage,
                                      @ViewBuilder content: () -> Content) -> some View {
        let rows = content()
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                HubLabel(title)
                Spacer(minLength: 8)
                Button("Open \(page.title)") { router.page = page }
                    .buttonStyle(HubButtonStyle(small: true))
            }
            HubCard { rows }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.plex(size: 12))
            .foregroundColor(NotchTheme.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 2)
    }
}
