import SwiftUI
import AppKit

@main
struct NotchBuddyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        // The Settings scene is the hub's Settings page; ⌘, opens it there.
        Settings {
            SettingsPage(router: HubController.shared.router)
                .frame(width: 720, height: 560)
        }
        #if !APPSTORE
        .commands {
            // ⌘, and Coucou → Settings… open the notch's pages of the Coucou window.
            CommandGroup(replacing: .appSettings) {
                Button(NSLocalizedString("Settings…", comment: "")) {
                    delegate.openSettings()
                }
                .keyboardShortcut(",")
            }
        }
        #endif
    }
}
