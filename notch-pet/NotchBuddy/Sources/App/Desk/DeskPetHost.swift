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
        options.appName = "Meow-ager"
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
            // One of him at a time: while he is out on the desk the notch does not draw him.
            AppState.shared.outOnDesk = new != .hidden
        }
        summon.onChoice = { [weak self] place in self?.onChoice(place) }
        summon.onClick = { [weak self] in self?.onClick() }
        // His drop when a full-screen app takes the Dock away lands as his clip does.
        summon.fallTime = { SceneAvatar.fall }
        // He lives on the desk: when he is done with something he rests at his spot.
        summon.staysOut = !Features.classic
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

    // MARK: Living on the desk

    /// You clicked him.
    var onClick: () -> Void = {}

    /// His spot by the Dock, where he lives: the middle of him, in screen points.
    var homeSpot: NSPoint { summon?.homeSpot ?? NSPoint(x: 400, y: 120) }

    /// He is out, at his spot, with nothing on.
    var isResting: Bool { summon?.isResting ?? false }

    /// He is out and standing somewhere, not on his way: he can be given words.
    var isStanding: Bool { summon?.isStanding ?? false }

    /// He comes out at his spot with no drop and no walk. False if he is busy.
    func comeOut() -> Bool { summon?.comeOut() ?? false }

    /// He walks back to his spot and rests there. False if another move took over.
    func goHome(as walking: CharacterView.Pose = .walk) async -> Bool {
        await summon?.goHome(as: walking) ?? false
    }

    /// He tidies with these words from where he lives on the desk, as if you had said them.
    func tidyFromDesk(_ instruction: String) async -> Bool {
        await summon?.tidyFromDesk(instruction) ?? false
    }

    // MARK: The manager's visit

    /// One of the answers under his words on the desk was pressed: its place in the list.
    var onChoice: (Int) -> Void = { _ in }

    /// Where he drops out of and springs back into: just under the middle of the notch, in
    /// screen points. The menu bar is drawn over the stage, so he comes out from behind it.
    var notchPoint: NSPoint {
        let screen = NSScreen.screens.first?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let notch = AppState.shared.hasNotch ? AppState.shared.notchHeight : NSStatusBar.system.thickness
        return NSPoint(x: screen.midX, y: screen.maxY - notch * 0.6)
    }

    /// The height of his middle when he stands on the Dock line, in screen points.
    var floorHeight: CGFloat { summon?.floorHeight ?? 60 }

    /// Where he lands when he drops straight out of the notch with nowhere to go: as far
    /// down as his fall takes him, and no lower than the Dock line.
    var landingSpot: NSPoint {
        let top = notchPoint
        return NSPoint(x: top.x, y: max(floorHeight, top.y - max(60, Summon.reach(falling: SceneAvatar.fall))))
    }

    /// He drops out of the notch, lands below it and goes to a point on the screen, then
    /// stands there as `stand`. `walking` is how he goes over (cross: `.march`; calm: `.stroll`).
    /// `landed` is called as he touches down. False if he is in the middle of a tidy or
    /// listening to you: the tidy comes first.
    func comeDown(to screenPoint: NSPoint, saying line: String?, choices: [String] = [],
                  walking: CharacterView.Pose = .march, stand: CharacterView.Pose = .scold,
                  landed: (() -> Void)? = nil) async -> Bool {
        await summon?.visit(at: screenPoint, from: notchPoint, fall: SceneAvatar.fall, settle: SceneAvatar.settle,
                            saying: line, choices: choices, landed: landed, walking: walking, stand: stand) ?? false
    }

    /// He is already out: he goes over to another point (a march to a new window, a stroll).
    func move(to screenPoint: NSPoint, as walking: CharacterView.Pose, then stand: CharacterView.Pose,
              saying line: String? = nil, choices: [String] = []) async -> Bool {
        await summon?.move(to: screenPoint, as: walking, then: stand, saying: line, choices: choices) ?? false
    }

    /// He walks under the notch and springs back up into it.
    func goUp() async {
        await summon?.goUp(into: notchPoint, crouch: SceneAvatar.crouch, rise: SceneAvatar.rise)
    }

    /// Where he is on the screen while he is out on the desk. Nil while he is away.
    var whereHeIs: NSRect? { summon?.whereHeIs }

    /// Where his body is on the screen while he is out: him, not the whole of his view.
    var whereHisBodyIs: NSRect? { summon?.whereHisBodyIs }

    /// Change his pose and his words while he is out. `choices` go under the words.
    func strike(_ pose: CharacterView.Pose, saying line: String?, choices: [String] = []) {
        summon?.strike(pose, saying: line, choices: choices)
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
        // His words on the desk are his cosy speech bubble, the same as under the notch (Simon's
        // Figma "Speech bubble", 11 Dec 2026): soft cream with no outline and a faint warm shadow,
        // big round corners, his words in rounded warm brown, and your answers under them as a
        // cosy dialogue's choices, a coral pointer by the picked one. All from `Cosy` in NotchTheme.
        style.speechBare = false
        style.textShadow = .clear
        style.boxFill = NSColor(Cosy.Colour.bubble)
        style.boxGradient = []
        style.boxBorder = .clear
        style.boxBorderWidth = 0
        style.boxRim = nil
        style.boxShadow = NSColor(Cosy.Effect.bubbleDrop.colour)
        style.boxShadowRadius = Cosy.Effect.bubbleDrop.radius
        style.boxShadowY = Cosy.Effect.bubbleDrop.y
        style.boxCorner = Cosy.Corner.bubble
        style.boxPadX = Cosy.Space.bubbleSide
        style.boxPadY = Cosy.Space.bubbleBottom
        style.boxIsDark = false
        style.text = NSColor(Cosy.Colour.ink)
        style.textHint = NSColor(Cosy.Colour.inkSoft)
        style.textQuestion = NSColor(Cosy.Colour.tab)
        style.font = Cosy.Words.lineNS
        style.textLineSpacing = Cosy.Words.lineSpacing
        style.questionFont = Cosy.Words.smallNS
        style.tagFont = plex("IBMPlexMono-Medium", 10, .medium)
        style.tagText = NSColor(NotchTheme.ink)
        style.tagFill = NSColor(NotchTheme.paper).withAlphaComponent(0.97)
        style.tagCorner = NotchTheme.cornerPill
        style.chipFont = Cosy.Words.lineNS
        style.chipText = NSColor(Cosy.Colour.inkSoft)
        style.chipFirstText = NSColor(Cosy.Colour.ink)
        style.chipFill = .clear
        style.chipFirstFill = nil
        style.chipBorder = .clear
        style.chipShadow = .clear
        style.chipHeight = 32
        style.chipPadX = Cosy.Space.choicePad.leading
        style.chipPadRight = Cosy.Space.choicePad.trailing
        style.chipGap = 0
        style.chipTop = 10
        style.chipPointer = NSColor(Cosy.Colour.mark)
        style.chipPointerSize = Cosy.Size.pointer
        style.chipPointerGap = Cosy.Space.choiceGap
        // nil: the answers are choices, not a tab bar.
        style.trayFill = nil
        style.chipSymbol = { ManagerHost.shared.deskSymbol(for: $0) }
        DeskStyle.current = style
    }
}
