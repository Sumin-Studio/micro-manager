import Foundation
import OctopusKit

/// Prints a line right away, also when the output goes to a file.
public func out(_ line: String) {
    FileHandle.standardOutput.write(Data((line + "\n").utf8))
}

/// Command line helpers for building and testing. No window.
///
///   Octopus --plan "words"   ask Claude for a plan for the real Desktop and print it. Nothing moves.
///   Octopus --tidy "words"   plan it and carry it out.
///   Octopus --undo           put the last tidy back.
public struct DevTool: Sendable {
    enum Job: Sendable { case plan(String), tidy(String), undo }
    let job: Job

    public init?(_ arguments: [String]) {
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
            return arguments[index + 1]
        }
        if let words = value(after: "--plan") { job = .plan(words) }
        else if let words = value(after: "--tidy") { job = .tidy(words) }
        else if arguments.contains("--undo") { job = .undo }
        else { return nil }
    }

    public func run() async {
        let tidy = Tidy()
        let started = Date()
        switch job {
        case .undo:
            let report = await tidy.undo()
            out(Tidy.line(for: report))
            report.problems.forEach { out("problem: \($0)") }

        case .plan(let words), .tidy(let words):
            do {
                let decision = try await tidy.decide(instruction: words)
                out(String(format: "decided in %.1f s", Date().timeIntervalSince(started)))
                switch decision {
                case .move(let moves):
                    for move in moves { out("  \(move.file)  ->  \(move.to)") }
                    guard case .tidy = job else {
                        out("\(moves.count) moves planned. Nothing moved.")
                        return
                    }
                    let report = await tidy.carryOut(moves, instruction: words)
                    for skipped in report.skipped { out("left alone: \(skipped.file) (\(skipped.why))") }
                    out(Tidy.line(for: report))
                case .ask(let question): out("asks: \(question)")
                case .undo:
                    out("means: put it back")
                    if case .tidy = job { out(Tidy.line(for: await tidy.undo())) }
                case .nothing(let why): out("says: \(why)")
                }
            } catch {
                out("problem: \(error.localizedDescription)")
            }
        }
    }
}
