import Foundation
import Testing
@testable import OctopusKit

@Test func plainUndoWordsNeedNoClaude() {
    #expect(Tidy.meansUndo("Put it back."))
    #expect(Tidy.meansUndo("undo"))
    #expect(Tidy.meansUndo("  Put everything back!  "))
    #expect(!Tidy.meansUndo("put the screenshots back in the Shots folder"))
    #expect(!Tidy.meansUndo("clean up my desktop"))
}

@Test func doneLineCountsByPlace() {
    func moved(_ to: String) -> Mover.Entry { Mover.Entry(batch: "b", kind: .move, from: "/d/x", to: to, time: Date()) }
    var report = Mover.Report()
    report.moved = [
        moved("/Volumes/SSD/COTH/a.png"), moved("/Volumes/SSD/COTH/b.png"),
        Mover.Entry(batch: "b", kind: .trash, from: "/d/c.mov", to: "/t/c.mov", time: Date()),
    ]
    #expect(Tidy.line(for: report) == "All done · 2 to COTH, 1 to the Trash")

    report.skipped = [Mover.Skipped(file: "x", why: "not on the Desktop")]
    #expect(Tidy.line(for: report) == "All done · 2 to COTH, 1 to the Trash · 1 left alone")

    report.moved = []
    #expect(Tidy.line(for: report) == "I couldn't move anything. x: not on the Desktop.")
}

@Test func undoLine() {
    #expect(Tidy.line(for: Mover.UndoReport(restored: 0, problems: [], found: false)) == "Nothing to put back.")
    #expect(Tidy.line(for: Mover.UndoReport(restored: 9)) == "Put back 9.")
}

@Test func readsThePlanClaudePrints() throws {
    let printed = #"{"type":"result","is_error":false,"result":"","structured_output":{"moves":[{"file":"a.png","to":"/Users/x/COTH"}],"undo":false}}"#
    let plan = try Brain.readPlan(from: Data(printed.utf8))
    #expect(plan.moves == [Move(file: "a.png", to: "/Users/x/COTH")])

    let failed = #"{"type":"result","is_error":true,"result":"Not logged in"}"#
    #expect(throws: Brain.Problem.self) { try Brain.readPlan(from: Data(failed.utf8)) }
    #expect(throws: Brain.Problem.self) { try Brain.readPlan(from: Data("garbage".utf8)) }
}
