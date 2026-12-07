import AppKit
import ApplicationServices

/// Where the Dock is on a screen. Values are AppKit screen points
/// (x grows to the right, y grows upward from the bottom of the screen).
struct Dock: Equatable {
    enum Source: String {
        case trash   // exact: macOS told us where the Trash is
        case guess   // worked out from the Dock settings, can be a little off
        case corner  // no Dock at the bottom, use the bottom right corner
    }

    /// Top edge of the Dock. The character's feet go here.
    let top: CGFloat
    /// Right end of the Dock, by the Trash.
    let rightEnd: CGFloat
    let source: Source

    static func find(on screen: NSScreen) -> Dock {
        let full = screen.frame
        let usable = screen.visibleFrame

        // The Dock's height is the gap under the usable part of the screen.
        // No gap means the Dock is on a side or hidden.
        guard usable.minY - full.minY >= 1 else {
            return Dock(top: usable.minY, rightEnd: usable.maxX - 8, source: .corner)
        }
        if let x = trashRightEdge(), x > full.minX, x <= full.maxX {
            return Dock(top: usable.minY, rightEnd: x, source: .trash)
        }
        return Dock(top: usable.minY, rightEnd: guessRightEnd(on: screen), source: .guess)
    }

    // MARK: Exact: ask macOS where the Trash sits

    /// macOS only says where the Trash is to apps allowed under Accessibility.
    static var canSeeTrash: Bool { AXIsProcessTrusted() }

    /// Shows the macOS prompt for Accessibility. Only call this from a real click.
    static func askToSeeTrash() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    private static func trashRightEdge() -> CGFloat? {
        guard canSeeTrash,
              let dock = NSRunningApplication
                  .runningApplications(withBundleIdentifier: "com.apple.dock").first
        else { return nil }

        let app = AXUIElementCreateApplication(dock.processIdentifier)
        for list in children(of: app) {
            for item in children(of: list) where string(item, kAXSubroleAttribute) == "AXTrashDockItem" {
                guard let origin: CGPoint = value(item, kAXPositionAttribute, .cgPoint),
                      let size: CGSize = value(item, kAXSizeAttribute, .cgSize)
                else { return nil }
                return origin.x + size.width
            }
        }
        return nil
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        var ref: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &ref)
        return ref as? [AXUIElement] ?? []
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var ref: CFTypeRef?
        AXUIElementCopyAttributeValue(element, attribute as CFString, &ref)
        return ref as? String
    }

    private static func value<T>(_ element: AXUIElement, _ attribute: String, _ type: AXValueType) -> T? {
        var ref: CFTypeRef?
        AXUIElementCopyAttributeValue(element, attribute as CFString, &ref)
        guard let ref, CFGetTypeID(ref) == AXValueGetTypeID() else { return nil }
        let result = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { result.deallocate() }
        guard AXValueGetValue(ref as! AXValue, type, result) else { return nil }
        return result.pointee
    }

    // MARK: Guess: count the Dock's tiles

    /// The Dock is centred, so its right end is half its width from the middle.
    /// Width is tile count times tile size. Minimised windows are not counted
    /// (they cannot be seen without Accessibility), so this can land a bit left.
    static func guessRightEnd(on screen: NSScreen) -> CGFloat {
        let prefs = UserDefaults(suiteName: "com.apple.dock")
        let tileSize = prefs?.double(forKey: "tilesize") ?? 0
        let slot = CGFloat(tileSize > 0 ? tileSize : 48) + 2
        let separator: CGFloat = 20

        func bundleIDs(_ key: String) -> [String] {
            (prefs?.array(forKey: key) as? [[String: Any]] ?? []).compactMap {
                ($0["tile-data"] as? [String: Any])?["bundle-identifier"] as? String
            }
        }
        let pinned = Set(bundleIDs("persistent-apps")).union(["com.apple.finder"])
        let running = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap(\.bundleIdentifier)
        // Apps in the Dock that are not pinned: open ones and recent ones.
        let extra = Set(running + bundleIDs("recent-apps")).subtracting(pinned)
        let folders = prefs?.array(forKey: "persistent-others")?.count ?? 0

        let tiles = pinned.count + extra.count + folders + 1  // + 1 for the Trash
        let separators = extra.isEmpty ? 1 : 2
        let width = min(CGFloat(tiles) * slot + CGFloat(separators) * separator, screen.frame.width)
        return screen.frame.midX + width / 2
    }
}
