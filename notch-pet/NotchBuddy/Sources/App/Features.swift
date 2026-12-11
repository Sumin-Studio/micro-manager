import Foundation

/// Parts of the app that came with the fork and are switched off for now.
enum Features {
    /// Watching coding agents: the Claude Code card in the island's home, the office (the
    /// Agents page), the hooks in ~/.claude/settings.json and the server they talk to.
    /// Off since 12 Dec 2026: the user asked for the card to come out of Meow-ager.
    /// The code is all still here, so `true` brings it back as it was.
    ///
    /// While it is off the home shows `ManagerHomeView`, nothing listens for hooks, and the
    /// hub has no Agents page. The one card the island always held (`AppState.mainPillId`)
    /// stays loaded but is never drawn, so the island opens, folds and hides as before.
    static let agents = false
}
