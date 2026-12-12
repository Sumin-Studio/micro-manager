import Foundation
import Testing
@testable import ManagerKit

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

/// A moment on 12 Dec 2026, by the clock.
private func at(_ hour: Int, _ minute: Int = 0, day: Int = 12) -> Date {
    utc.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

// MARK: The plan

@Test func aNewDayStartsAtFourInTheMorning() {
    #expect(DayPlan.day(of: at(9), calendar: utc) == "2026-12-12")
    #expect(DayPlan.day(of: at(3, 59), calendar: utc) == "2026-12-11")
    #expect(DayPlan.day(of: at(4), calendar: utc) == "2026-12-12")
    #expect(DayPlan.day(of: at(1, day: 13), calendar: utc) == "2026-12-12")
}

@Test func noPlanMeansHeRings() {
    #expect(DayPlan.isOwed(nil, now: at(9), calendar: utc))
}

@Test func aPlanForTodayIsNotOwedAgainEvenOnceItsHoursAreOver() {
    let plan = DayPlan(starts: at(9), ends: at(17), calendar: utc)
    #expect(!DayPlan.isOwed(plan, now: at(10), calendar: utc))
    #expect(plan.isOn(at: at(10)))
    #expect(!DayPlan.isOwed(plan, now: at(20), calendar: utc))
    #expect(!plan.isOn(at: at(20)))
}

@Test func yesterdaysPlanIsOwedAgainTheNextMorning() {
    let plan = DayPlan(starts: at(9), ends: at(17), calendar: utc)
    #expect(!DayPlan.isOwed(plan, now: at(2, day: 13), calendar: utc))
    #expect(DayPlan.isOwed(plan, now: at(8, day: 13), calendar: utc))
    #expect(!plan.isOn(at: at(8, day: 13)))
}

@Test func hoursSetLateAtNightRunPastFourInTheMorning() {
    let plan = DayPlan(starts: at(3, 20, day: 13), ends: at(5, day: 13), calendar: utc)
    #expect(plan.day == "2026-12-12")
    #expect(plan.isOn(at: at(4, 30, day: 13)))
    #expect(!DayPlan.isOwed(plan, now: at(4, 30, day: 13), calendar: utc))
    #expect(DayPlan.isOwed(plan, now: at(5, day: 13), calendar: utc))
}

@Test func quittingEndsTodaysHoursAndHeDoesNotRingAgainUntilTomorrow() {
    var plan = DayPlan(starts: at(9), ends: at(17), calendar: utc)
    plan.stop(at: at(11))
    #expect(!plan.isOn(at: at(11)))
    #expect(!DayPlan.isOwed(plan, now: at(12), calendar: utc))
    #expect(DayPlan.isOwed(plan, now: at(8, day: 13), calendar: utc))
    // Hours that are over already stay as they were.
    var done = DayPlan(starts: at(9), ends: at(10), calendar: utc)
    done.stop(at: at(11))
    #expect(done.ends == at(10))
}

@Test func aPlanSurvivesBeingSaved() throws {
    let plan = DayPlan(starts: at(9), ends: at(17), calendar: utc)
    let back = try JSONDecoder().decode(DayPlan.self, from: JSONEncoder().encode(plan))
    #expect(back == plan)
}

// MARK: The hours on offer

@Test func inTheMorningTheHoursAreFiveSixAndAnHour() {
    let hours = Hours.choices(now: at(9, 12), calendar: utc)
    #expect(hours.map(\.title) == ["Until 5 pm", "Until 6 pm", "Just an hour"])
    #expect(hours.map(\.ends) == [at(17), at(18), at(10, 12)])
    #expect(hours[0].words == "until 5 pm")
}

@Test func closeToFiveTheHoursMoveOn() {
    // 4:45 pm: five is too close to be worth offering.
    let hours = Hours.choices(now: at(16, 45), calendar: utc)
    #expect(hours.map(\.title) == ["Until 6 pm", "Until 7 pm", "Just an hour"])
}

@Test func inTheEveningTheHoursAreTheNextWholeOnes() {
    let hours = Hours.choices(now: at(19, 10), calendar: utc)
    #expect(hours.map(\.title) == ["Until 8 pm", "Until 9 pm", "Just an hour"])
    #expect(hours.map(\.ends) == [at(20), at(21), at(20, 10)])
}

@Test func lateAtNightFiveMeansTheNextWholeHoursNotTomorrowAfternoon() {
    let hours = Hours.choices(now: at(3, 20, day: 13), calendar: utc)
    #expect(hours.map(\.title) == ["Until 4 am", "Until 5 am", "Just an hour"])
    #expect(hours.map(\.ends) == [at(4, day: 13), at(5, day: 13), at(4, 20, day: 13)])
}

@Test func clockTimesReadAsHeSaysThem() {
    #expect(Hours.clock(at(17), calendar: utc) == "5 pm")
    #expect(Hours.clock(at(9, 30), calendar: utc) == "9:30 am")
    #expect(Hours.clock(at(12), calendar: utc) == "noon")
    #expect(Hours.clock(at(0), calendar: utc) == "midnight")
}

// MARK: The setup call

private let usual = BlockList.starter

@Test func theCallOpensWithHelloAndTheHours() {
    let setup = DaySetup(sites: usual, now: at(9), calendar: utc)
    let turn = setup.opening()
    #expect(turn.lines.count == 2)
    #expect(turn.lines[0].hasPrefix("Morning."))
    #expect(turn.lines[1] == Lines.setupAskHours)
    #expect(turn.choices == ["Until 5 pm", "Until 6 pm", "Just an hour"])
    #expect(turn.outcome == nil)
}

@Test func someoneNewIsGreetedAsNew() {
    let setup = DaySetup(sites: usual, now: at(9), firstTime: true, calendar: utc)
    #expect(setup.opening().lines[0].contains("manager"))
}

@Test func twoAnswersAndTheDayIsSet() {
    var setup = DaySetup(sites: usual, now: at(9), calendar: utc)
    let sites = setup.choose(1)
    #expect(setup.step == .sites)
    #expect(sites.lines.last?.contains(usual[0]) == true)
    #expect(sites.choices == ["Keep these", "Let me pick"])

    let done = setup.choose(0)
    #expect(setup.step == .done)
    #expect(done.choices.isEmpty)
    #expect(done.outcome == DaySetup.Outcome(ends: at(18), until: "until 6 pm", sites: usual, askMacOS: false))
    #expect(done.lines.last?.contains("until 6 pm") == true)
}

@Test func theBannedSitesAreRememberedFromBefore() {
    let mine = ["linkedin.com", "reddit.com"]
    var setup = DaySetup(sites: mine, now: at(9), calendar: utc)
    let asked = setup.choose(0)
    #expect(asked.lines.last?.contains("linkedin.com") == true)
    #expect(asked.lines.last?.contains("same as last time") == true)
    #expect(setup.choose(0).outcome?.sites == mine)
}

@Test func pickingGoesThroughEveryKindAndChangesTheList() {
    var setup = DaySetup(sites: ["linkedin.com"] + SiteKind.video.entries, now: at(9), calendar: utc)
    _ = setup.choose(0)
    let first = setup.choose(1)
    #expect(setup.step == .kinds)
    #expect(setup.kind == .social)
    #expect(first.choices == ["Ban it", "Allow it"])

    // Ban social, allow video, ban news, allow the rest.
    var last = DaySetup.Turn()
    for answer in [0, 1, 0, 1, 1, 1] { last = setup.choose(answer) }
    #expect(setup.step == .done)
    let sites = last.outcome?.sites ?? []
    #expect(sites.contains("linkedin.com"))
    #expect(sites.contains("reddit.com"))
    #expect(sites.contains("bbc.com"))
    #expect(!sites.contains("youtube.com"))
    #expect(!sites.contains("amazon.com"))
    #expect(Set(sites).count == sites.count)
}

@Test func banningAKindTwiceAddsNothingTwice() {
    var setup = DaySetup(sites: SiteKind.social.entries, now: at(9), calendar: utc)
    _ = setup.choose(0)
    _ = setup.choose(1)
    _ = setup.choose(0)
    #expect(setup.sites == SiteKind.social.entries)
}

@Test func withNothingBannedHeOffersToPick() {
    var setup = DaySetup(sites: [], now: at(9), calendar: utc)
    let asked = setup.choose(0)
    #expect(asked.choices == ["Let me pick", "Nothing today"])
    #expect(setup.choose(1).outcome?.sites == [])
}

@Test func heAsksAboutMacOSOnlyWhenHeCannotSee() {
    var blind = DaySetup(sites: usual, now: at(9), needsAccess: true, calendar: utc)
    _ = blind.choose(0)
    let asked = blind.choose(0)
    #expect(blind.step == .access)
    #expect(asked.choices == ["Allow it", "Not now"])
    #expect(asked.outcome == nil)
    #expect(blind.choose(0).outcome?.askMacOS == true)

    var no = DaySetup(sites: usual, now: at(9), needsAccess: true, calendar: utc)
    _ = no.choose(0); _ = no.choose(0)
    #expect(no.choose(1).outcome?.askMacOS == false)
}

@Test func anAnswerThatIsNotOnOfferIsAskedAgain() {
    var setup = DaySetup(sites: usual, now: at(9), calendar: utc)
    let again = setup.choose(7)
    #expect(setup.step == .hours)
    #expect(again.lines == [Lines.setupAskHours])
    #expect(again.choices.count == 3)
}

@Test func nothingMoreIsHeardOnceItIsDone() {
    var setup = DaySetup(sites: usual, now: at(9), calendar: utc)
    _ = setup.choose(0); _ = setup.choose(0)
    #expect(setup.choose(0) == DaySetup.Turn())
}

// MARK: The day's watch

@Test func theDaysWatchRunsUntilTheHoursEnd() {
    var manager = Manager()
    manager.start(until: at(17), now: at(9))
    #expect(manager.session?.ends == at(17))
    #expect(manager.isWatching)
    #expect(manager.look(now: at(16, 59), seen: nil).events.isEmpty)
    let over = manager.look(now: at(17), seen: nil)
    #expect(over.events.contains { if case .sessionOver = $0 { return true } else { return false } })
    #expect(!manager.isWatching)
}

@Test func hisLinesNeverQuoteATask() {
    let reddit = Offence(entry: "reddit.com", name: "reddit.com", kind: .site, app: "Safari", bundleID: "com.apple.Safari")
    let report = Report(task: Manager.work, minutes: 480, offTaskMinutes: 12, tellingsOff: 2, closed: 1)
    for pick in 0..<8 {
        let said = [
            Lines.checkIn(reddit, task: Manager.work, pick: pick),
            Lines.scold(reddit, task: Manager.work, pick: pick),
            Lines.closed(reddit, task: Manager.work, pick: pick),
            Lines.sessionOver(report, pick: pick),
            Lines.dayStarted("until 5 pm", pick: pick),
            Lines.walkingTheFloor(task: Manager.work, pick: pick),
        ]
        for line in said {
            #expect(!line.contains("“"))
            #expect(!line.lowercased().contains("session"))
        }
    }
}
