import AppKit
import DeskPet
import SwiftUI

/// The desk half of Micro Manager: the same character as the notch, out by the Dock,
/// tidying the Desktop the way you tell him to.
///
/// The work itself (the planner, the file mover, the walk) is the DeskPet package in
/// `octopus/01-desk-cleaner`. This class only plugs it into the app: the app's avatar,
/// the app's shortcut map, the app's look.
@MainActor
final class DeskPetHost: ObservableObject {
    static let shared = DeskPetHost()
    private init() {}

    /// hidden, listening, busy, telling, or visiting (the manager sent him over).
    @Published private(set) var state: Summon.State = .hidden
    /// How many files the last tidy moved. 0 means nothing to put back.
    @Published private(set) var lastTidyCount = 0
    /// Set when he is tidying a practice folder instead of the real Desktop.
    @Published private(set) var practiceFolder: URL?

    private var summon: Summon?

    // MARK: Settings

    static let voiceKey = "deskVoice"
    /// Listen through the microphone when he is called. Off: typing only.
    static var voice: Bool {
        get { UserDefaults.standard.object(forKey: voiceKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: voiceKey)
            shared.summon?.voice = newValue
        }
    }

    /// Start the app with `-deskPracticeFolder /some/folder` and he tidies that folder
    /// and leaves the real Desktop alone. For trying things out and for tests.
    static let practiceKey = "deskPracticeFolder"

    /// The keys that call him, as text ("⌃⌥C").
    static var shortcutName: String { ShortcutLogic.label(for: .tidyDesktop) }

    // MARK: Life

    func start() {
        guard summon == nil else { return }
        applyStyle()

        var options = Summon.Options()
        options.appName = "Micro Manager"
        // The shortcut lives in the app's own map (Settings → Shortcuts), so it can be
        // changed there and never clashes with the notch's shortcuts.
        options.ownsShortcut = false
        options.shortcutName = Self.shortcutName
        // The notch says hello at launch. He stays hidden until he is called.
        options.helloAtStart = false
        options.character = DeskAvatarCharacter()
        if let path = UserDefaults.standard.string(forKey: Self.practiceKey), !path.isEmpty {
            let folder = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
            options.practiceDesktop = folder
            practiceFolder = folder
        }

        let summon = Summon(options: options)
        // Nothing is asked at launch: the Permissions page in the hub is where that happens.
        summon.askPermissions = false
        summon.voice = Self.voice
        summon.onStateChange = { [weak self, weak summon] new in
            self?.state = new
            self?.lastTidyCount = summon?.lastTidyCount ?? 0
        }
        summon.start()
        self.summon = summon
        lastTidyCount = summon.lastTidyCount
    }

    /// The desk shortcut went down or came up (from HotKeyCenter).
    func shortcut(_ pressed: Bool) { summon?.shortcut(pressed) }

    /// Bring him out with his text box open.
    func call() { summon?.call() }

    /// Return every file from the last tidy to where it was.
    func putBack() { summon?.putBack() }

    /// For tests: act as if these words were said, and run the whole visit on screen.
    /// Only with a practice folder. On the real Desktop the words must come from you.
    func pretend(said words: String) {
        guard practiceFolder != nil else { return }
        summon?.pretend(said: words)
    }

    // MARK: Tidying without being asked

    /// How many loose files sit on the Desktop (or the practice folder). nil if he may not look.
    func looseFileCount() -> Int? { summon?.looseFileCount() }

    /// He comes out and tidies with these words, as if you had said them.
    func tidyUnasked(_ instruction: String) -> Bool { summon?.tidyUnasked(instruction) ?? false }

    // MARK: The manager's visit

    /// He marches to a point on the screen and stands there. False if he is in the
    /// middle of a tidy or listening to you: the tidy comes first.
    func visit(at screenPoint: NSPoint, saying line: String?) async -> Bool {
        await summon?.visit(at: screenPoint, saying: line) ?? false
    }

    /// Where he is on the screen while he is out on the desk. Nil while he is away.
    var whereHeIs: NSRect? { summon?.whereHeIs }

    /// Change his pose and his words while he stands at the window.
    func strike(_ pose: CharacterView.Pose, saying line: String?) {
        summon?.strike(pose, saying: line)
    }

    /// He walks back to the Dock and goes away.
    func leave(saying line: String? = nil) async {
        await summon?.leave(saying: line)
    }

    // MARK: Look

    /// The desk pet's text box and name tags take the app's tokens (NotchTheme), so the
    /// desk and the hub change together when the design changes.
    private func applyStyle() {
        func plex(_ name: String, _ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
            NSFont(name: name, size: size) ?? .monospacedSystemFont(ofSize: size, weight: weight)
        }
        var style = DeskStyle()
        style.boxFill = NSColor(NotchTheme.paper).withAlphaComponent(0.97)
        style.boxBorder = NSColor(NotchTheme.rule)
        style.boxCorner = NotchTheme.cornerCard
        style.boxIsDark = false
        style.text = NSColor(NotchTheme.ink)
        style.textHint = NSColor(NotchTheme.muted)
        style.textQuestion = NSColor(NotchTheme.muted)
        style.font = plex("IBMPlexMono-Regular", 12.5, .regular)
        style.questionFont = plex("IBMPlexMono-Regular", 11, .regular)
        style.tagFont = plex("IBMPlexMono-Medium", 10, .medium)
        style.tagText = NSColor(NotchTheme.ink)
        style.tagFill = NSColor(NotchTheme.paper).withAlphaComponent(0.97)
        style.tagCorner = NotchTheme.cornerPill
        DeskStyle.current = style
    }
}
