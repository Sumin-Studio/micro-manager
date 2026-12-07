import AppKit
import Foundation

/// Runs a text action. First choice: the `claude` command line on this Mac (no API key needed,
/// uses the Claude Code login). Fallback: the Anthropic API with the key Coucou already keeps in
/// the Keychain (Settings → Chat).
@MainActor
final class TextActionRunner {
    static let shared = TextActionRunner()

    enum RunError: LocalizedError {
        case noClaude, cli(String), api(String)
        var errorDescription: String? {
            switch self {
            case .noClaude: return "No `claude` command and no API key. Install Claude Code (npm i -g @anthropic-ai/claude-code) or add an Anthropic key in Settings → Chat."
            case .cli(let s): return "claude: \(s)"
            case .api(let s): return "API: \(s)"
            }
        }
    }

    func run(_ action: TextAction, on text: String) async throws -> String {
        let prompt = action.instruction + "\n\n<text>\n" + text + "\n</text>"
        if let claude = Self.claudeExecutable() {
            do { return try await runCLI(claude, prompt: prompt) }
            catch {
                try Task.checkCancellation()
                // The CLI exists but failed (not logged in, old version): try the API if a key exists.
                if ClaudeService.shared.apiKey?.isEmpty == false {
                    return try await runAPI(prompt: prompt)
                }
                throw error
            }
        }
        if ClaudeService.shared.apiKey?.isEmpty == false { return try await runAPI(prompt: prompt) }
        throw RunError.noClaude
    }

    func cancel() { ClaudeCLI.shared.cancelAll() }

    // MARK: claude CLI (shared with chat, see Brain/ClaudeCLI.swift)

    static func claudeExecutable() -> String? { ClaudeCLI.executable() }

    private func runCLI(_ claude: String, prompt: String) async throws -> String {
        var o = ClaudeCLI.Options()
        o.model = "sonnet"
        let text = try await ClaudeCLI.shared.run(prompt: prompt, options: o)
        return Self.stripFences(text)
    }

    /// Models sometimes wrap the answer in ``` or quotes despite the instruction.
    static func stripFences(_ s: String) -> String {
        var t = s
        if t.hasPrefix("```") {
            t = t.split(separator: "\n", omittingEmptySubsequences: false).dropFirst().joined(separator: "\n")
            if let r = t.range(of: "```", options: .backwards) { t = String(t[..<r.lowerBound]) }
        }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count > 2, t.first == "\"", t.last == "\"" { t = String(t.dropFirst().dropLast()) }
        return t
    }

    // MARK: Anthropic API

    private func runAPI(prompt: String) async throws -> String {
        guard let key = ClaudeService.shared.apiKey, !key.isEmpty else { throw RunError.noClaude }
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.timeoutInterval = 45
        let model = AppState.shared.claudeModel.trimmingCharacters(in: .whitespacesAndNewlines)
        let body: [String: Any] = [
            "model": model.isEmpty ? AppState.defaultClaudeModel : model,
            "max_tokens": 2048,
            "messages": [["role": "user", "content": prompt]],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw RunError.api(String(decoding: data.prefix(200), as: UTF8.self))
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let content = json["content"] as? [[String: Any]] else { throw RunError.api("unexpected reply") }
        let text = content.compactMap { $0["text"] as? String }.joined()
        return Self.stripFences(text)
    }
}
