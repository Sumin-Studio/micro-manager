import AppKit
import ApplicationServices

/// Where the Dock is on a screen. Values are AppKit screen points
/// (x grows to the right, y grows upward from the bottom of the screen).
struct Dock: Equatable {
    enum Source: String {
        case trash   // exact: macOS told us where the Trash is
        case guess   // worked out from the Dock settings, can be a little off
        case corner  // no Dock at the bottom, use the bottom right corner
        case gone    // a full-screen app is in front: no Dock to stand on, so the bottom of the screen
    }

    /// Top edge of the Dock. The character's feet go here.
    let top: CGFloat
    /// Right end of the Dock, by the Trash.
    let rightEnd: CGFloat
    let source: Source

    /// A full-screen app is in front of this screen, so there is no Dock on it. macOS has
    /// no call that says so. This goes by the windows on screen: normal windows that reach
    /// the bottom edge, are nearly the screen's height (a full-screen window starts under
    /// the notch) and between them span its width (two, side by side, in a split view).
    /// Only where the windows are is read, never whose they are or what is in them.
    static func isCovered(_ screen: NSScreen) -> Bool {
        guard let main = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return false }
        // Window places count down from the top of the main screen.
        let frame = screen.frame
        let area = CGRect(x: frame.minX, y: main.frame.maxY - frame.maxY, width: frame.width, height: frame.height)
        let me = Int(ProcessInfo.processInfo.processIdentifier)
        var spans: [ClosedRange<CGFloat>] = []
        for window in list {
            guard window[kCGWindowLayer as String] as? Int == 0,
                  window[kCGWindowOwnerPID as String] as? Int != me,
                  (window[kCGWindowAlpha as String] as? Double ?? 1) > 0.01,
                  let box = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: box) else { continue }
            guard abs(bounds.maxY - area.maxY) <= 1, bounds.minY <= area.minY + 60,
                  bounds.minX >= area.minX - 1, bounds.maxX <= area.maxX + 1 else { continue }
            spans.append(bounds.minX...bounds.maxX)
        }
        // From the left edge to the right, with no gap wider than a split view's divider.
        var reached = area.minX
        for span in spans.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if span.lowerBound > reached + 16 { break }
            reached = max(reached, span.upperBound)
        }
        return reached >= area.maxX - 1
    }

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
