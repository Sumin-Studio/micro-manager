import Foundation
import Testing
@testable import ManagerKit

/// The user (12 Dec 2026): "I'm going to film content on this, so I need to almost have a
/// concept run, a content run-through that I can run through", with four scenes in order.
/// Then two more: "the morning ring will be really good as well", and "a flow where he
/// keeps calling, we keep hanging up, and eventually he jumps out and he starts stamping
/// his feet".

@Test func theWholeRunPlaysTheScenesInOrder() {
    var run = RunThrough(from: .morningRing, all: true)
    var played = [run.scene]
    while let next = run.over() { played.append(next) }
    #expect(played == [.morningRing, .closeATab, .theCall, .ignored, .tidy, .smoke])
    #expect(run.over() == nil)
}

@Test func oneSceneOnItsOwnStopsAfterItself() {
    for scene in RunThrough.Scene.allCases {
        var run = RunThrough(from: scene, all: false)
        #expect(run.over() == nil)            // a retake of one scene is that scene only
    }
}

@Test func everySceneHasANameAndGivesUpInTheEnd() {
    #expect(RunThrough.Scene.allCases.map(\.title)
            == ["Morning ring", "Close a tab", "The call", "Hang up on him", "Tidy up", "Smoke break"])
    for scene in RunThrough.Scene.allCases { #expect(scene.longest > 0) }
    // A tidy waits on Claude and carries every file: it gets the longest.
    #expect(RunThrough.Scene.tidy.longest > RunThrough.Scene.closeATab.longest)
}

/// "He keeps calling, we keep hanging up, and eventually he jumps out".
@Test func heRingsAgainEachTimeYouHangUpAndThenComesOut() {
    var ignored = RunThrough.Ignored()
    #expect(ignored.ring == 1)
    #expect(ignored.hungUpOn() == .ringsAgain)
    #expect(ignored.ring == 2)
    #expect(ignored.hungUpOn() == .ringsAgain)
    #expect(ignored.ring == 3)
    #expect(ignored.hungUpOn() == .comesOut)  // the third time he has had enough
    // Long enough to reach the red button, which the usual ring is not.
    #expect(RunThrough.Ignored.ringsFor > Call.ringsFor)
}

@Test func eachRingYouHangUpOnIsCrosserAndStaysShort() {
    let topics = (1...3).map { Lines.ignoredTopic($0) }
    #expect(Set(topics).count == 3)
    for topic in topics { #expect(topic.split(separator: " ").count <= 4) }
    #expect(Lines.ignoredTopic(9) == Lines.ignoredTopic(3))
    #expect(Lines.hungUpOnMe(pick: 0).split(separator: " ").count <= 6)
    #expect(Lines.pickedUp(pick: 0).split(separator: " ").count <= 3)
}

@Test func theTellingOffOnTheCallIsShortAndHeDoesNotAsk() {
    #expect(Lines.late.count >= 3)
    for line in Lines.late {
        #expect(line.split(separator: " ").count <= 6)
    }
    // He tells, he does not ask.
    for line in Lines.late { #expect(!line.hasSuffix("?")) }
    #expect(Lines.backToWork(pick: 0).split(separator: " ").count <= 4)
}
