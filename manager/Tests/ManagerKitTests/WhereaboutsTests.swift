import Foundation
import Testing
@testable import ManagerKit

private let start = Date(timeIntervalSince1970: 2_000_000)
private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

// MARK: One place at a time

@Test func heStartsInTheNotchAndTalksInTheBubble() {
    let him = Whereabouts()
    #expect(him.place == .notch)
    #expect(him.inNotch)
    #expect(!him.out)
    #expect(him.words == .bubble)
}

@Test func aCallIsInTheNotch() {
    var him = Whereabouts()
    do { let ok = him.ring(); #expect(ok) }
    #expect(him.place == .call)
    #expect(him.inNotch)
    #expect(him.words == .call)
    // Ringing again while on the call is the same call.
    do { let ok = him.ring(); #expect(ok) }
    him.hungUp()
    #expect(him.place == .notch)
    #expect(him.words == .bubble)
}

@Test func heLeavesTheCallToComeDown() {
    var him = Whereabouts()
    _ = him.ring()
    do { let ok = him.goDown(); #expect(ok) }
    #expect(him.place == .goingDown)
    #expect(him.out)
    #expect(!him.inNotch)
    // On the way down nothing is said anywhere: it waits for him to land.
    #expect(him.words == .held)
    // The call ending late does not put him back in the notch.
    him.hungUp()
    #expect(him.place == .goingDown)
    him.landed()
    #expect(him.place == .desk)
    #expect(him.words == .desk)
}

@Test func heNeverRingsFromTheDesk() {
    var him = Whereabouts()
    do { let ok = him.goDown(); #expect(ok) }
    him.landed()
    do { let ok = him.ring(); #expect(!ok) }
    #expect(him.place == .desk)
    // Already out: there is no coming down again.
    do { let ok = him.goDown(); #expect(!ok) }
}

@Test func heGoesBackUpIntoTheNotch() {
    var him = Whereabouts()
    do { let ok = him.goUp(); #expect(!ok) }
    _ = him.goDown()
    him.landed()
    do { let ok = him.goUp(); #expect(ok) }
    #expect(him.place == .goingUp)
    #expect(him.words == .held)
    do { let ok = him.ring(); #expect(!ok) }
    do { let ok = him.goUp(); #expect(!ok) }
    him.home()
    #expect(him.place == .notch)
    do { let ok = him.ring(); #expect(ok) }
}

@Test func aDropThatCannotHappenPutsHimBack() {
    var him = Whereabouts()
    _ = him.goDown()
    him.stayed()
    #expect(him.place == .notch)
    #expect(him.words == .bubble)
}

// MARK: Walking the floor

@Test func noRoundsOutsideASession() {
    var rounds = Rounds()
    do { let ok = rounds.due(now: at(100_000), calm: true, here: true); #expect(!ok) }
}

@Test func aRoundComesAfterAWhileInACalmSession() {
    var rounds = Rounds()
    rounds.reset(now: start, pick: 0)
    let first = Rounds.every.lowerBound
    do { let ok = rounds.due(now: at(first - 1), calm: true, here: true); #expect(!ok) }
    do { let ok = rounds.due(now: at(first), calm: true, here: true); #expect(ok) }
    // Once only, until he is back and it is set again.
    do { let ok = rounds.due(now: at(first + 1), calm: true, here: true); #expect(!ok) }
    rounds.reset(now: at(first + 30), pick: 1)
    do { let ok = rounds.due(now: at(first + 30 + Rounds.every.upperBound), calm: true, here: true); #expect(ok) }
}

@Test func aRoundWaitsWhileYouAreAwayOrHeIsCross() {
    var rounds = Rounds()
    rounds.reset(now: start, pick: 0)
    let due = Rounds.every.lowerBound
    do { let ok = rounds.due(now: at(due), calm: false, here: true); #expect(!ok) }
    // He tries again a minute later.
    do { let ok = rounds.due(now: at(due + 30), calm: true, here: true); #expect(!ok) }
    do { let ok = rounds.due(now: at(due + Rounds.retry), calm: true, here: false); #expect(!ok) }
    do { let ok = rounds.due(now: at(due + Rounds.retry * 2), calm: true, here: true); #expect(ok) }
}

@Test func practiceRoundsComeSooner() {
    var rounds = Rounds(speed: 10)
    rounds.reset(now: start, pick: 0)
    do { let ok = rounds.due(now: at(Rounds.every.lowerBound / 10), calm: true, here: true); #expect(ok) }
}

@Test func stoppingTheRoundsClearsThem() {
    var rounds = Rounds()
    rounds.reset(now: start, pick: 0)
    rounds.stop()
    do { let ok = rounds.due(now: at(100_000), calm: true, here: true); #expect(!ok) }
}

// MARK: His lines for the desk

@Test func theNewLinesHaveAVersionForEveryPick() {
    let reddit = Offence(entry: "reddit.com", name: "reddit.com", kind: .site, app: "Safari", bundleID: "com.apple.Safari")
    for pick in 0..<6 {
        #expect(Lines.checkIn(reddit, task: "Write the report", pick: pick).contains("reddit.com"))
        #expect(!Lines.walkingTheFloor(task: "Write the report", pick: pick).isEmpty)
        #expect(!Lines.backUpstairs(pick: pick).isEmpty)
    }
}

// MARK: The office

@Test func heDoesNotLeaveUntilHeHasSatDown() {
    var office = Office()
    do { let ok = office.due(now: at(100_000), calm: true); #expect(!ok) }
    #expect(office.leavesAt == nil)
}

@Test func aQuietMinuteIsHowLongHeSits() {
    #expect(Office.quietFor == 60)
}

@Test func afterAQuietMinuteHeGoesBackToTheOffice() {
    var office = Office()
    office.sat(now: start)
    #expect(office.leavesAt == at(Office.quietFor))
    do { let ok = office.due(now: at(Office.quietFor - 1), calm: true); #expect(!ok) }
    do { let ok = office.due(now: at(Office.quietFor), calm: true); #expect(ok) }
    // Once only, until he has sat down again.
    do { let ok = office.due(now: at(Office.quietFor + 1), calm: true); #expect(!ok) }
    #expect(office.leavesAt == nil)
}

@Test func anythingHappeningStartsTheWaitAgain() {
    var office = Office()
    office.sat(now: start)
    office.stirred()
    #expect(office.leavesAt == nil)
    do { let ok = office.due(now: at(Office.quietFor), calm: true); #expect(!ok) }
    office.sat(now: at(100))
    do { let ok = office.due(now: at(Office.quietFor), calm: true); #expect(!ok) }
    do { let ok = office.due(now: at(100 + Office.quietFor), calm: true); #expect(ok) }
}

@Test func heStaysWhileSomethingIsGoingOn() {
    var office = Office()
    office.sat(now: start)
    do { let ok = office.due(now: at(Office.quietFor), calm: false); #expect(!ok) }
    // He asks again a little later.
    #expect(office.leavesAt == at(Office.quietFor + Office.retry))
    do { let ok = office.due(now: at(Office.quietFor + Office.retry), calm: true); #expect(ok) }
}

@Test func aPracticeRunLeavesSooner() {
    var office = Office(speed: 6)
    office.sat(now: start)
    #expect(office.leavesAt == at(Office.quietFor / 6))
}

@Test func heSaysHeIsGoingBackToTheOffice() {
    for pick in 0..<4 {
        #expect(Lines.backToTheOffice(pick: pick).lowercased().contains("office"))
    }
}

@Test func aClickOnHimOnTheDeskGetsAQuestionAndNoCall() {
    for pick in 0..<3 {
        #expect(Lines.youClicked(pick: pick).contains("?"))
        #expect(!Lines.youClicked(pick: pick).lowercased().contains("called"))
    }
    #expect(!Lines.tidyOnItHere.lowercased().contains("coming down"))
    #expect(Lines.callingYou.lowercased().contains("call"))
}

