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

    /// The middle of the red close button on the app's front window (AppKit coordinates).
    /// nil until Accessibility is allowed, or for a window without one.
    static func closeButton(ofAppWith bundleID: String) -> NSPoint? {
        guard AXIsProcessTrusted(),
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first,
              let mainHeight = NSScreen.screens.first?.frame.height else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.3)
        var window: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &window) == .success,
              let window, CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        var button: CFTypeRef?
        // swiftlint:disable:next force_cast
        guard AXUIElementCopyAttributeValue(window as! AXUIElement, kAXCloseButtonAttribute as CFString, &button) == .success,
              let button, CFGetTypeID(button) == AXUIElementGetTypeID() else { return nil }
        var place: CFTypeRef?, size: CFTypeRef?
        // swiftlint:disable force_cast
        guard AXUIElementCopyAttributeValue(button as! AXUIElement, kAXPositionAttribute as CFString, &place) == .success,
              AXUIElementCopyAttributeValue(button as! AXUIElement, kAXSizeAttribute as CFString, &size) == .success,
              let place, let size, CFGetTypeID(place) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(place as! AXValue, .cgPoint, &origin), AXValueGetValue(size as! AXValue, .cgSize, &extent),
              extent.width > 0 else { return nil }
        // swiftlint:enable force_cast
        // Accessibility measures from the top left, AppKit from the bottom left.
        return NSPoint(x: origin.x + extent.width / 2, y: mainHeight - (origin.y + extent.height / 2))
    }

    /// The middle of the close button on the tab in front, in the tab strip of the app's
    /// front window (AppKit coordinates): what he bonks when he shuts a tab. Found through
    /// Accessibility: the tab that is picked in the strip, then the button inside it, or
    /// where that kind of browser draws it. nil without Accessibility, for a browser whose
    /// tabs are not in a strip along the top, or for a window with no strip at all.
    ///
    /// It asks each part only what kind of thing it is, whether it is picked and where it
    /// is. Never a title, and it never goes into the page. It can take a moment in a big
    /// window, so it is called off the main thread and gives up after 0.4 s or 400 parts.
    nonisolated static func tabCloseButton(pid: pid_t, closesOnTheLeft: Bool, screenHeight: CGFloat) -> NSPoint? {
        guard AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        func value(_ part: AXUIElement, _ name: String) -> CFTypeRef? {
            var found: CFTypeRef?
            return AXUIElementCopyAttributeValue(part, name as CFString, &found) == .success ? found : nil
        }
        func frame(_ part: AXUIElement) -> CGRect? {
            guard let place = value(part, kAXPositionAttribute), let size = value(part, kAXSizeAttribute),
                  CFGetTypeID(place) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
            var origin = CGPoint.zero, extent = CGSize.zero
            // swiftlint:disable force_cast
            guard AXValueGetValue(place as! AXValue, .cgPoint, &origin), AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
            // swiftlint:enable force_cast
            return CGRect(origin: origin, size: extent)
        }
        func parts(_ part: AXUIElement) -> [AXUIElement] { value(part, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
        func isPicked(_ part: AXUIElement) -> Bool {
            if (value(part, kAXValueAttribute) as? NSNumber)?.intValue == 1 { return true }
            return (value(part, kAXSelectedAttribute) as? NSNumber)?.boolValue == true
        }
        guard let front = value(app, kAXFocusedWindowAttribute), CFGetTypeID(front) == AXUIElementGetTypeID() else { return nil }
        // swiftlint:disable:next force_cast
        let window = front as! AXUIElement
        guard value(window, kAXRoleAttribute) as? String == kAXWindowRole, let outline = frame(window) else { return nil }

        // Breadth first, so the strip along the top is reached before anything deep.
        var waiting: [(part: AXUIElement, depth: Int, inStrip: Bool)] = [(window, 0, false)]
        var looked = 0
        let began = Date()
        while !waiting.isEmpty, looked < 400, Date().timeIntervalSince(began) < 0.4 {
            let (part, depth, inStrip) = waiting.removeFirst()
            looked += 1
            let role = value(part, kAXRoleAttribute) as? String ?? ""
            // The page is not his to read, and no tab strip is in it.
            if role == "AXWebArea" { continue }
            let isTab = role == kAXRadioButtonRole && (inStrip || value(part, kAXSubroleAttribute) as? String == "AXTabButton")
            if isTab, isPicked(part), let tab = frame(part), tab.width > 24, tab.height > 8,
               tab.minY - outline.minY < 160, outline.intersects(tab) {
                // Its own close button, if the browser says where it is.
                for inside in parts(part) where value(inside, kAXRoleAttribute) as? String == kAXButtonRole {
                    if let button = frame(inside), button.width > 4, button.width < 40, tab.insetBy(dx: -2, dy: -2).contains(button) {
                        return NSPoint(x: button.midX, y: screenHeight - button.midY)
                    }
                }
                // Else where it is drawn: Safari's at the left end of the tab, the rest at the right.
                let across = closesOnTheLeft ? tab.minX + min(16, tab.width / 2) : tab.maxX - min(17, tab.width / 2)
                return NSPoint(x: across, y: screenHeight - tab.midY)
            }
            guard depth < 10 else { continue }
            let strip = role == kAXTabGroupRole
            for inside in parts(part) { waiting.append((inside, depth + 1, strip)) }
        }
        return nil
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
