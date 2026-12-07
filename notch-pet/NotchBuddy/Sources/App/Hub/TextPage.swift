import AppKit
import SwiftUI

/// Paste or type, pick an action, copy the result. The same actions as the right-click
/// Services menu, run through `TextActionRunner`.
struct TextPage: View {
    @State private var input = ""
    @State private var output = ""
    @State private var action: TextAction = .fixSpelling
    @State private var running = false
    @State private var error: String? = nil
    @State private var language = TextAction.translateLanguage
    @State private var servicesOff = TextPage.servicesDisabled()
    @State private var copied = false

    static let languages = ["English", "French", "German", "Spanish", "Italian", "Portuguese", "Dutch",
                            "Japanese", "Korean", "Chinese", "Arabic", "Russian", "Polish", "Turkish"]

    var body: some View {
        HubScrollPage(page: .text) {
            HubTextBox(text: $input, placeholder: "Paste or type the text here…", minHeight: 140)

            VStack(alignment: .leading, spacing: 8) {
                HubLabel("Action")
                HubWrap(spacing: 6) {
                    ForEach(TextAction.allCases) { a in
                        HubChip(title: a.title, selected: action == a, accent: true) { action = a }
                    }
                }
                HStack(spacing: 10) {
                    if action == .translate {
                        Menu {
                            ForEach(Self.languages, id: \.self) { lang in
                                Button(lang) {
                                    language = lang
                                    UserDefaults.standard.set(lang, forKey: "translateLanguage")
                                }
                            }
                        } label: {
                            HubMenuLabel(text: "into \(language)")
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                    }
                    Button(running ? "Working…" : "Run") { run() }
                        .buttonStyle(HubButtonStyle(primary: true))
                        .disabled(running || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if running {
                        Button("Cancel") { TextActionRunner.shared.cancel() }
                            .buttonStyle(HubButtonStyle())
                    }
                    Spacer()
                }
                .padding(.top, 4)
            }

            if let error {
                HubCard(wash: NotchTheme.accent) {
                    Text(error).font(.plex(size: 12)).foregroundColor(NotchTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !output.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        HubLabel("Result")
                        Spacer()
                        Button(copied ? "Copied" : "Copy") {
                            NSPasteboard.copyText(output)
                            copied = true
                            Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
                        }
                        .buttonStyle(HubButtonStyle(small: true))
                        Button("Use as input") { input = output; output = "" }
                            .buttonStyle(HubButtonStyle(small: true))
                    }
                    Text(output)
                        .font(.plex(size: 12.5))
                        .foregroundColor(NotchTheme.ink)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).fill(NotchTheme.faintFill))
                        .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).strokeBorder(NotchTheme.faint, lineWidth: 0.5))
                }
            }

            servicesCard
        }
        .onAppear { servicesOff = Self.servicesDisabled() }
    }

    private var servicesCard: some View {
        HubCard(wash: servicesOff ? NotchTheme.warn : nil) {
            Text("Right-click selected text in any app → Services → Micro Manager: …")
                .font(.plex(size: 12, weight: .medium)).foregroundColor(NotchTheme.ink)
            Text(servicesOff
                 ? "Some of these entries are switched off. Turn them on in System Settings → Keyboard → Keyboard Shortcuts… → Services → Text."
                 : "The same \(TextAction.allCases.count) actions, from any app. The result shows in the notch with Replace and Copy.")
                .font(.plex(size: 11.5)).foregroundColor(NotchTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
            if servicesOff {
                Button("Open Keyboard settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension?Shortcuts") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(HubButtonStyle(small: true))
            }
        }
    }

    private func run() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !running else { return }
        running = true
        error = nil
        output = ""
        let chosen = action
        Task {
            do {
                let result = try await TextActionRunner.shared.run(chosen, on: text)
                output = result
                SoundEngine.shared.play("pop")
            } catch is CancellationError {
                // Cancelled from the button: nothing to say.
            } catch {
                self.error = error.localizedDescription
            }
            running = false
        }
    }

    /// True when the user switched one of our Services entries off (pbs keeps a record only for
    /// entries that were changed; absent means on).
    static func servicesDisabled() -> Bool {
        guard let bundle = Bundle.main.bundleIdentifier,
              let status = UserDefaults(suiteName: "pbs")?.dictionary(forKey: "NSServicesStatus") else { return false }
        for (key, value) in status where key.hasPrefix(bundle) {
            guard let entry = value as? [String: Any] else { continue }
            if let on = entry["enabled_services_menu"] as? Bool, !on { return true }
            if let on = entry["enabled_context_menu"] as? Bool, !on { return true }
        }
        return false
    }
}
