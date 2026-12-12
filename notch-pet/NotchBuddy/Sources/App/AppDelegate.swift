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
        // For makers: draw the island into pictures and quit. Nothing else starts on this
        // launch: no menu bar item, no island, no pet, nothing read or watched.
        if let folder = UserDefaults.standard.string(forKey: "islandPictures"), !folder.isEmpty {
            NSApp.setActivationPolicy(.prohibited)
            IslandRenderer.picturesThenQuit(in: folder, only: UserDefaults.standard.string(forKey: "islandPicturesOnly"))
            return
        }
        // For makers: draw every effect round the real cat into pictures and quit.
        if let folder = UserDefaults.standard.string(forKey: "effectPictures"), !folder.isEmpty {
            NSApp.setActivationPolicy(.prohibited)
            EffectPictures.drawThenQuit(in: folder)
            return
        }
        // For makers: play him through the desk's moves in the desk's own 3D view, into
        // pictures, and quit, to check that nothing of him is cut off.
        if let folder = UserDefaults.standard.string(forKey: "deskPictures"), !folder.isEmpty {
            NSApp.setActivationPolicy(.prohibited)
            DeskPictures.drawThenQuit(in: folder)
            return
        }
        // For makers: take a model as "Upload your own" would, into a folder, and quit.
        if let model = UserDefaults.standard.string(forKey: "petTry"), !model.isEmpty,
           let folder = UserDefaults.standard.string(forKey: "petFolder"), !folder.isEmpty {
            NSApp.setActivationPolicy(.prohibited)
            PetPicker.tryOutThenQuit(model, in: folder)
            return
        }
        // Ignore SIGPIPE — prevents crash when nb-hook closes socket before we write response
        signal(SIGPIPE, SIG_IGN)
        // Warm up Keychain cache on main thread BEFORE any poller or view touches it
        _ = KeychainStore.shared
        // He is a pet on the desk and a call in the notch, with no window of his own: only
        // the menu bar. The fork's app could also sit in the Dock.
        NSApp.setActivationPolicy(Features.classic && HubController.showInDock ? .regular : .accessory)
        setupMenuBarItem()
        setupIsland()
        // The rest of launch is the fork's: its text services, the Mac's vitals, its window.
        guard Features.classic else { return }
        TextServicesProvider.install()   // Notch Pet: right-click → Services → Fix spelling…
        MachineVitals.shared.start()
        // Opened by hand (Finder, Dock, Spotlight): the Coucou window shows. Not at login.
        if HubController.openAtLaunch && !HubController.launchedAtLogin() {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                // The very first time it opens on Start here. See HubController.launchPage.
                HubController.shared.show(HubController.launchPage())
            }
        }
    }


    /// micromanager://… and the older notchpet://… both reach this app.
    static func isOurs(_ url: URL) -> Bool {
        url.scheme == "micromanager" || url.scheme == "notchpet"
    }

    // MARK: - Open files from Finder ("Open With"), `open -a MicroManager file`, or a script.
    // Runs the same drop sequence as a drag onto the notch, so the flow can be tested without a mouse.
    func application(_ application: NSApplication, open urls: [URL]) {
        // notchpet://text/fixSpelling?text=…&source=com.apple.TextEdit
        for url in urls where Self.isOurs(url) && url.host == "render" { IslandRenderer.handle(url: url) }
        // notchpet://screen grabs the front window and opens the chat with it attached.
        for url in urls where Features.classic && Self.isOurs(url) && url.host == "screen" {
            Task { @MainActor in
                var tries = 0
                while self.islandController == nil && tries < 40 { try? await Task.sleep(for: .milliseconds(100)); tries += 1 }
                ScreenCapture.shared.askAboutScreen()
            }
        }
        // notchpet://chat?text=… opens the island chat and sends the text (Shortcuts, scripts, tests).
        // micromanager://desk calls the desk pet with his text box open. It only calls him:
        // what he does next still has to be said or typed by you.
        for url in urls where Self.isOurs(url) && url.host == "desk" {
            Task { @MainActor in
                var tries = 0
                while self.islandController == nil && tries < 40 { try? await Task.sleep(for: .milliseconds(100)); tries += 1 }
                // micromanager://desk/say?text=… runs a whole tidy, and only with a practice
                // folder (see DeskPetHost.pretend). A link can never move your real files.
                let words = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "text" }?.value
                if url.path == "/say", let words, DeskPetHost.shared.practiceFolder != nil {
                    DeskPetHost.shared.pretend(said: words)
                } else {
                    DeskPetHost.shared.call()
                }
            }
        }
        // micromanager://manager/… drives the manager, and only in practice (-managerPractice YES),
        // where what is "in front" is made up and nothing real is closed. A link can never
        // start him watching you or close a real tab.
        //   /start?task=…&minutes=…   /end
        //   /see?app=…&bundle=…&url=…&title=…   (/see alone: nothing in front)
        //   /answer?say=five|work|reopen
        for url in urls where Self.isOurs(url) && url.host == "manager" {
            Task { @MainActor in
                var tries = 0
                while self.islandController == nil && tries < 40 { try? await Task.sleep(for: .milliseconds(100)); tries += 1 }
                ManagerHost.shared.handle(link: url)
            }
        }
        // micromanager://hub/permissions (or any other page name) opens the hub on that page.
        // In a practice run, micromanager://hub/manager?picture=1 draws the whole page into a
        // PNG instead (the log says where), without showing a window or coming to the front.
        for url in urls where Self.isOurs(url) && url.host == "hub" {
            let page = HubPage(rawValue: url.lastPathComponent) ?? .chat
            let asked = Set(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.map(\.name) ?? [])
            let picture = asked.contains("picture")
            // ?picture=1&tall=6000 for a page that is longer than the usual picture.
            let tall = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
                .first { $0.name == "tall" }?.value.flatMap(Double.init)
            Task { @MainActor in
                let practice = ManagerHost.shared.practice || DeskPetHost.shared.practiceFolder != nil
                if picture, practice {
                    FileHandle.standardOutput.write(Data("picture: \(HubController.shared.snapshot(page, height: CGFloat(min(max(tall ?? 2200, 400), 9000))).path)\n".utf8))
                } else if practice, url.lastPathComponent == "close" {
                    HubController.shared.close()
                } else if practice, asked.contains("behind") {
                    // ?behind=1 opens the real window at the back, without coming to the front.
                    HubController.shared.show(page, quietly: true)
                } else if Features.classic {
                    // The hub is the fork's window. Outside a practice run nothing opens it.
                    HubController.shared.show(page)
                }
            }
        }
        // micromanager://studio/picture?clip=walk&at=0.3&facing=left&straight=1 draws the Studio's
        // platform at that moment into a PNG (the log says where). Practice only, no window.
        // &hit=1 draws him as he is on the frame a hit lands: white, and knocked aside.
        for url in urls where Self.isOurs(url) && url.host == "studio" {
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
            Task { @MainActor in
                guard ManagerHost.shared.practice || DeskPetHost.shared.practiceFolder != nil else { return }
                // /tune changes the tuning and /numbers the numbers in Blender, as the page does.
                if url.path == "/tune" { StudioPicture.tune(items); return }
                if url.path == "/numbers" { await StudioPicture.numbers(items); return }
                StudioPicture.take(clip: value("clip") ?? "idle", at: Double(value("at") ?? "") ?? 0,
                                   facing: StudioFacing(rawValue: value("facing") ?? "") ?? .front,
                                   gaze: StudioGaze(rawValue: value("eyes") ?? "") ?? .ahead,
                                   straightOn: value("straight") != nil, struck: value("hit") != nil)
            }
        }
        // micromanager://avatar/scolding plays one state on the character in the notch.
        for url in urls where Self.isOurs(url) && url.host == "avatar" {
            guard let state = BotState(rawValue: url.lastPathComponent) else { continue }
            Task { @MainActor in AvatarStatePlayer.play(state) }
        }
        for url in urls where Features.classic && Self.isOurs(url) && url.host == "chat" {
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
        let schemeURLs = urls.filter { Self.isOurs($0) && $0.host != "render" && $0.host != "chat" && $0.host != "screen" && $0.host != "desk" && $0.host != "hub" && $0.host != "avatar" && $0.host != "manager" }
        if Features.classic, !schemeURLs.isEmpty {
            Task { @MainActor in
                // At cold launch this runs before the island exists: wait for it.
                var tries = 0
                while self.islandController == nil && tries < 40 { try? await Task.sleep(for: .milliseconds(100)); tries += 1 }
                for url in schemeURLs { TextActionCenter.handle(url: url) }
            }
        }
        let files = urls.filter { $0.isFileURL }
        // A file dropped on the app opens the fork's upload panel.
        guard Features.classic, !files.isEmpty else { return }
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
        // Opened again while it is running (Finder, Spotlight): you are calling him.
        guard Features.classic else {
            ManagerHost.shared.callMe()
            return false
        }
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
        add("Open Meow-ager", #selector(openIsland))
        add(NSLocalizedString("Settings…", comment: ""), #selector(openSettings))
        return menu
    }

    // MARK: - Menu bar

    private func setupMenuBarItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem?.button else { return }
        // The fork's menu bar drawing went with its artwork. Until there is one of ours, the
        // system's cat, at the size macOS gives a menu bar symbol.
        if let drawn = NSImage(named: "MenuBarIcon") {
            drawn.size = NSSize(width: 24, height: 18)
            button.image = drawn
        } else {
            button.image = NSImage(systemSymbolName: "cat.fill", accessibilityDescription: "Meow-ager")
                ?? NSImage(systemSymbolName: "circle.fill", accessibilityDescription: "Meow-ager")
        }
        button.image?.accessibilityDescription = "Meow-ager"
        button.image?.isTemplate = true

        let menu = NSMenu()
        guard Features.classic else {
            // All there is: call him, set the day up again, quit. The rest is on the call.
            menu.addItem(withTitle: "Call Meow-ager", action: #selector(callHim), keyEquivalent: "")
            menu.addItem(withTitle: "Set up today…", action: #selector(setUpToday), keyEquivalent: "")
            menu.addItem(.separator())
            menu.addItem(withTitle: NSLocalizedString("Quit", comment: ""), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            statusItem?.menu = menu
            return
        }
        menu.addItem(withTitle: "Open Meow-ager", action: #selector(openIsland), keyEquivalent: "")
        menu.addItem(withTitle: "Focus session…", action: #selector(openManager), keyEquivalent: "")
        menu.addItem(withTitle: "Tidy the Desktop…", action: #selector(tidyDesktop), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Meow-ager Hub…", action: #selector(openHub), keyEquivalent: "")
        menu.addItem(withTitle: NSLocalizedString("Settings…", comment: ""), action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: NSLocalizedString("Quit", comment: ""), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        statusItem?.menu = menu
    }

    // MARK: - Actions

    /// He goes up into the notch and asks what you need.
    @objc private func callHim() {
        ManagerHost.shared.callMe()
    }

    /// The setup call again: today's hours and what to keep you off.
    @objc private func setUpToday() {
        ManagerHost.shared.ringToSetUp()
    }

    /// The Manager page, where a focus session is started and ended.
    @objc private func openManager() {
        HubController.shared.show(.manager)
    }

    @objc private func openIsland() {
        islandController?.fsm.openedExternally()
        islandController?.expand(to: .overview)
    }

    @objc private func tidyDesktop() {
        DeskPetHost.shared.call()
    }

    @objc private func openHub() {
        if AppState.shared.mode == .expanded { islandController?.collapse() }
        HubController.shared.show(.chat)
    }

    @objc private func openSettingsFromNotification(_ notification: Notification) {
        guard Features.classic else { return }
        if let section = notification.object as? String {
            UserDefaults.standard.set(section, forKey: "settingsSection")
        }
        openSettings()
    }

    @objc func openSettings() {
        // Settings are pages of the fork's window.
        guard Features.classic else { return }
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
        // The fork opens its home panel with a hello at launch. He rings instead (ManagerHost).
        if Features.classic { islandController?.fsm.launch() }
        if Features.agents { HookServer.shared.start() }
        NotificationCenter.default.addObserver(self, selector: #selector(openSettingsFromNotification(_:)),
                                               name: .openFullSettings, object: nil)
        // After the greeting ends, fly Mochi back to the desktop if it was there at last quit
        NotificationCenter.default.addObserver(forName: .greetComplete, object: nil, queue: .main) { _ in
            DesktopMochiController.shared.launchFlyIfNeeded()
        }
        if Features.classic {
            MailController.shared.start()
            ClaudeDesktopChatWatcher.shared.start()
        }
        // Micro Manager: the same character, out by the Dock when he is called.
        DeskPetHost.shared.start()
        // The manager: he rings to set the day up, then lives on the desk and watches for
        // the hours you gave him.
        ManagerHost.shared.start()
    }
}
