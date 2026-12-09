import Foundation

/// One tidy from start to end: your words in, files moved, a line to show you.
/// The app's window and the command line tools both go through here.
public struct Tidy: Sendable {
    public var brain = Brain()
    public var mover = Mover()
    /// The name of the app he lives in, for messages that send you to System Settings.
    public var appName = "Octopus"

    public init(brain: Brain = Brain(), mover: Mover = Mover(), appName: String = "Octopus") {
        self.brain = brain
        self.mover = mover
        self.appName = appName
    }

    public enum Decision: Equatable, Sendable {
        case move([Move])
        case ask(String)      // Claude needs one thing cleared up first
        case undo             // "put it back"
        case nothing(String)  // nothing to do, with a short reason
    }

    /// Work out what to do. Nothing moves here.
    public func decide(instruction: String, earlier: [Brain.Exchange] = []) async throws -> Decision {
        // The plain ways of saying undo need no thinking.
        if earlier.isEmpty, Self.meansUndo(instruction) { return .undo }

        let items: [DesktopItem]
        do {
            items = try DesktopList.items(in: mover.desktop)
        } catch {
            throw Brain.Problem.failed("I'm not allowed to look at the Desktop. Allow \(appName) in System Settings, Privacy & Security, Files and Folders.")
        }
        let plan = try await brain.plan(instruction: instruction, earlier: earlier, desktop: mover.desktop, items: items)

        if !plan.moves.isEmpty { return .move(plan.moves) }
        if plan.undo == true { return .undo }
        if let question = plan.question, !question.isEmpty { return .ask(question) }
        return .nothing(plan.say ?? "Nothing on the Desktop fits that.")
    }

    /// Move the files. Runs off the main thread so the window stays alive.
    public func carryOut(_ moves: [Move], instruction: String) async -> Mover.Report {
        let mover = self.mover
        return await Task.detached { mover.carryOut(moves, instruction: instruction) }.value
    }

    public func undo() async -> Mover.UndoReport {
        let mover = self.mover
        return await Task.detached { mover.undoLast() }.value
    }

    // MARK: Words

    public static func meansUndo(_ text: String) -> Bool {
        let plain = text.lowercased().filter { $0.isLetter || $0 == " " }.trimmingCharacters(in: .whitespaces)
        return ["undo", "undo that", "undo it", "put it back", "put them back", "put it all back",
                "put everything back", "put that back"].contains(plain)
    }

    /// "All done · 9 to COTH, 3 to the Trash"
    public static func line(for report: Mover.Report) -> String {
        guard !report.moved.isEmpty else {
            if let first = report.skipped.first { return "I couldn't move anything. \(first.file): \(first.why)." }
            return "Nothing to move."
        }
        var places: [String] = []
        var counts: [String: Int] = [:]
        for entry in report.moved {
            let place = entry.kind == .trash
                ? "the Trash"
                : URL(fileURLWithPath: entry.to ?? "").deletingLastPathComponent().lastPathComponent
            if counts[place] == nil { places.append(place) }
            counts[place, default: 0] += 1
        }
        places.sort { counts[$0]! > counts[$1]! }
        var parts = places.prefix(3).map { "\(counts[$0]!) to \($0)" }
        let rest = places.dropFirst(3).reduce(0) { $0 + counts[$1]! }
        if rest > 0 { parts.append("\(rest) elsewhere") }
        var line = "All done · " + parts.joined(separator: ", ")
        if !report.skipped.isEmpty { line += " · \(report.skipped.count) left alone" }
        return line
    }

    public static func line(for undo: Mover.UndoReport) -> String {
        guard undo.found else { return "Nothing to put back." }
        var line = "Put back \(undo.restored)."
        if let first = undo.problems.first {
            line += " " + first
            if undo.problems.count > 1 { line += " And \(undo.problems.count - 1) more like it." }
        }
        return line
    }
}
