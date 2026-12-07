import Foundation

/// What is in front of the user right now, as far as he is allowed to see.
public struct Seen: Equatable, Sendable {
    /// The app in front, by the name macOS shows: "Safari".
    public var app: String
    public var bundleID: String
    /// The window's title, when macOS lets him read it.
    public var title: String?
    /// The address of the tab in front, when the browser lets him read it.
    public var url: String?
    /// Seconds since the last key press or mouse move.
    public var idle: TimeInterval
    /// The wheel moved in the last few seconds, and no key was pressed.
    public var scrolling: Bool

    public init(app: String, bundleID: String = "", title: String? = nil, url: String? = nil, idle: TimeInterval = 0, scrolling: Bool = false) {
        self.app = app
        self.bundleID = bundleID
        self.title = title
        self.url = url
        self.idle = idle
        self.scrolling = scrolling
    }
}

/// What he calls the thing in front when it is not on the block list: a site by its
/// host ("docs.google.com"), an app by its name ("Slack").
public enum Things {
    /// The Mac's own furniture, and this app. Never judged.
    static let furniture: Set<String> = [
        "com.apple.finder", "com.apple.dock", "com.apple.loginwindow", "com.apple.systempreferences",
        "com.apple.Spotlight", "com.apple.controlcenter", "com.apple.notificationcenterui",
        "com.apple.SecurityAgent", "com.apple.ScreenSaver.Engine", "studio.sumin.micromanager",
    ]

    /// nil when there is nothing to go on: a browser he cannot read, a page that is not
    /// on the web, the Mac's own furniture.
    public static func key(for seen: Seen) -> String? {
        if let url = seen.url { return BlockList.place(of: url)?.host }
        if Browser.with(bundleID: seen.bundleID) != nil { return nil }
        if seen.app.isEmpty || furniture.contains(seen.bundleID) { return nil }
        return seen.app
    }
}

/// A browser he knows about.
public struct Browser: Equatable, Sendable {
    /// How its tabs are reached. `unreadable` has no way in, so he can only guess from the window title.
    public enum Family: Sendable { case safari, chromium, unreadable }

    public var bundleID: String
    /// The name AppleScript knows it by.
    public var name: String
    public var family: Family

    public static let all: [Browser] = [
        Browser(bundleID: "com.apple.Safari", name: "Safari", family: .safari),
        Browser(bundleID: "com.google.Chrome", name: "Google Chrome", family: .chromium),
        Browser(bundleID: "com.microsoft.edgemac", name: "Microsoft Edge", family: .chromium),
        Browser(bundleID: "com.brave.Browser", name: "Brave Browser", family: .chromium),
        Browser(bundleID: "company.thebrowser.Browser", name: "Arc", family: .chromium),
        Browser(bundleID: "com.vivaldi.Vivaldi", name: "Vivaldi", family: .chromium),
        Browser(bundleID: "org.mozilla.firefox", name: "Firefox", family: .unreadable),
    ]

    public static func with(bundleID: String) -> Browser? {
        all.first { $0.bundleID == bundleID }
    }
}
