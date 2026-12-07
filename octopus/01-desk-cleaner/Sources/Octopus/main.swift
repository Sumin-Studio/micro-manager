import AppKit
import OctopusKit

// Octopus, Part 1: press Control + Option + Space, he appears on the Dock
// already listening. Say or type how to tidy the Desktop and he does it.
// Right-click him for "put it back" and Quit.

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
    let summon = Summon()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let arguments = CommandLine.arguments
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
            return arguments[index + 1]
        }
        if arguments.contains("--no-voice") { summon.voice = false }
        if let seconds = value(after: "--linger").flatMap(Double.init) { summon.linger = seconds }

        let stage = summon.stage
        // `--say "words"`: as if those words were said. Runs the whole visit on screen.
        if let words = value(after: "--say") {
            summon.askPermissions = false
            summon.onReady = { [summon] in summon.pretend(said: words) }
        }
        if arguments.contains("--no-ask") { summon.askPermissions = false }

        summon.start()

        // `--check`: print where he stands, test click pass-through, then exit.
        if arguments.contains("--check") {
            if let dock = stage.dock {
                out("Dock top \(dock.top), right end \(dock.rightEnd) (\(dock.source.rawValue)), circle at \(stage.sprite.frame)")
            }
            let circle = stage.sprite.frame
            let box = stage.box.frame
            let onHim = stage.wantsMouse(at: NSPoint(x: circle.midX, y: circle.midY))
            let onBox = stage.wantsMouse(at: NSPoint(x: box.midX, y: box.midY))
            let corner = stage.wantsMouse(at: NSPoint(x: circle.minX + 1, y: circle.minY + 1))
            let far = stage.wantsMouse(at: NSPoint(x: circle.midX, y: circle.maxY + 200))
            out("check: click on circle caught = \(onHim), on text box caught = \(onBox), corner passes = \(!corner), elsewhere passes = \(!far)")
            out("check: window level = \(stage.window.level.rawValue), window frame = \(stage.window.frame), box = \(box)")
            exit(onHim && onBox && !corner && !far ? 0 : 1)
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)  // no Dock icon of its own
app.run()
