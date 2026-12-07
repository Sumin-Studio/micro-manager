import Foundation
import Testing
@testable import OctopusKit

/// A throwaway folder with a pretend Desktop in it. The Mover's logic is the
/// same wherever the Desktop is. The real Desktop is tested by hand (see LOG.md).
struct Sandbox {
    let root: URL
    let desktop: URL
    let mover: Mover

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("octopus-tests-\(UUID().uuidString)").standardizedFileURL
        desktop = root.appendingPathComponent("Desktop")
        try FileManager.default.createDirectory(at: desktop, withIntermediateDirectories: true)
        mover = Mover(desktop: desktop, logFile: root.appendingPathComponent("log/moves.jsonl"), allowedRoots: [root])
    }

    func add(_ name: String, _ text: String = "hello") throws {
        try text.write(to: desktop.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }

    func path(_ relative: String) -> String { root.appendingPathComponent(relative).path }
    func exists(_ relative: String) -> Bool { FileManager.default.fileExists(atPath: path(relative)) }
    func text(_ relative: String) -> String? { try? String(contentsOfFile: path(relative), encoding: .utf8) }

    /// Every file and folder under the sandbox (not the log), with file contents.
    func snapshot() -> [String: String] {
        var out: [String: String] = [:]
        let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        while let url = walker?.nextObject() as? URL {
            let relative = String(url.standardizedFileURL.path.dropFirst(root.path.count + 1))
            if relative.hasPrefix("log") { continue }
            out[relative] = (try? String(contentsOf: url, encoding: .utf8)) ?? "<folder>"
        }
        return out
    }
}

@Test func movesFilesIntoAnExistingFolder() throws {
    let box = try Sandbox()
    try box.add("a.png")
    try box.add("b.png")
    try FileManager.default.createDirectory(atPath: box.path("Shots"), withIntermediateDirectories: true)

    let report = box.mover.carryOut(
        [Move(file: "a.png", to: box.path("Shots")), Move(file: "b.png", to: box.path("Shots"))],
        instruction: "shots to Shots"
    )

    #expect(report.moved.count == 2)
    #expect(report.skipped.isEmpty)
    #expect(box.exists("Shots/a.png") && box.exists("Shots/b.png"))
    #expect(!box.exists("Desktop/a.png") && !box.exists("Desktop/b.png"))
    // Every move is in the log.
    #expect(box.mover.readLog().filter { $0.kind == .move }.count == 2)
}

@Test func undoPutsEverythingBackExactly() throws {
    let box = try Sandbox()
    try box.add("a.png", "A")
    try box.add("b.mov", "B")
    try box.add("keep.pdf", "K")
    try FileManager.default.createDirectory(atPath: box.path("Desktop/Old"), withIntermediateDirectories: true)
    let before = box.snapshot()

    let report = box.mover.carryOut(
        [
            Move(file: "a.png", to: box.path("New/Deep")),   // folder does not exist yet
            Move(file: "b.mov", to: box.path("Desktop/Old")),
            Move(file: "Old", to: box.path("New")),          // a folder moves too
        ],
        instruction: "test"
    )
    #expect(report.moved.count == 3)
    #expect(box.snapshot() != before)
    #expect(box.text("New/Old/b.mov") == "B")

    let undo = box.mover.undoLast()
    #expect(undo.restored == 3)
    #expect(undo.problems.isEmpty)
    // Same files, same contents, and the folders made for the tidy are gone.
    #expect(box.snapshot() == before)
}

@Test func neverWritesOverAFile() throws {
    let box = try Sandbox()
    try box.add("report.pdf", "new")
    try FileManager.default.createDirectory(atPath: box.path("Docs"), withIntermediateDirectories: true)
    try "old".write(toFile: box.path("Docs/report.pdf"), atomically: true, encoding: .utf8)

    let report = box.mover.carryOut([Move(file: "report.pdf", to: box.path("Docs"))], instruction: "test")

    #expect(report.moved.count == 1)
    #expect(box.text("Docs/report.pdf") == "old")
    #expect(box.text("Docs/report 2.pdf") == "new")

    #expect(box.mover.undoLast().restored == 1)
    #expect(box.text("Desktop/report.pdf") == "new")
    #expect(box.text("Docs/report.pdf") == "old")
}

@Test func skipsMovesThatAreNotSafe() throws {
    let box = try Sandbox()
    try box.add("a.png")
    try box.add(".hidden")
    try FileManager.default.createDirectory(atPath: box.path("Desktop/Folder"), withIntermediateDirectories: true)
    try "secret".write(toFile: box.path("outside.txt"), atomically: true, encoding: .utf8)
    try "x".write(toFile: box.path("notafolder"), atomically: true, encoding: .utf8)
    let before = box.snapshot()

    let report = box.mover.carryOut(
        [
            Move(file: "../outside.txt", to: box.path("Docs")),          // not on the Desktop
            Move(file: "Folder/../../outside.txt", to: box.path("Docs")),
            Move(file: "missing.png", to: box.path("Docs")),             // does not exist
            Move(file: ".hidden", to: box.path("Docs")),                 // hidden file
            Move(file: "a.png", to: "Docs"),                             // not a full path
            Move(file: "a.png", to: "/private/var/octopus-not-allowed"), // outside the allowed places
            Move(file: "a.png", to: box.path("notafolder")),             // target is a file
            Move(file: "a.png", to: box.path("Desktop")),                // already there
            Move(file: "Folder", to: box.path("Desktop/Folder/Inner")),  // into itself
        ],
        instruction: "test"
    )

    #expect(report.moved.isEmpty)
    #expect(report.skipped.count == 9)
    #expect(box.snapshot() == before)
    #expect(!FileManager.default.fileExists(atPath: "/private/var/octopus-not-allowed"))
}

@Test func undoGoesBackOneTidyAtATime() throws {
    let box = try Sandbox()
    try box.add("a.png")
    try box.add("b.png")
    let before = box.snapshot()

    _ = box.mover.carryOut([Move(file: "a.png", to: box.path("One"))], instruction: "first")
    let middle = box.snapshot()
    _ = box.mover.carryOut([Move(file: "b.png", to: box.path("Two"))], instruction: "second")

    #expect(box.mover.lastTidy()?.instruction == "second")
    #expect(box.mover.undoLast().restored == 1)
    #expect(box.snapshot() == middle)
    #expect(box.mover.undoLast().restored == 1)
    #expect(box.snapshot() == before)
    #expect(box.mover.undoLast().found == false)
}

@Test func undoDoesNotWriteOverSomethingNew() throws {
    let box = try Sandbox()
    try box.add("a.png", "first")
    _ = box.mover.carryOut([Move(file: "a.png", to: box.path("Shots"))], instruction: "test")
    try box.add("a.png", "newcomer")   // a new file takes the old spot

    let undo = box.mover.undoLast()

    #expect(undo.restored == 1)
    #expect(box.text("Desktop/a.png") == "newcomer")
    #expect(box.text("Desktop/a 2.png") == "first")
}

@Test func undoKeepsAFolderThatGotOtherFiles() throws {
    let box = try Sandbox()
    try box.add("a.png")
    _ = box.mover.carryOut([Move(file: "a.png", to: box.path("Shots"))], instruction: "test")
    try "mine".write(toFile: box.path("Shots/other.txt"), atomically: true, encoding: .utf8)

    #expect(box.mover.undoLast().restored == 1)
    // The folder was made by the tidy, but it now holds a file, so it stays.
    #expect(box.text("Shots/other.txt") == "mine")
}

/// Uses the real Trash, with one throwaway file, and takes it out again.
@Test func trashThenPutBack() throws {
    let box = try Sandbox()
    try box.add("octopus-trash-test-\(UUID().uuidString).txt", "bin me")
    let name = try FileManager.default.contentsOfDirectory(atPath: box.desktop.path)[0]

    let report = box.mover.carryOut([Move(file: name, to: "Trash")], instruction: "bin it")
    #expect(report.moved.count == 1)
    #expect(report.moved.first?.kind == .trash)
    #expect(!box.exists("Desktop/\(name)"))

    let undo = box.mover.undoLast()
    #expect(undo.restored == 1, "could not take the file back out of the Trash: \(undo.problems)")
    #expect(box.text("Desktop/\(name)") == "bin me")
}

@Test func findsNamesWithOddSpacesOrAccents() throws {
    let box = try Sandbox()
    let real = "Screenshot 2026-10-09 at 12.05.46\u{202F}pm.png"   // the space macOS really uses
    try box.add(real)
    try box.add("cafe\u{301}.txt")                                  // e + accent as two characters

    let report = box.mover.carryOut(
        [
            Move(file: "Screenshot 2026-10-09 at 12.05.46 pm.png", to: box.path("Shots")),  // plain space
            Move(file: "caf\u{E9}.txt", to: box.path("Shots")),                              // one character
        ],
        instruction: "test"
    )

    #expect(report.skipped.isEmpty)
    #expect(box.exists("Shots/\(real)"))
    #expect(box.mover.undoLast().restored == 2)
    #expect(box.exists("Desktop/\(real)"))
}
