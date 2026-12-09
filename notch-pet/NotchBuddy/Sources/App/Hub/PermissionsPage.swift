import AppKit
import ApplicationServices
import AVFoundation
import ManagerKit
import Speech
import SwiftUI

// Everything macOS has to allow, in one place. Nothing is asked at launch and nothing
// is asked behind your back: each prompt comes from a button on this page, or the first
// time you use the feature that needs it.

/// One thing macOS can allow or refuse.
enum PermissionKind: String, CaseIterable, Identifiable {
    case microphone, speech, accessibility, screen, finder, folders

    var id: String { rawValue }

    var title: String {
        switch self {
        case .microphone:    return "Microphone"
        case .speech:        return "Speech Recognition"
        case .accessibility: return "Accessibility"
        case .screen:        return "Screen Recording"
        case .finder:        return "Finder"
        case .folders:       return "Desktop, Documents and Downloads"
        }
    }

    /// What it is for, in one line.
    var why: String {
        switch self {
        case .microphone:    return "So you can talk to him, on the desk and in the chat."
        case .speech:        return "Turns what you say into text, on this Mac."
        case .accessibility: return "Pastes fixed text back for you, reads the front window's title, and finds the Trash on the Dock."
        case .screen:        return "Only when you ask about what is on screen."
        case .finder:        return "To see where each icon sits on the Desktop, so he can walk to it."
        case .folders:       return "The Desktop he tidies and the folders you name. macOS asks the first time he looks."
        }
    }

    /// The pane of System Settings → Privacy & Security that holds it.
    var settingsURL: URL? {
        let pane: String
        switch self {
        case .microphone:    pane = "Privacy_Microphone"
        case .speech:        pane = "Privacy_SpeechRecognition"
        case .accessibility: pane = "Privacy_Accessibility"
        case .screen:        pane = "Privacy_ScreenCapture"
        case .finder:        pane = "Privacy_Automation"
        case .folders:       pane = "Privacy_FilesAndFolders"
        }
        return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")
    }
}

enum PermissionStatus: Equatable, Sendable {
    case allowed
    /// macOS has not asked yet.
    case notAsked
    case denied
    /// macOS will not say without asking (the folders, or Finder while it is not running).
    case unknown

    var word: String {
        switch self {
        case .allowed:  return "allowed"
        case .notAsked: return "not asked yet"
        case .denied:   return "refused"
        case .unknown:  return "asked on first use"
        }
    }

    var color: Color {
        switch self {
        case .allowed:  return NotchTheme.ok
        case .notAsked: return NotchTheme.muted
        case .denied:   return NotchTheme.accent
        case .unknown:  return NotchTheme.muted
        }
    }
}

/// Reads and asks. Nothing here is tied to the main thread: macOS answers some of these
/// on its own threads, and one of them (Finder) waits for your click.
enum PermissionCheck {
    static func status(_ kind: PermissionKind) -> PermissionStatus {
        switch kind {
        case .microphone:
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .authorized:    return .allowed
            case .notDetermined: return .notAsked
            default:             return .denied
            }
        case .speech:
            switch SFSpeechRecognizer.authorizationStatus() {
            case .authorized:    return .allowed
            case .notDetermined: return .notAsked
            default:             return .denied
            }
        case .accessibility:
            return AXIsProcessTrusted() ? .allowed : .notAsked
        case .screen:
            return CGPreflightScreenCaptureAccess() ? .allowed : .notAsked
        case .finder:
            return finder(ask: false)
        case .folders:
            return .unknown
        }
    }

    /// Shows the macOS prompt where there is one. Returns the status afterwards.
    static func ask(_ kind: PermissionKind) async -> PermissionStatus {
        switch kind {
        case .microphone:
            _ = await AVCaptureDevice.requestAccess(for: .audio)
        case .speech:
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                SFSpeechRecognizer.requestAuthorization { _ in done.resume() }
            }
        case .accessibility:
            // Opens System Settings with this app in the list. macOS has no Allow button for it.
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        case .screen:
            _ = CGRequestScreenCaptureAccess()
        case .finder:
            // Waits for your click, so it must not run on the main thread.
            return await Task.detached { finder(ask: true) }.value
        case .folders:
            // Looking inside is what makes macOS ask.
            return await Task.detached { () -> PermissionStatus in
                let fm = FileManager.default
                var seen = 0, tried = 0
                for directory in [FileManager.SearchPathDirectory.desktopDirectory, .documentDirectory, .downloadsDirectory] {
                    guard let url = fm.urls(for: directory, in: .userDomainMask).first else { continue }
                    tried += 1
                    if (try? fm.contentsOfDirectory(atPath: url.path)) != nil { seen += 1 }
                }
                return seen == tried ? .allowed : .denied
            }.value
        }
        return status(kind)
    }

    /// May this app send Apple events to Finder?
    private static func finder(ask: Bool) -> PermissionStatus {
        automation(of: "com.apple.finder", ask: ask)
    }

    /// May this app send Apple events to that app (Finder, a browser)? With `ask`, macOS
    /// shows its prompt and this waits for your click, so keep it off the main thread.
    /// Without, it never shows anything. An app that is not running answers `unknown`.
    static func automation(of bundleID: String, ask: Bool) -> PermissionStatus {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        let result = AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, ask)
        switch result {
        case noErr:                                  return .allowed
        case OSStatus(errAEEventNotPermitted):       return .denied
        case OSStatus(-1744):                        return .notAsked   // errAEEventWouldRequireUserConsent
        default:                                     return .unknown    // the app is not running
        }
    }
}

@MainActor
final class PermissionsModel: ObservableObject {
    @Published private(set) var statuses: [PermissionKind: PermissionStatus] = [:]
    @Published private(set) var asking: PermissionKind?
    /// The browsers whose tabs the manager could read, and what macOS says about each.
    @Published private(set) var browsers: [Browser] = []
    @Published private(set) var browserStatuses: [String: PermissionStatus] = [:]
    @Published private(set) var runningBrowsers: Set<String> = []
    @Published private(set) var askingBrowser: String?

    func refreshBrowsers() {
        let found = BrowserTabs.installed()
        if found != browsers { browsers = found }
        let running = Set(found.filter { BrowserTabs.isRunning($0) }.map(\.bundleID))
        if running != runningBrowsers { runningBrowsers = running }
        for browser in found {
            Task { [weak self] in
                let status = await BrowserTabs.access(to: browser)
                guard let self, self.browserStatuses[browser.bundleID] != status else { return }
                self.browserStatuses[browser.bundleID] = status
            }
        }
    }

    /// Shows the macOS prompt for one browser. Only while it is running: asking a closed
    /// browser would open it.
    func ask(_ browser: Browser) {
        guard asking == nil, askingBrowser == nil, BrowserTabs.isRunning(browser) else { return }
        askingBrowser = browser.bundleID
        let id = browser.bundleID
        Task { [weak self] in
            let status = await Task.detached { PermissionCheck.automation(of: id, ask: true) }.value
            self?.browserStatuses[id] = status
            self?.askingBrowser = nil
        }
    }

    func refresh() {
        refreshBrowsers()
        for kind in PermissionKind.allCases where kind != .folders {
            // The Finder check talks to another process: keep it off the main thread.
            if kind == .finder {
                Task { [weak self] in
                    let status = await Task.detached { PermissionCheck.status(.finder) }.value
                    self?.set(.finder, status)
                }
            } else {
                set(kind, PermissionCheck.status(kind))
            }
        }
        if statuses[.folders] == nil { statuses[.folders] = .unknown }
    }

    func ask(_ kind: PermissionKind) {
        guard asking == nil else { return }
        asking = kind
        Task { [weak self] in
            let status = await PermissionCheck.ask(kind)
            self?.set(kind, status)
            self?.asking = nil
        }
    }

    private func set(_ kind: PermissionKind, _ status: PermissionStatus) {
        if statuses[kind] != status { statuses[kind] = status }
    }
}

struct PermissionsPage: View {
    @StateObject private var model = PermissionsModel()
    @Environment(\.hubVisible) private var visible

    var body: some View {
        HubScrollPage(page: .permissions) {
            VStack(alignment: .leading, spacing: 8) {
                HubLabel("What macOS has to allow")
                HubCard {
                    ForEach(PermissionKind.allCases) { kind in
                        PermissionRow(kind: kind, model: model)
                        if kind != PermissionKind.allCases.last { HubDivider() }
                    }
                }
            }

            if !model.browsers.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HubLabel("Browsers, for the manager")
                    HubCard {
                        ForEach(model.browsers, id: \.bundleID) { browser in
                            BrowserRow(browser: browser, model: model)
                            if browser != model.browsers.last { HubDivider() }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HubLabel("Good to know")
                HubCard {
                    note("Nothing is asked when the app starts. Each prompt comes from a button here, or the first time you use what needs it.")
                    HubDivider()
                    note("Everything still works without the microphone: you can type to him instead.")
                    HubDivider()
                    note("Without Accessibility he guesses where the Trash is, and a fixed text is copied instead of pasted.")
                    HubDivider()
                    note("Without a browser allowed, the manager cannot tell one site from another in it, and cannot close a tab there. He never asks by himself.")
                }
            }
        }
        .onAppear { model.refresh() }
        // You may have changed something in System Settings: look again while the page shows.
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            if visible { model.refresh() }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.plex(size: 12))
            .foregroundColor(NotchTheme.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 2)
    }
}

/// One permission: what it is for, where it stands, and the one button that fits.
/// The Permissions page and the Start here page both show these.
struct PermissionRow: View {
    let kind: PermissionKind
    @ObservedObject var model: PermissionsModel
    /// What it is for on this page, in place of the general line.
    var why: String? = nil

    var body: some View {
        let status = model.statuses[kind] ?? .unknown
        HubRow(title: kind.title, detail: why ?? kind.why) {
            // One button at a time: ask while macOS can still ask, System Settings once it
            // has been refused (macOS only asks once), nothing when it is allowed.
            HStack(spacing: 10) {
                HubStatusLine(label: "", value: status.word, color: status.color)
                    .fixedSize()
                switch status {
                case .notAsked, .unknown:
                    Button(model.asking == kind ? "Asking…" : "Ask now") { model.ask(kind) }
                        .buttonStyle(HubButtonStyle(primary: true, small: true))
                        .disabled(model.asking != nil)
                        .fixedSize()
                case .denied:
                    Button("Open Settings") {
                        if let url = kind.settingsURL { NSWorkspace.shared.open(url) }
                    }
                    .buttonStyle(HubButtonStyle(small: true))
                    .fixedSize()
                case .allowed:
                    EmptyView()
                }
            }
        }
    }
}

/// One browser: may he read the address of the tab in front, and close that tab?
struct BrowserRow: View {
    let browser: Browser
    @ObservedObject var model: PermissionsModel

    var body: some View {
        let running = model.runningBrowsers.contains(browser.bundleID)
        let status = model.browserStatuses[browser.bundleID] ?? .unknown
        let word = status == .unknown ? (running ? "not known" : "open it to check") : status.word
        HubRow(title: browser.name,
               detail: "The address of the tab in front, so the manager can tell a blocked site from your work, and close that tab in a focus session.") {
            HStack(spacing: 10) {
                HubStatusLine(label: "", value: word, color: status.color)
                    .fixedSize()
                switch status {
                case .notAsked:
                    Button(model.askingBrowser == browser.bundleID ? "Asking…" : "Ask now") { model.ask(browser) }
                        .buttonStyle(HubButtonStyle(primary: true, small: true))
                        .disabled(model.asking != nil || model.askingBrowser != nil || !running)
                        .fixedSize()
                case .denied:
                    Button("Open Settings") {
                        if let url = PermissionKind.finder.settingsURL { NSWorkspace.shared.open(url) }
                    }
                    .buttonStyle(HubButtonStyle(small: true))
                    .fixedSize()
                case .allowed, .unknown:
                    EmptyView()
                }
            }
        }
    }
}
