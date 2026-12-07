import AppKit
import ServiceManagement
import SwiftUI

/// Three groups only: General, Claude, Shortcuts.
struct SettingsPage: View {
    @ObservedObject var router: HubRouter
    @ObservedObject private var state = AppState.shared
    @ObservedObject private var status = HubStatus.shared
    @ObservedObject private var avatars = AvatarRegistry.shared

    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginMessage: String? = nil
    @State private var showInDock = HubController.showInDock
    @State private var openAtLaunch = HubController.openAtLaunch
    @State private var apiKey = KeychainStore.shared.get("anthropic-api-key") ?? ""
    @State private var keySaved = !(KeychainStore.shared.get("anthropic-api-key") ?? "").isEmpty
    @State private var keyMessage: String? = nil

    var body: some View {
        HubScrollPage(page: .settings) {
            general
            claude
            shortcuts
        }
        .onAppear {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            status.refresh()
        }
    }

    // MARK: General

    private var general: some View {
        VStack(alignment: .leading, spacing: 8) {
            HubLabel("General")
            HubCard {
                HubRow(title: "Launch at login", detail: loginMessage ?? loginStatus) {
                    HubToggle(on: Binding(get: { launchAtLogin }, set: { setLaunchAtLogin($0) }))
                }
                HubDivider()
                HubRow(title: "Show in the Dock", detail: "Off: only the notch and the menu bar.") {
                    HubToggle(on: Binding(get: { showInDock }, set: { showInDock = $0; HubController.showInDock = $0 }))
                }
                HubDivider()
                HubRow(title: "Open this window at launch", detail: "When opened by hand, never at login.") {
                    HubToggle(on: Binding(get: { openAtLaunch }, set: { openAtLaunch = $0; HubController.openAtLaunch = $0 }))
                }
                HubDivider()
                HubRow(title: "Sounds", detail: "The little noises the notch makes.") {
                    HStack(spacing: 10) {
                        Slider(value: $state.soundVolume, in: 0...0.2)
                            .controlSize(.small)
                            .frame(width: 110)
                            .tint(NotchTheme.ink)
                            .disabled(!state.soundEnabled)
                            .opacity(state.soundEnabled ? 1 : 0.4)
                        HubToggle(on: $state.soundEnabled)
                    }
                }
                HubDivider()
                HubRow(title: "Avatar", detail: avatars.kind.title) {
                    Button("Avatar page") { withAnimation(.spring(response: 0.32, dampingFraction: 0.76)) { router.page = .avatar } }
                        .buttonStyle(HubButtonStyle(small: true))
                }
            }
        }
    }

    private var loginStatus: String {
        switch SMAppService.mainApp.status {
        case .enabled:         return "On: macOS starts Micro Manager when you log in."
        case .requiresApproval: return "Waiting for your approval in System Settings → General → Login Items."
        case .notFound:        return "Only works from /Applications."
        default:               return "Off."
        }
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            launchAtLogin = SMAppService.mainApp.status == .enabled
            loginMessage = nil
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            loginMessage = "Couldn't change it: \(error.localizedDescription)"
        }
    }

    // MARK: Claude

    private var claude: some View {
        VStack(alignment: .leading, spacing: 8) {
            HubLabel("Claude")
            HubCard {
                HubRow(title: "Claude Code", detail: claudeDetail) {
                    HubStatusLine(label: "", value: status.claude.word, color: status.claude.color)
                }
                HubDivider()
                HubRow(title: "Model", detail: "The alias the `claude` command is given.") {
                    Menu {
                        ForEach(ChatPage.models, id: \.alias) { m in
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
                }
                HubDivider()
                VStack(alignment: .leading, spacing: 8) {
                    HubRow(title: "Anthropic API key", detail: keyMessage ?? (keySaved ? "In the Keychain. Used when `claude` is missing or not logged in." : "Optional fallback when `claude` is missing. Kept in the Keychain.")) {
                        EmptyView()
                    }
                    HStack(spacing: 8) {
                        HubField(placeholder: "sk-ant-…", text: $apiKey, secure: true, onSubmit: saveKey)
                            .frame(maxWidth: 360)
                        Button("Save") { saveKey() }
                            .buttonStyle(HubButtonStyle(primary: true, small: true))
                            .disabled(apiKey.trimmingCharacters(in: .whitespaces).isEmpty)
                        if keySaved {
                            Button("Remove") {
                                KeychainStore.shared.remove("anthropic-api-key")
                                apiKey = ""
                                keySaved = false
                                keyMessage = "Removed."
                            }
                            .buttonStyle(HubButtonStyle(small: true))
                        }
                    }
                }
            }
        }
    }

    private var claudeDetail: String {
        if let fix = status.claude.fix { return fix }
        if let exe = ClaudeCLI.executable() { return exe }
        return "Found."
    }

    private func saveKey() {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        KeychainStore.shared.set("anthropic-api-key", value: key)
        keySaved = true
        keyMessage = "Saved to the Keychain."
    }

    // MARK: Shortcuts

    private var shortcuts: some View {
        VStack(alignment: .leading, spacing: 8) {
            HubLabel("Shortcuts")
            HubCard {
                ShortcutsSettingsView()
            }
        }
    }
}
