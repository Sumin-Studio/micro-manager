import AppKit
import OctopusKit

/// Asks Finder where each icon sits on the Desktop, so he can walk to it.
/// macOS asks once whether Octopus may talk to Finder.
@MainActor
enum DesktopIcons {
    private static let script = NSAppleScript(source: """
    with timeout of 5 seconds
        tell application "Finder" to return {name, desktop position} of every item of desktop
    end timeout
    """)

    /// Icon centres by file name, in screen points (y grows upward).
    /// Empty if Finder will not say, for example when it was not allowed.
    static func positions() -> [String: NSPoint] {
        guard let screen = NSScreen.screens.first, let script else { return [:] }
        var problem: NSDictionary?
        let answer = script.executeAndReturnError(&problem)
        guard problem == nil, answer.numberOfItems == 2,
              let names = answer.atIndex(1), let spots = answer.atIndex(2),
              names.numberOfItems == spots.numberOfItems
        else { return [:] }

        var found: [String: NSPoint] = [:]
        // A lone item comes back as itself, not as a list of one.
        if names.descriptorType != typeAEList {
            if let name = names.stringValue, spots.numberOfItems == 2 {
                found[Mover.looseName(name)] = point(spots, on: screen)
            }
            return found
        }
        guard names.numberOfItems > 0 else { return found }
        for index in 1...names.numberOfItems {
            guard let name = names.atIndex(index)?.stringValue, let spot = spots.atIndex(index),
                  spot.numberOfItems == 2 else { continue }
            found[Mover.looseName(name)] = point(spot, on: screen)
        }
        return found
    }

    /// Finder counts from the top left of the screen. AppKit counts from the bottom left.
    private static func point(_ spot: NSAppleEventDescriptor, on screen: NSScreen) -> NSPoint {
        let x = CGFloat(spot.atIndex(1)?.int32Value ?? 0)
        let y = CGFloat(spot.atIndex(2)?.int32Value ?? 0)
        return NSPoint(x: screen.frame.minX + x, y: screen.frame.maxY - y)
    }
}
