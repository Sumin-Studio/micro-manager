import AppKit
import SwiftUI

// MARK: - Pages

/// The pages of the hub window, in sidebar order.
enum HubPage: String, CaseIterable, Identifiable {
    case chat, files, text, screen, agents, avatar, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chat:     return "Chat"
        case .files:    return "Files"
        case .text:     return "Text"
        case .screen:   return "Screen"
        case .agents:   return "Agents"
        case .avatar:   return "Avatar"
        case .settings: return "Settings"
        }
    }

    /// The line under the title.
    var subtitle: String {
        switch self {
        case .chat:     return "The same conversation as the notch."
        case .files:    return "Drop a file, pick a format."
        case .text:     return "Paste, pick an action, copy the result."
        case .screen:   return "Ask about what's on screen."
        case .agents:   return "The office: every live session."
        case .avatar:   return "The character in the notch."
        case .settings: return "General, Claude, shortcuts."
        }
    }

    /// The page showing a section of the old Settings ("general", "chat", "shortcuts", "avatar");
    /// unknown sections open Settings.
    static func forSettings(_ section: String) -> HubPage {
        switch section {
        case "avatar": return .avatar
        case "agents": return .agents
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

    func show(_ page: HubPage? = nil) {
        if let page { router.page = page }
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 640),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                           backing: .buffered, defer: false)
        win.title = "Notch Pet"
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
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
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
        case .chat:     ChatPage()
        case .files:    FilesPage()
        case .text:     TextPage()
        case .screen:   ScreenPage()
        case .agents:   AgentsPage()
        case .avatar:   AvatarPage()
        case .settings: SettingsPage(router: router)
        }
    }
}
