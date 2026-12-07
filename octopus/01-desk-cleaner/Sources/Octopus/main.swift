import AppKit
import DeskPet

// Octopus, the desk pet on its own: press Control + Option + Space, he appears
// on the Dock already listening. Say or type how to tidy the Desktop and he
// does it. Right-click him for "put it back" and Quit.
//
// This small app is for trying the desk pet without the rest of Micro Manager.
// He is the red circle here. The Micro Manager app links the same DeskPet code
// and gives him the avatar from the notch.

// Testing helpers that need no window (see DevTool.swift).
if let tool = DevTool(CommandLine.arguments) {
    Task {
        await tool.run()
        exit(0)
    }
    dispatchMain()
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var summon: Summon?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let arguments = CommandLine.arguments
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
            return arguments[index + 1]
        }

        var options = Summon.Options()
        // `--practice /some/folder`: tidy that folder and leave the real Desktop alone.
        if let folder = value(after: "--practice") {
            options.practiceDesktop = URL(fileURLWithPath: (folder as NSString).expandingTildeInPath)
        }
        let summon = Summon(options: options)
        self.summon = summon

        if arguments.contains("--no-voice") { summon.voice = false }
        if let seconds = value(after: "--linger").flatMap(Double.init) { summon.linger = seconds }

        // `--say "words"`: as if those words were said. Runs the whole visit on screen.
        if let words = value(after: "--say") {
            summon.askPermissions = false
            summon.onReady = { [summon] in summon.pretend(said: words) }
        }
        // A practice folder needs nothing from macOS, so nothing is asked.
        if arguments.contains("--no-ask") || options.practiceDesktop != nil { summon.askPermissions = false }

        summon.start()

        // `--check`: print where he stands, test click pass-through, then exit.
        if arguments.contains("--check") {
            let check = summon.selfCheck()
            check.lines.forEach { out($0) }
            exit(check.passed ? 0 : 1)
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)  // no Dock icon of its own
app.run()
