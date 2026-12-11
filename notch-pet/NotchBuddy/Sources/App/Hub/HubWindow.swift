import AppKit
import SwiftUI

// MARK: - Pages

/// The pages of the hub window, in sidebar order.
enum HubPage: String, CaseIterable, Identifiable {
    case start, chat, files, text, screen, desk, manager, agents, avatar, studio, permissions, settings

    var id: String { rawValue }

    /// The pages the sidebar lists: all of them, less the office while agent watching is off.
    static var shown: [HubPage] { allCases.filter { $0 != .agents || Features.agents } }

    var title: String {
        switch self {
        case .start:    return "Start here"
        case .chat:     return "Chat"
        case .files:    return "Files"
        case .text:     return "Text"
        case .screen:   return "Screen"
        case .desk:     return "Desk"
        case .manager:  return "Manager"
        case .agents:   return "Agents"
        case .avatar:   return "Avatar"
        case .studio:   return "Studio"
        case .permissions: return "Permissions"
        case .settings: return "Settings"
        }
    }

    /// The line under the title.
    var subtitle: String {
        switch self {
        case .start:    return "What he does, and what each thing needs from you."
        case .chat:     return "The same conversation as the notch."
        case .files:    return "Drop a file, pick a format."
        case .text:     return "Paste, pick an action, copy the result."
        case .screen:   return "Ask about what's on screen."
        case .desk:     return "He tidies your Desktop the way you say."
        case .manager:  return "He keeps you on the task you said you would do."
        case .agents:   return "The office: every live session."
        case .avatar:   return "The character in the notch and on the desk."
        case .studio:   return "His animations and his effects, one at a time, with the numbers to tune them."
        case .permissions: return "What macOS has to allow, in one place."
        case .settings: return "General, Claude, shortcuts."
        }
    }

    /// The page showing a section of the old Settings ("general", "chat", "shortcuts", "avatar");
    /// unknown sections open Settings.
    static func forSettings(_ section: String) -> HubPage {
        switch section {
        case "avatar": return .avatar
        case "studio": return .studio
        case "agents": return Features.agents ? .agents : .start
        case "desk":   return .desk
        case "manager": return .manager
        case "permissions": return .permissions
        case "start":  return .start
        default:       return .settings
        }
    }
}

// MARK: - Visible or not

private struct HubVisibleKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// Whether the hub window is on screen: animated views pause while it is hidden,
    /// minimized or covered.
    var hubVisible: Bool {
        get { self[HubVisibleKey.self] }
        set { self[HubVisibleKey.self] = newValue }
    }
}

/// Follows the hub window's occlusion, for `hubVisible`.
@MainActor
final class HubWindowState: ObservableObject {
    @Published private(set) var visible = true
    private var observers: [NSObjectProtocol] = []

    func watch(_ window: NSWindow) {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        let names: [Notification.Name] = [NSWindow.didChangeOcclusionStateNotification,
                                          NSWindow.didMiniaturizeNotification,
                                          NSWindow.didDeminiaturizeNotification,
                                          NSWindow.willCloseNotification]
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] note in
                let closing = note.name == NSWindow.willCloseNotification
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let on = !closing && window.occlusionState.contains(.visible) && !window.isMiniaturized
                    if on != self.visible { self.visible = on }
                }
            }
        }
    }
}

// MARK: - Router and controller

@MainActor
final class HubRouter: ObservableObject {
    @Published var page: HubPage = .chat
}

/// Opens the hub window: chat, files, text, screen, the agents' office, the avatar and Settings.
@MainActor
final class HubController {
    static let shared = HubController()
    let router = HubRouter()
    let windowState = HubWindowState()
    private var window: NSWindow?

    static let showInDockKey = "coucouShowInDock"
    static let openAtLaunchKey = "coucouOpenAtLaunch"

    /// In the Dock like a regular app (on by default).
    static var showInDock: Bool {
        get { UserDefaults.standard.object(forKey: showInDockKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: showInDockKey)
            NSApp.setActivationPolicy(newValue ? .regular : .accessory)
            if newValue { NSApp.activate(ignoringOtherApps: true) }
        }
    }

    /// The window opens when the app is opened by hand (never at login).
    static var openAtLaunch: Bool {
        get { UserDefaults.standard.object(forKey: openAtLaunchKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: openAtLaunchKey) }
    }

    static let startSeenKey = "startPageSeen"

    /// The page the window opens on when the app is opened by hand. The very first time
    /// that is Start here, so what he needs is seen once, up front, and nothing pops up in
    /// the middle of something. After that it is wherever you left it.
    static func launchPage() -> HubPage? {
        guard !UserDefaults.standard.bool(forKey: startSeenKey) else { return nil }
        UserDefaults.standard.set(true, forKey: startSeenKey)
        return .start
    }

    /// Whether macOS opened the app at login, rather than you from the Finder, the Dock or Spotlight.
    static func launchedAtLogin() -> Bool {
        if let event = NSAppleEventManager.shared().currentAppleEvent,
           event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem) {
            return true
        }
        // A login item started by launchd may come without that flag: the first minutes after
        // the Mac starts count as a login.
        return ProcessInfo.processInfo.systemUptime < 180
    }

    /// `quietly` is for a practice run: the window opens behind everything else and the
    /// app does not come to the front, so a page can be looked at without interrupting you.
    func show(_ page: HubPage? = nil, quietly: Bool = false) {
        if let page { router.page = page }
        if let window {
            if quietly {
                window.orderBack(nil)
            } else {
                window.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            }
            return
        }
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 640),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                           backing: .buffered, defer: false)
        win.title = "Meow-ager"
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.appearance = NSAppearance(named: .aqua)
        win.backgroundColor = .clear
        win.isOpaque = false
        win.contentView = NSHostingView(rootView: HubRootView(router: router, windowState: windowState))
        windowState.watch(win)
        win.contentMinSize = NSSize(width: 820, height: 520)
        win.isReleasedWhenClosed = false
        win.setFrameAutosaveName("NotchPetHub")
        if !win.setFrameUsingName("NotchPetHub") { win.center() }
        window = win
        if quietly {
            win.orderBack(nil)
        } else {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// Closes the window. Practice only (micromanager://hub/close).
    func close() { window?.close() }
}

// MARK: - A picture of a page

extension HubController {
    /// Draws a whole page, however long, into a PNG in the temporary folder, and returns
    /// where. Nothing shows on screen and the app does not come to the front, so a page
    /// can be checked while you work. Only reached from a practice run (see AppDelegate).
    @discardableResult
    func snapshot(_ page: HubPage, height: CGFloat = 2200) -> URL {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("micromanager-\(page.rawValue).png")
        let router = HubRouter()
        router.page = page
        let frame = NSRect(x: 0, y: 0, width: 960, height: height)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .aqua)
        window.backgroundColor = NSColor(NotchTheme.paperBack)
        window.isReleasedWhenClosed = false
        let view = NSHostingView(rootView: HubRootView(router: router, windowState: HubWindowState()))
        view.frame = frame
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        // A moment for the page to look things up (permissions, browsers) before it is drawn.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            MainActor.assumeIsolated {
                guard let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
                view.cacheDisplay(in: view.bounds, to: picture)
                try? picture.representation(using: .png, properties: [:])?.write(to: file)
                window.contentView = nil
                window.close()
            }
        }
        return file
    }
}

// MARK: - Root

/// The frosted window: the sidebar on the left, one paper sheet on the right with the page.
struct HubRootView: View {
    @ObservedObject var router: HubRouter
    @ObservedObject var windowState: HubWindowState

    var body: some View {
        ZStack {
            FrostedBackdrop().ignoresSafeArea()
            NotchTheme.glassWash.ignoresSafeArea()
            HStack(spacing: 0) {
                HubSidebar(router: router)
                HubSheet { page }
                    .padding(.top, 12)
                    .padding(.bottom, 12)
                    .padding(.trailing, 12)
            }
        }
        .foregroundColor(NotchTheme.ink)
        .tint(NotchTheme.accent)
        .preferredColorScheme(.light)
        .environment(\.hubVisible, windowState.visible)
        .environment(\.islandViewActive, windowState.visible)
    }

    @ViewBuilder private var page: some View {
        switch router.page {
        case .start:    StartPage(router: router)
        case .chat:     ChatPage()
        case .files:    FilesPage()
        case .text:     TextPage()
        case .screen:   ScreenPage()
        case .desk:     DeskPage()
        case .manager:  ManagerPage(router: router)
        case .agents:   AgentsPage()
        case .avatar:   AvatarPage()
        case .studio:   StudioPage(router: router)
        case .permissions: PermissionsPage()
        case .settings: SettingsPage(router: router)
        }
    }
}
