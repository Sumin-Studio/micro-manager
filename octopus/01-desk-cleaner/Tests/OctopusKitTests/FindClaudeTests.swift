import Foundation
import Testing
@testable import OctopusKit

/// Where the app looks for the `claude` command. Everything here is in a made-up home
/// folder, so the real one on this Mac is never touched or run.
struct FindClaudeTests {
    private func home() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("find-claude-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @discardableResult
    private func put(_ bytes: [UInt8], at path: String, in home: URL, runnable: Bool = true) throws -> String {
        let file = home.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(bytes).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: runnable ? 0o755 : 0o644], ofItemAtPath: file.path)
        return file.path
    }

    private let script = Array("#!/bin/sh\necho hi\n".utf8)
    private let macBinary: [UInt8] = [0xCF, 0xFA, 0xED, 0xFE, 0, 0, 0, 0]
    private let linuxBinary: [UInt8] = [0x7F, 0x45, 0x4C, 0x46, 0, 0, 0, 0]

    @Test func theStandInForTestsComesFirstThenTheKeptPath() throws {
        let places = Brain.claudeCandidates(home: "/Users/someone", environment: ["MICROMANAGER_CLAUDE": "/tmp/stand-in"],
                                            kept: "/opt/tools/claude")
        #expect(places.first == "/tmp/stand-in")
        #expect(places.dropFirst().first == "/opt/tools/claude")
        #expect(places.contains("/Users/someone/.local/bin/claude"))
        #expect(places.contains("/opt/homebrew/bin/claude"))
    }

    @Test func theDesktopAppsCopyIsFoundNewestFirst() throws {
        let home = try home()
        defer { try? FileManager.default.removeItem(at: home) }
        let root = "Library/Application Support/Claude/claude-code"
        try put(macBinary, at: "\(root)/2.1.9/aaa/claude.app/Contents/MacOS/claude", in: home)
        let newest = try put(macBinary, at: "\(root)/2.1.345/bbb/claude.app/Contents/MacOS/claude", in: home)

        let places = Brain.claudeCandidates(home: home.path, environment: [:], kept: nil)
        #expect(places.first { $0.contains("/claude-code/") } == newest)
        // Only inside the made-up home: this Mac may have a real one in /opt or /usr/local.
        #expect(places.first { $0.hasPrefix(home.path) && Brain.usable($0) } == newest)
    }

    @Test func aNodeManagersCopyIsFound() throws {
        let home = try home()
        defer { try? FileManager.default.removeItem(at: home) }
        let shim = try put(script, at: ".nvm/versions/node/v22.4.0/bin/claude", in: home)

        let places = Brain.claudeCandidates(home: home.path, environment: [:], kept: nil)
        #expect(places.contains(shim))
        #expect(Brain.usable(shim))
    }

    @Test func onlySomethingThisMacCanRunCounts() throws {
        let home = try home()
        defer { try? FileManager.default.removeItem(at: home) }
        #expect(Brain.usable(try put(script, at: "a/claude", in: home)))
        #expect(Brain.usable(try put(macBinary, at: "b/claude", in: home)))
        // The desktop app also ships a Linux build.
        #expect(!Brain.usable(try put(linuxBinary, at: "c/claude", in: home)))
        #expect(!Brain.usable(try put(script, at: "d/claude", in: home, runnable: false)))
        #expect(!Brain.usable(home.appendingPathComponent("nothing/claude").path))
    }
}
