import AppKit
import Foundation

/// The Services menu entries (right-click on selected text in any app → Services → Notch Pet…).
/// Declared in project.yml (`NSServices`); `NSApp.servicesProvider` points here. Each entry
/// hands the selection to `TextActionCenter` and returns at once: the result shows in the
/// island with Replace / Copy, which works in every app, where returning text through the
/// pasteboard only works in some.
@MainActor
final class TextServicesProvider: NSObject {
    static let shared = TextServicesProvider()

    static func install() {
        NSApp.servicesProvider = shared
        NSUpdateDynamicServices()
    }

    @objc func fixSpelling(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        take(pboard, .fixSpelling)
    }
    @objc func improve(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        take(pboard, .improve)
    }
    @objc func shorter(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        take(pboard, .shorter)
    }
    @objc func friendlier(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        take(pboard, .friendlier)
    }
    @objc func draftReply(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        take(pboard, .draftReply)
    }
    @objc func explainError(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        take(pboard, .explainError)
    }
    @objc func summarise(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        take(pboard, .summarise)
    }
    @objc func translate(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        take(pboard, .translate)
    }

    private func take(_ pboard: NSPasteboard, _ action: TextAction) {
        guard let text = pboard.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return }
        let source = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        TextActionCenter.shared.start(action, text: text, sourceBundleId: source)
    }
}

/// Owns the current job, drives the island and the avatar.
@MainActor
final class TextActionCenter {
    static let shared = TextActionCenter()
    private var task: Task<Void, Never>? = nil

    /// `notchpet://text/<action>?text=<percent-encoded>&source=<bundle id>`; without `text`, the
    /// clipboard's string is used (handy from Shortcuts: Copy, then open the URL).
    static func handle(url: URL) {
        guard url.host == "text" else { return }
        let name = url.pathComponents.dropFirst().first ?? ""
        guard let action = TextAction(rawValue: name) else { return }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let text = items.first { $0.name == "text" }?.value ?? NSPasteboard.general.string(forType: .string) ?? ""
        let source = items.first { $0.name == "source" }?.value
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        shared.start(action, text: trimmed, sourceBundleId: source)
    }

    func start(_ action: TextAction, text: String, sourceBundleId: String?) {
        task?.cancel()
        TextActionRunner.shared.cancel()
        let state = AppState.shared
        state.textJob = TextActionJob(action: action, input: text, sourceBundleId: sourceBundleId)
        // The avatar wakes, leans in, and the island opens on the result card.
        NotificationCenter.default.post(name: .hookExpand, object: IslandView.textResult)
        NotificationCenter.default.post(name: .triggerEmote, object: BotEmote.listening)
        SoundEngine.shared.play("blip")
        state.stateOverride = .thinking
        task = Task { @MainActor in
            do {
                let out = try await TextActionRunner.shared.run(action, on: text)
                guard !Task.isCancelled, state.textJob?.startedAt != nil else { return }
                state.textJob?.output = out
                state.textJob?.status = .done
                state.stateOverride = nil
                SoundEngine.shared.play("approve")
                NotificationCenter.default.post(name: .triggerEmote, object: BotEmote.happy)
            } catch {
                guard !Task.isCancelled else { return }
                state.textJob?.status = .failed(error.localizedDescription)
                state.stateOverride = nil
                NotificationCenter.default.post(name: .triggerEmote, object: BotEmote.annoyed)
            }
        }
    }

    /// Pastes the result where the text was selected: the source app comes to the front, then the
    /// same paste Flow dictation uses (⌘V with the clipboard restored afterwards).
    func replace() {
        guard let job = AppState.shared.textJob, job.status == .done else { return }
        if let id = job.sourceBundleId, let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
            app.activate()
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            switch FlowPaste.insert(job.output) {
            case .pasted:
                AppState.shared.textJob = nil
                AppState.shared.view = .overview
                (NSApp.delegate as? AppDelegate)?.islandController?.collapse()
            case .noAccess:
                AppState.shared.textJob?.status = .failed("Copied. To paste it for you, allow Micro Manager in System Settings → Privacy & Security → Accessibility.")
            case .noField:
                AppState.shared.textJob?.status = .failed("Copied: nothing to paste into was focused. Paste with ⌘V.")
            }
        }
    }

    func copy() {
        guard let job = AppState.shared.textJob, job.status == .done else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(job.output, forType: .string)
    }

    func dismiss() {
        task?.cancel()
        TextActionRunner.shared.cancel()
        AppState.shared.stateOverride = nil
        AppState.shared.textJob = nil
        AppState.shared.view = .overview
        (NSApp.delegate as? AppDelegate)?.islandController?.collapse()
    }
}
