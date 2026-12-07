import AppKit
import ManagerKit

/// Reading and closing the tab in front, in the browsers that allow it.
///
/// Every call runs `osascript` as its own process with a time limit, so a browser that is
/// busy can never freeze this app. A browser is only ever spoken to while it is running:
/// asking one that is closed would open it.
enum BrowserTabs {
    /// The browsers on this Mac whose tabs he could read.
    @MainActor static func installed() -> [Browser] {
        Browser.all.filter {
            $0.family != .unreadable && NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.bundleID) != nil
        }
    }

    @MainActor static func isRunning(_ browser: Browser) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: browser.bundleID).isEmpty
    }

    /// Whether macOS lets this app speak to that browser. It never asks.
    static func access(to browser: Browser) async -> PermissionStatus {
        await Task.detached { PermissionCheck.automation(of: browser.bundleID, ask: false) }.value
    }

    /// The address and title of the tab in front. nil if there is none or he may not look.
    static func frontTab(of browser: Browser) async -> (url: String, title: String)? {
        guard await isRunning(browser), let answer = await osascript(readScript(for: browser), []) else { return nil }
        let lines = answer.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard let url = lines.first, !url.isEmpty else { return nil }
        return (url, lines.count > 1 ? lines[1] : "")
    }

    enum Closing: Equatable {
        case closed
        /// The tab in front is somewhere else now. Empty: there is no tab in front at all.
        case moved(to: String)
        case failed
    }

    /// Closes the tab in front, but only if it is still at exactly this address.
    /// The check and the close happen in one go inside the browser.
    static func closeFrontTab(of browser: Browser, ifAt url: String) async -> Closing {
        guard await isRunning(browser), let answer = await osascript(closeScript(for: browser), [url]) else { return .failed }
        if answer == "closed" { return .closed }
        if answer == "gone" { return .moved(to: "") }
        if answer.hasPrefix("moved\n") { return .moved(to: String(answer.dropFirst(6))) }
        return .failed
    }

    // MARK: The scripts

    /// The browser's name comes from the fixed list in ManagerKit, never from outside.
    /// The address to close is handed over as an argument, never pasted into the script.
    static func readScript(for browser: Browser) -> String {
        let tab = browser.family == .safari ? "current tab of front window" : "active tab of front window"
        let title = browser.family == .safari ? "name" : "title"
        return """
        on run argv
            with timeout of 2 seconds
                tell application "\(browser.name)"
                    if (count of windows) is 0 then return ""
                    set t to \(tab)
                    set u to URL of t
                    if u is missing value then return ""
                    return u & linefeed & (\(title) of t)
                end tell
            end timeout
        end run
        """
    }

    static func closeScript(for browser: Browser) -> String {
        let tab = browser.family == .safari ? "current tab of front window" : "active tab of front window"
        return """
        on run argv
            set wanted to item 1 of argv
            with timeout of 2 seconds
                tell application "\(browser.name)"
                    if (count of windows) is 0 then return "gone"
                    set t to \(tab)
                    set u to URL of t
                    if u is missing value then return "gone"
                    if u is wanted then
                        close t
                        return "closed"
                    end if
                    return "moved" & linefeed & u
                end tell
            end timeout
        end run
        """
    }

    /// Runs a script and returns what it printed. nil if it failed or took too long.
    private static func osascript(_ script: String, _ arguments: [String], timeout: TimeInterval = 4) async -> String? {
        await withCheckedContinuation { (done: CheckedContinuation<String?, Never>) in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                process.arguments = ["-e", script] + arguments
                let output = Pipe()
                process.standardOutput = output
                process.standardError = FileHandle.nullDevice
                process.standardInput = FileHandle.nullDevice
                do { try process.run() } catch {
                    done.resume(returning: nil)
                    return
                }
                let limit = DispatchWorkItem { if process.isRunning { process.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: limit)
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                limit.cancel()
                guard process.terminationStatus == 0, let text = String(data: data, encoding: .utf8) else {
                    done.resume(returning: nil)
                    return
                }
                // osascript ends what it prints with one newline.
                done.resume(returning: text.hasSuffix("\n") ? String(text.dropLast()) : text)
            }
        }
    }
}
