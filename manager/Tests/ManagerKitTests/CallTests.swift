import Foundation
import Testing
@testable import ManagerKit

private let start = Date(timeIntervalSince1970: 2_000_000)
private let reddit = Offence(entry: "reddit.com", name: "reddit.com", kind: .site, app: "Safari", bundleID: "com.apple.Safari",
                             url: "https://www.reddit.com/")

private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

// MARK: Ringing

@Test func whatHeSaysWhileItRingsWaitsForThePickUp() {
    var call = Call(topic: "Quick sync", at: start)
    #expect(call.phase == .ringing)
    call.he("Quick one.", at: at(1))
    #expect(call.messages.isEmpty)
    #expect(call.waiting == ["Quick one."])

    call.pickUp(at: at(2))
    #expect(call.phase == .live)
    #expect(call.waiting.isEmpty)
    #expect(call.messages.map(\.who) == [.call, .him])
    #expect(call.messages.map(\.text) == [Lines.pickedUp(.you), "Quick one."])
}

@Test func itRingsOutAndHePicksUpForYou() {
    var call = Call(topic: "Quick sync", at: start)
    call.pickUp(at: at(Call.ringsFor), how: .rangOut)
    #expect(call.phase == .live)
    #expect(call.messages.first?.text == Lines.pickedUp(.rangOut))
}

@Test func declineDoesNotDecline() {
    var call = Call(topic: "Quick sync", at: start)
    call.pickUp(at: at(1), how: .declined)
    #expect(call.phase == .live)
    #expect(call.messages.first?.text == Lines.pickedUp(.declined))
}

@Test func pickingUpTwiceChangesNothing() {
    var call = Call(topic: "Quick sync", at: start)
    call.pickUp(at: at(1))
    call.pickUp(at: at(5), how: .rangOut)
    #expect(call.answered == at(1))
    #expect(call.messages.count == 1)
}

// MARK: The clock

@Test func theClockRunsFromThePickUpAndStopsAtTheHangUp() {
    var call = Call(topic: "Quick sync", at: start)
    #expect(call.length(at: at(10)) == 0)
    call.pickUp(at: at(3))
    #expect(call.length(at: at(45)) == 42)
    call.hangUp(at: at(60))
    #expect(call.length(at: at(500)) == 57)
}

@Test func theClockReadsLikeACall() {
    #expect(Call.clock(0) == "00:00")
    #expect(Call.clock(42.9) == "00:42")
    #expect(Call.clock(65) == "01:05")
    #expect(Call.clock(3723) == "1:02:03")
    #expect(Call.clock(-4) == "00:00")
}

// MARK: The chat

@Test func youAndTheCallBothGetLines() {
    var call = Call(topic: "Quick sync", at: start)
    call.pickUp(at: at(1))
    call.he("Is that work?", at: at(2))
    call.you("This is work", at: at(3))
    call.note(Lines.onlyHostCanUnmute, at: at(4))
    #expect(call.messages.map(\.who) == [.call, .him, .you, .call])
    #expect(Set(call.messages.map(\.id)).count == 4)
}

@Test func theChatKeepsOnlyTheLastLines() {
    var call = Call(topic: "Quick sync", at: start)
    call.pickUp(at: at(1))
    for n in 0..<(Call.keeps + 10) { call.he("\(n)", at: at(2)) }
    #expect(call.messages.count == Call.keeps)
    #expect(call.messages.last?.text == "\(Call.keeps + 9)")
    // Ids keep counting up, so a view can tell an old line from a new one.
    #expect(call.messages.map(\.id) == call.messages.map(\.id).sorted())
}

// MARK: Hanging up

@Test func heHangsUp() {
    var call = Call(topic: "Quick sync", at: start)
    call.pickUp(at: at(1))
    call.hangUp(at: at(9))
    #expect(call.phase == .over)
    #expect(!call.youHungUp)
    #expect(call.messages.last?.text == Lines.heLeft)
}

@Test func youHangUpAndNothingMoreIsSaid() {
    var call = Call(topic: "Quick sync", at: start)
    call.pickUp(at: at(1))
    call.hangUp(at: at(4), byYou: true)
    #expect(call.youHungUp)
    #expect(call.messages.last?.text == Lines.youLeft)
    let before = call
    call.he("Hello?", at: at(5))
    call.you("Bye", at: at(5))
    call.hangUp(at: at(6))
    #expect(call == before)
}

@Test func aCallNobodyPickedUpIsMissed() {
    var call = Call(topic: "Quick sync", at: start)
    call.he("Quick one.", at: at(1))
    call.hangUp(at: at(2))
    #expect(call.phase == .over)
    #expect(call.answered == nil)
    #expect(call.messages.map(\.text) == [Lines.missedCall])
}

// MARK: The words

@Test func theTopicNamesWhatItIsAbout() {
    for pick in 0..<6 {
        #expect(Lines.callTopic(reddit, pick: pick).contains("reddit.com"))
    }
}
