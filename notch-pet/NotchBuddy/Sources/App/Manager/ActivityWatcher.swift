import AppKit
import ApplicationServices
import ManagerKit

/// Reads what is in front of you: the app, its window's title, the browser tab, and how
/// long since you touched the Mac.
///
/// It never makes macOS ask for anything. What is not allowed yet comes back empty, and
/// the Permissions page is where it gets allowed. Nothing it reads is written to disk or
/// sent anywhere.
@MainActor
enum ActivityWatcher {
    static func look() async -> Seen? {
        guard let app = NSWorkspace.shared.frontmostApplication, let name = app.localizedName else { return nil }
        let bundleID = app.bundleIdentifier ?? ""
        var seen = Seen(app: name, bundleID: bundleID, idle: idleSeconds(), scrolling: isScrolling())
        seen.title = windowTitle(of: app)
        if let browser = Browser.with(bundleID: bundleID), browser.family != .unreadable,
           await BrowserTabs.access(to: browser) == .allowed,
           let tab = await BrowserTabs.frontTab(of: browser) {
            seen.url = tab.url
            if seen.title == nil { seen.title = tab.title }
        }
        return seen
    }

    /// Seconds since the last key press, click or mouse move. Needs no permission.
    static func idleSeconds() -> TimeInterval {
        guard let anyInput = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    /// The wheel or the trackpad scrolled in the last few seconds and no key was pressed:
    /// scrolling, not writing. Needs no permission: macOS only says how long ago, not what.
    static func isScrolling() -> Bool {
        let wheel = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .scrollWheel)
        let key = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
        return wheel < 4 && key > 10
    }

    /// The title of the app's front window. nil until Accessibility is allowed.
    static func windowTitle(of app: NSRunningApplication) -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        // A busy app must not hold this app up.
        AXUIElementSetMessagingTimeout(element, 0.3)
        var window: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &window) == .success,
              let window, CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        var title: CFTypeRef?
        // swiftlint:disable:next force_cast
        guard AXUIElementCopyAttributeValue(window as! AXUIElement, kAXTitleAttribute as CFString, &title) == .success else { return nil }
        return title as? String
    }

    /// Where the app's front window is on screen (AppKit coordinates). Needs no permission:
    /// macOS gives every window's outline, just not what is in it.
    static func frontWindowFrame(ofAppWith bundleID: String) -> NSRect? {
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
              let mainHeight = NSScreen.screens.first?.frame.height else { return nil }
        for window in list {
            guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
                  (window[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  rect.width > 200, rect.height > 150 else { continue }
            // The list is front to back, measured from the top left. AppKit measures from the bottom left.
            return NSRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height)
        }
        return nil
    }
}
