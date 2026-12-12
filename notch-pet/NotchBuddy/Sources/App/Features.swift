import Foundation

/// Parts of the app that came with the fork and are switched off for now.
enum Features {
    /// Watching coding agents: the Claude Code card in the island's home, the office (the
    /// Agents page), the hooks in ~/.claude/settings.json and the server they talk to.
    /// Off since 12 Dec 2026: the user asked for the card to come out of Meow-ager.
    /// The code is all still here, so `true` brings it back as it was.
    ///
    /// While it is off the island has no home panel, nothing listens for hooks, and the
    /// hub has no Agents page. The one card the island always held (`AppState.mainPillId`)
    /// stays loaded but is never drawn, so the island opens, folds and hides as before.
    static let agents = false

    /// Everything the fork put in front of people that is not the manager: the island's
    /// home panel and its chat, the hub window, the launch hello, hover to peek, the global
    /// shortcuts, files dropped on the notch, the text services, mail and the Mac's vitals.
    /// Off since 12 Dec 2026. The user, after trying the first build: "The new UI should be
    /// the default UI going forward. I don't know why there is any old UI here", and
    /// "treat it as a very simple tool".
    ///
    /// While it is off the app is three things, all in the cosy look from the user's Figma:
    /// his call in the island (the setup call, and the call you ask for), his words, and
    /// him on the desk. Nothing here opens the hub window or the island's home. The hub's
    /// pages are still in the code for makers (the practice links draw them into pictures),
    /// and nothing a user can press leads to them.
    static let classic = false
}
