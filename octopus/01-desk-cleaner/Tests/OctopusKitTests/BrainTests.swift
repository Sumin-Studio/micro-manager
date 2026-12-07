import Foundation
import Testing
@testable import OctopusKit

/// The `claude` command is replaced by a small script, so nothing here reaches Claude.
/// One at a time: the tests share the setting that says which `claude` to run.
@Suite(.serialized) struct BrainTests {
    private struct Answer: Decodable {
        var onTask: Bool
        var why: String
    }

    /// Write a stand-in for `claude` and point the app at it. Returns the folder to remove.
    private func standIn(_ script: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("brain-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("claude")
        try ("#!/bin/sh\n" + script + "\n").write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        setenv("MICROMANAGER_CLAUDE", file.path, 1)
        return folder
    }

    private func tidyUp(_ folder: URL) {
        unsetenv("MICROMANAGER_CLAUDE")
        try? FileManager.default.removeItem(at: folder)
    }

    @Test func aShortAnswerIsRead() async throws {
        let folder = try standIn(#"echo '{"is_error":false,"structured_output":{"onTask":false,"why":"That is the news."}}'"#)
        defer { tidyUp(folder) }

        let data = try await Brain().ask("anything", rules: "none", schema: "{}", timeout: 10)
        let answer = try JSONDecoder().decode(Answer.self, from: data)
        #expect(answer.onTask == false)
        #expect(answer.why == "That is the news.")
    }

    @Test func notBeingLoggedInIsSaidInWords() async throws {
        let folder = try standIn(#"echo '{"is_error":true,"result":"Not logged in · Please run /login"}'; exit 1"#)
        defer { tidyUp(folder) }

        do {
            _ = try await Brain().ask("anything", rules: "none", schema: "{}", timeout: 10)
            Issue.record("it should not have answered")
        } catch {
            #expect(error.localizedDescription.contains("Not logged in"))
        }
    }

    /// The real command has been seen to sit for minutes and not act on a polite stop.
    @Test func aClaudeThatWillNotStopIsStoppedAnyway() async throws {
        let folder = try standIn("trap '' TERM\nwhile true; do sleep 1; done")
        defer { tidyUp(folder) }

        let began = Date()
        do {
            _ = try await Brain().ask("anything", rules: "none", schema: "{}", timeout: 1)
            Issue.record("it should not have answered")
        } catch {
            #expect(error.localizedDescription.contains("too long"))
        }
        #expect(Date().timeIntervalSince(began) < 15)
    }
}
