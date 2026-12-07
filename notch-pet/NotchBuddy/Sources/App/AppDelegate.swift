import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?
    private(set) var islandController: IslandWindowController?

    func applicationWillTerminate(_ notification: Notification) {
        HotKeyCenter.shared.unregisterAll()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ignore SIGPIPE — prevents crash when nb-hook closes socket before we write response
        signal(SIGPIPE, SIG_IGN)
        // Warm up Keychain cache on main thread BEFORE any poller or view touches it
        _ = KeychainStore.shared
        // In the Dock like a regular app, or only in the menu bar.
        NSApp.setActivationPolicy(HubController.showInDock ? .regular : .accessory)
        setupMenuBarItem()
        setupIsland()
        TextServicesProvider.install()   // Notch Pet: right-click → Services → Fix spelling…
        MachineVitals.shared.start()
        // Opened by hand (Finder, Dock, Spotlight): the Coucou window shows. Not at login.
        if HubController.openAtLaunch && !HubController.launchedAtLogin() {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                HubController.shared.show()
            }
        }
    }


    // MARK: - Notch Pet: open files from Finder ("Open With"), `open -a NotchPet file`, or a script.
    // Runs the same drop sequence as a drag onto the notch, so the flow can be tested without a mouse.
    func application(_ application: NSApplication, open urls: [URL]) {
        // notchpet://text/fixSpelling?text=…&source=com.apple.TextEdit
        for url in urls where url.scheme == "notchpet" && url.host == "render" { IslandRenderer.handle(url: url) }
        // notchpet://screen grabs the front window and opens the chat with it attached.
        for url in urls where url.scheme == "notchpet" && url.host == "screen" {
            Task { @MainActor in
                var tries = 0
                while self.islandController == nil && tries < 40 { try? await Task.sleep(for: .milliseconds(100)); tries += 1 }
                ScreenCapture.shared.askAboutScreen()
            }
        }
        // notchpet://chat?text=… opens the island chat and sends the text (Shortcuts, scripts, tests).
        for url in urls where url.scheme == "notchpet" && url.host == "chat" {
            let text = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "text" }?.value ?? ""
            Task { @MainActor in
                var tries = 0
                while self.islandController == nil && tries < 40 { try? await Task.sleep(for: .milliseconds(100)); tries += 1 }
                NotificationCenter.default.post(name: .hookExpand, object: IslandView.prompt)
                guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                let state = AppState.shared
                state.chatHistory.append(ChatMessage(role: .user, content: text))
                state.stateOverride = .thinking
                await ClaudeService.shared.chat(query: text, context: state.promptContext, state: state)
            }
        }
        let schemeURLs = urls.filter { $0.scheme == "notchpet" && $0.host != "render" && $0.host != "chat" && $0.host != "screen" }
        if !schemeURLs.isEmpty {
            Task { @MainActor in
                // At cold launch this runs before the island exists: wait for it.
                var tries = 0
                while self.islandController == nil && tries < 40 { try? await Task.sleep(for: .milliseconds(100)); tries += 1 }
                for url in schemeURLs { TextActionCenter.handle(url: url) }
            }
        }
        let files = urls.filter { $0.isFileURL }
        guard !files.isEmpty else { return }
        Task { @MainActor in
            let state = AppState.shared
            state.fileDragOver = true
            UploadSequenceEngine.shared.enterZone(x: 320, y: 88)
            NotificationCenter.default.post(name: .hookExpand, object: IslandView.upload)
            NotificationCenter.default.post(name: .botMorphTo, object: CGFloat(1))
            // Let the island expand and the avatar follow for a beat, like a real drag would.
            try? await Task.sleep(for: .milliseconds(500))
            UploadSequenceEngine.shared.updateCursor(x: 200, y: 100)
            try? await Task.sleep(for: .milliseconds(400))
            await FileDropHandler.handle(urls: files, state: state)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // A click on the Dock icon: the Coucou window.
        HubController.shared.show()
        return true
    }

    /// Right-click on the Dock icon.
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        add(String(localized: "Open Notch Pet"), #selector(openIsland))
        add(NSLocalizedString("Settings…", comment: ""), #selector(openSettings))
        return menu
    }

    // MARK: - Menu bar

    private func setupMenuBarItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem?.button else { return }
        button.image = NSImage(named: "MenuBarIcon") ?? NSImage(systemSymbolName: "circle.fill", accessibilityDescription: "Notch Pet")
        button.image?.size = NSSize(width: 24, height: 18)
        button.image?.accessibilityDescription = "Notch Pet"
        button.image?.isTemplate = true

        let menu = NSMenu()
        menu.addItem(withTitle: NSLocalizedString("Open Notch Pet", comment: ""), action: #selector(openIsland), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Notch Pet Hub…", action: #selector(openHub), keyEquivalent: "")
        menu.addItem(withTitle: NSLocalizedString("Settings…", comment: ""), action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: NSLocalizedString("Quit", comment: ""), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        statusItem?.menu = menu
    }

    // MARK: - Actions

    @objc private func openIsland() {
        islandController?.fsm.openedExternally()
        islandController?.expand(to: .overview)
    }

    @objc private func openHub() {
        if AppState.shared.mode == .expanded { islandController?.collapse() }
        HubController.shared.show(.chat)
    }

    @objc private func openSettingsFromNotification(_ notification: Notification) {
        if let section = notification.object as? String {
            UserDefaults.standard.set(section, forKey: "settingsSection")
        }
        openSettings()
    }

    @objc func openSettings() {
        // The island floats above every window; fold it away so it can't cover Settings.
        if AppState.shared.mode == .expanded { islandController?.collapse() }
        // Everything in one place: Settings are the notch's pages of the Coucou window.
        let section = UserDefaults.standard.string(forKey: "settingsSection") ?? "general"
        HubController.shared.show(HubPage.forSettings(section))
    }

    // MARK: - Island setup

    private func setupIsland() {
        islandController = IslandWindowController()
        islandController?.showWindow(nil)
        islandController?.fsm.launch()
        HookServer.shared.start()
        NotificationCenter.default.addObserver(self, selector: #selector(openSettingsFromNotification(_:)),
                                               name: .openFullSettings, object: nil)
        // After the greeting ends, fly Mochi back to the desktop if it was there at last quit
        NotificationCenter.default.addObserver(forName: .greetComplete, object: nil, queue: .main) { _ in
            DesktopMochiController.shared.launchFlyIfNeeded()
        }
        MailController.shared.start()
        ClaudeDesktopChatWatcher.shared.start()
    }
}
