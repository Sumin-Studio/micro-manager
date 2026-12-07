import AppKit
import Foundation

/// The `claude` command line as the app's brain: one-shot answers (`run`) and streamed,
/// multi-turn chat (`stream`, `--output-format stream-json --resume`). Uses the Claude Code
/// login on this Mac, so no API key. Not `--bare`: bare mode never reads the Keychain, so the
/// login is invisible to it. The app's own calls stay out of the agent pills because the hook
/// script exits early when `NOTCHPET_INTERNAL` is set.
@MainActor
final class ClaudeCLI {
    static let shared = ClaudeCLI()

    struct Options {
        /// "sonnet", "opus", "haiku" or a full model id; nil = the CLI's default.
        var model: String? = "sonnet"
        /// Continue an earlier conversation.
        var resume: String? = nil
        /// Tools the CLI may use without asking. `Read` lets it look at attached files and screenshots.
        var allowedTools: [String] = []
        /// Folders those tools may read.
        var addDirs: [URL] = []
        var systemPrompt: String? = nil
        /// Off by default: `--bare` skips Keychain auth, which is the only auth the app has.
        var bare: Bool = false
    }

    enum Event: Sendable {
        case session(String)
        case delta(String)       // a piece of assistant text as it arrives
        case text(String)        // a whole assistant message (when no partials are sent)
        case done(result: String, session: String?)
        case failure(String)
    }

    enum CLIError: LocalizedError {
        case notInstalled, failed(String)
        var errorDescription: String? {
            switch self {
            case .notInstalled: return "No `claude` command on this Mac. Install Claude Code (npm i -g @anthropic-ai/claude-code) and run `claude /login` once."
            case .failed(let s): return s
            }
        }
    }

    private(set) var running: Set<ObjectIdentifier> = []
    private var processes: [ObjectIdentifier: Process] = [:]

    // MARK: Executable

    /// Where `claude` usually lives; the app doesn't get the shell's PATH. `claudePath` in
    /// UserDefaults wins. The Claude desktop app's native CLI is found too.
    static func executable() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var candidates = [
            UserDefaults.standard.string(forKey: "claudePath") ?? "",
            "\(home)/.claude/local/claude",
            "\(home)/.local/bin/claude",
            "/opt/homebrew/bin/claude",
            "/usr/local/bin/claude",
            "\(home)/.npm-global/bin/claude",
            "\(home)/.bun/bin/claude",
            "\(home)/.volta/bin/claude",
        ]
        if let nvm = try? FileManager.default.contentsOfDirectory(atPath: "\(home)/.nvm/versions/node") {
            candidates += nvm.map { "\(home)/.nvm/versions/node/\($0)/bin/claude" }
        }
        let desktopRoot = "\(home)/Library/Application Support/Claude/claude-code"
        if let versions = try? FileManager.default.contentsOfDirectory(atPath: desktopRoot) {
            for v in versions.sorted(by: { $0.compare($1, options: .numeric) == .orderedDescending }) {
                for h in (try? FileManager.default.contentsOfDirectory(atPath: "\(desktopRoot)/\(v)")) ?? [] {
                    candidates.append("\(desktopRoot)/\(v)/\(h)/claude.app/Contents/MacOS/claude")
                }
            }
        }
        return candidates.first { !$0.isEmpty && FileManager.default.isExecutableFile(atPath: $0) && isMachO($0) }
    }

    static var isAvailable: Bool { executable() != nil }

    /// Scripts (npm shims) and Mach-O binaries only; the desktop app also ships a Linux build.
    private static func isMachO(_ path: String) -> Bool {
        guard let h = FileHandle(forReadingAtPath: path) else { return false }
        defer { try? h.close() }
        let magic = ((try? h.read(upToCount: 4)) ?? Data()).map { $0 }
        if magic.first == 0x23 { return true }
        return magic == [0xCF, 0xFA, 0xED, 0xFE] || magic == [0xCA, 0xFE, 0xBA, 0xBE] || magic == [0xFE, 0xED, 0xFA, 0xCF]
    }

    // MARK: Process

    private func makeProcess(_ exe: String, prompt: String, options: Options, streaming: Bool) -> (Process, Pipe, Pipe, Pipe) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        var args = ["-p", "--output-format", streaming ? "stream-json" : "text", "--verbose"]
        if streaming { args += ["--include-partial-messages"] }
        if options.bare { args.append("--bare") }
        if let m = options.model, !m.isEmpty { args += ["--model", m] }
        if let r = options.resume { args += ["--resume", r] }
        if !options.allowedTools.isEmpty { args += ["--allowedTools"] + options.allowedTools }
        for d in options.addDirs { args += ["--add-dir", d.path] }
        if let s = options.systemPrompt { args += ["--append-system-prompt", s] }
        p.arguments = args
        let cwd = FileManager.default.temporaryDirectory.appendingPathComponent("notchpet-brain", isDirectory: true)
        try? FileManager.default.createDirectory(at: cwd, withIntermediateDirectories: true)
        p.currentDirectoryURL = cwd
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        env["PATH"] = [URL(fileURLWithPath: exe).deletingLastPathComponent().path, "/opt/homebrew/bin", "/usr/local/bin",
                       "/usr/bin", "/bin", "/usr/sbin", "/sbin", "\(home)/.local/bin", env["PATH"] ?? ""].joined(separator: ":")
        env["NOTCHPET_INTERNAL"] = "1"
        p.environment = env
        let inp = Pipe(), out = Pipe(), err = Pipe()
        p.standardInput = inp; p.standardOutput = out; p.standardError = err
        return (p, inp, out, err)
    }

    private func start(_ p: Process, _ inp: Pipe, prompt: String) throws {
        try p.run()
        processes[ObjectIdentifier(p)] = p
        Task.detached {
            try? inp.fileHandleForWriting.write(contentsOf: Data(prompt.utf8))
            try? inp.fileHandleForWriting.close()
        }
    }

    private func finish(_ p: Process) { processes[ObjectIdentifier(p)] = nil }

    func cancelAll() {
        for (_, p) in processes { p.terminate() }
        processes.removeAll()
    }

    // MARK: One-shot

    func run(prompt: String, options: Options = Options()) async throws -> String {
        guard let exe = Self.executable() else { throw CLIError.notInstalled }
        let (p, inp, out, err) = makeProcess(exe, prompt: prompt, options: options, streaming: false)
        let exit = Task<Int32, Never> { await withCheckedContinuation { c in p.terminationHandler = { c.resume(returning: $0.terminationStatus) } } }
        try start(p, inp, prompt: prompt)
        async let o: Data = Task.detached { out.fileHandleForReading.readDataToEndOfFile() }.value
        async let e: Data = Task.detached { err.fileHandleForReading.readDataToEndOfFile() }.value
        let (data, errData) = await (o, e)
        let status = await exit.value
        finish(p)
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard status == 0, !text.isEmpty else {
            let m = String(decoding: errData.suffix(300), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw CLIError.failed(m.isEmpty ? "claude exited with \(status)" : m)
        }
        return text
    }

    // MARK: Streaming

    /// One JSON object per stdout line (`stream-json`). Deltas arrive as `stream_event` /
    /// `content_block_delta`; the last line is `result` with the full text and the session id.
    func stream(prompt: String, options: Options = Options()) -> AsyncStream<Event> {
        AsyncStream { continuation in
            guard let exe = Self.executable() else {
                continuation.yield(.failure(CLIError.notInstalled.localizedDescription)); continuation.finish(); return
            }
            let (p, inp, out, err) = makeProcess(exe, prompt: prompt, options: options, streaming: true)
            do { try start(p, inp, prompt: prompt) } catch {
                continuation.yield(.failure(error.localizedDescription)); continuation.finish(); return
            }
            let errTask = Task.detached { err.fileHandleForReading.readDataToEndOfFile() }
            continuation.onTermination = { @Sendable _ in p.terminate() }
            Task.detached {
                var buffer = Data()
                var gotDone = false
                let h = out.fileHandleForReading
                while true {
                    let chunk = h.availableData
                    if chunk.isEmpty { break }
                    buffer.append(chunk)
                    while let nl = buffer.firstIndex(of: 0x0A) {
                        let line = buffer[buffer.startIndex..<nl]
                        buffer.removeSubrange(buffer.startIndex...nl)
                        if let ev = Self.parse(line: Data(line)) {
                            if case .done = ev { gotDone = true }
                            continuation.yield(ev)
                        }
                    }
                }
                if !gotDone {
                    let errText = String(decoding: (await errTask.value).suffix(400), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                    let tail = String(decoding: buffer, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                    continuation.yield(.failure(errText.isEmpty ? (tail.isEmpty ? "claude stopped without an answer" : tail) : errText))
                }
                continuation.finish()
                await MainActor.run { self.finish(p) }
            }
        }
    }

    nonisolated static func parse(line: Data) -> Event? {
        guard let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any], let type = obj["type"] as? String else { return nil }
        switch type {
        case "system":
            if let id = obj["session_id"] as? String { return .session(id) }
            return nil
        case "stream_event":
            guard let ev = obj["event"] as? [String: Any], ev["type"] as? String == "content_block_delta",
                  let delta = ev["delta"] as? [String: Any], delta["type"] as? String == "text_delta",
                  let t = delta["text"] as? String else { return nil }
            return .delta(t)
        case "assistant":
            guard let msg = obj["message"] as? [String: Any], let content = msg["content"] as? [[String: Any]] else { return nil }
            let t = content.compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }.joined()
            return t.isEmpty ? nil : .text(t)
        case "result":
            if obj["is_error"] as? Bool == true || obj["subtype"] as? String != "success" {
                return .failure((obj["result"] as? String) ?? (obj["error"] as? String) ?? "claude reported an error")
            }
            return .done(result: (obj["result"] as? String) ?? "", session: obj["session_id"] as? String)
        default:
            return nil
        }
    }
}
