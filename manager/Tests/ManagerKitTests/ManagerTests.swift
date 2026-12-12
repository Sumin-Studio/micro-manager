import Foundation
import Testing
@testable import ManagerKit

private let reddit = Seen(app: "Safari", bundleID: "com.apple.Safari", title: "the front page", url: "https://www.reddit.com/r/all/")
private let work = Seen(app: "Xcode", bundleID: "com.apple.dt.Xcode", title: "Manager.swift")

/// Drives a Manager one second at a time and keeps what happened.
/// The first look starts the clock, so N looks at something are N - 1 seconds of it.
private struct Run {
    var manager = Manager()
    var now = Date(timeIntervalSince1970: 1_000_000)
    var events: [Event] = []
    var last = Verdict(mood: .off, offence: nil, closesIn: nil, events: [])

    /// Look once a second for `seconds` seconds at the same thing.
    mutating func watch(_ seen: Seen?, for seconds: Int) {
        for _ in 0..<seconds {
            now.addTimeInterval(1)
            last = manager.look(now: now, seen: seen)
            events += last.events
        }
    }

    var names: [String] {
        events.map {
            switch $0 {
            case .doubt: return "doubt"
            case .scold: return "scold"
            case .march: return "march"
            case .close: return "close"
            case .backOnTask: return "back"
            case .nag: return "nag"
            case .sessionOver: return "over"
            case .scrolling: return "scrolling"
            case .wonder: return "wonder"
            }
        }
    }
}

// MARK: The block list

@Test func aSiteMatchesByTheAddressOfTheTab() {
    let list = BlockList(["reddit.com"])
    #expect(list.offence(in: reddit)?.kind == .site)
    #expect(list.offence(in: Seen(app: "Safari", url: "https://old.reddit.com/top"))?.entry == "reddit.com")
    #expect(list.offence(in: Seen(app: "Safari", url: "https://notreddit.com/")) == nil)
    #expect(list.offence(in: Seen(app: "Safari", url: "https://example.com/?q=reddit.com")) == nil)
    #expect(list.offence(in: Seen(app: "Safari", url: "file:///Users/me/reddit.com.html")) == nil)
}

@Test func aLineWithAPathOnlyMatchesUnderThatPath() {
    let list = BlockList(["linkedin.com/feed"])
    #expect(list.offence(in: Seen(app: "Safari", url: "https://www.linkedin.com/feed/")) != nil)
    #expect(list.offence(in: Seen(app: "Safari", url: "https://www.linkedin.com/feed/update/1")) != nil)
    #expect(list.offence(in: Seen(app: "Safari", url: "https://www.linkedin.com/jobs/")) == nil)
    #expect(list.offence(in: Seen(app: "Safari", url: "https://www.linkedin.com/feedback")) == nil)
}

@Test func anAppMatchesByItsName() {
    let list = BlockList(["Messages"])
    let found = list.offence(in: Seen(app: "Messages", bundleID: "com.apple.MobileSMS"))
    #expect(found?.kind == .app)
    #expect(found?.canAct == true)
    #expect(list.offence(in: work) == nil)
}

@Test func withNoAddressABrowserTitleIsOnlyAGuess() {
    let list = BlockList(["youtube.com", "x.com"])
    let firefox = Seen(app: "Firefox", bundleID: "org.mozilla.firefox", title: "Cat videos - YouTube")
    let found = list.offence(in: firefox)
    #expect(found?.kind == .title)
    #expect(found?.canAct == false)
    // "x" is too short to guess from, and a title in another app is never a guess.
    #expect(list.offence(in: Seen(app: "Firefox", bundleID: "org.mozilla.firefox", title: "Chapter X")) == nil)
    #expect(list.offence(in: Seen(app: "Pages", bundleID: "com.apple.iWork.Pages", title: "YouTube script")) == nil)
}

@Test func linesTheUserTypesAreCleanedUp() {
    #expect(BlockList.tidy("https://www.Reddit.com/r/all/?sort=new") == "reddit.com/r/all")
    #expect(BlockList.tidy("  Messages ") == "Messages")
    #expect(BlockList.tidy("   ") == nil)
}

// MARK: The ladder

/// The user (12 Dec 2026): "If I get caught on X, 3, 2, 1, countdown, close. We don't need a
/// dialogue box saying, 'What are you doing?' Just go for it ... It's giving me way too many
/// warnings, way too much, and then gives us way too much time."
@Test func caughtHeComesOverCountsThreeAndClosesIt() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 25, now: run.now)

    run.watch(reddit, for: 2)
    #expect(run.last.mood == .watching)       // a tab going past is not even looked at
    run.watch(reddit, for: 2)
    #expect(run.last.mood == .suspicious)     // he has seen it: a look, and nothing said
    #expect(run.events.isEmpty)
    run.watch(reddit, for: 2)
    #expect(run.last.mood == .marching)       // the one warning: he is on his way
    run.watch(reddit, for: 2)
    #expect(run.last.mood == .countdown)
    #expect(run.last.closesIn == 3)
    run.watch(reddit, for: 2)
    #expect(run.last.closesIn == 1)
    run.watch(reddit, for: 1)
    #expect(run.last.mood == .closing)
    #expect(run.names == ["march", "close"])  // no side-eye and no telling-off first

    // He asks once, and waits for the app's answer.
    run.watch(reddit, for: 5)
    #expect(run.names.filter { $0 == "close" }.count == 1)

    run.manager.closed()
    run.watch(work, for: 1)
    #expect(run.last.mood == .watching)
    #expect(run.manager.session?.closed == 1)
    #expect(run.manager.session?.tellingsOff == 1)
}

/// The user (12 Dec 2026), after the ladder was cut down: "the little effects when it's
/// marching, the suspicious effects, stuff like that. A lot of them seem to be gone." The
/// look comes back as a look only: it takes no time from the five seconds and asks nothing.
@Test func heGivesYouALookBeforeHeComesOverAndItCostsNoTime() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 25, now: run.now)

    run.watch(reddit, for: 3)
    #expect(run.last.mood == .suspicious)
    #expect(run.events.isEmpty)               // nothing to answer, nothing counted against you
    #expect(run.manager.session?.tellingsOff == 0)
    // You leave: he lets it go.
    run.watch(work, for: 1)
    #expect(run.last.mood == .watching)
    #expect(run.names == ["back"])

    // Still five seconds to the walk over, look or no look.
    var caught = Run()
    caught.manager.start(task: "Write the report", minutes: 25, now: caught.now)
    caught.watch(reddit, for: 6)
    #expect(caught.last.mood == .marching)
    #expect(caught.names == ["march"])
}

/// The user's rule: he cannot close a tab from a call or his office. Until the app says he
/// is by your window, the ladder waits at the walk over, and the count starts in full there.
@Test func heOnlyCountsDownAndClosesOnceHeIsByTheWindow() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 25, now: run.now)
    run.manager.outOfReach = true

    run.watch(reddit, for: 7)
    #expect(run.last.mood == .marching)
    // Long past the close: still not there, so nothing is counted down or closed.
    run.watch(reddit, for: 60)
    #expect(run.last.mood == .marching)
    #expect(run.last.closesIn == nil)
    #expect(!run.names.contains("close"))

    // He is by the window: the countdown starts from the top.
    run.manager.outOfReach = false
    run.watch(reddit, for: 1)
    #expect(run.last.mood == .countdown)
    #expect(run.last.closesIn == 3)
    run.watch(reddit, for: 3)
    #expect(run.last.mood == .closing)
    #expect(run.names == ["march", "close"])
}

/// However long the gap between two looks, he comes over before he counts, and the count
/// starts at three. Nothing is ever shut with no warning.
@Test func heNeverSkipsTheWarningOrTheCount() {
    var run = Run()
    run.manager.ladder = Ladder().faster(by: 10)
    run.manager.start(task: "Write the report", minutes: 60, now: run.now)
    run.watch(reddit, for: 2)
    #expect(run.last.mood == .marching)
    run.watch(reddit, for: 1)
    #expect(run.last.mood == .countdown)
    #expect(run.last.closesIn == 3)
    run.watch(reddit, for: 1)
    #expect(run.last.mood == .closing)
    #expect(run.names == ["march", "close"])
}

@Test func aQuickLookAwayDoesNotResetTheClockButStayingOnTaskDoes() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 25, now: run.now)

    run.watch(reddit, for: 4)
    #expect(run.last.mood == .suspicious)   // seen, not caught
    run.watch(work, for: 5)
    run.watch(reddit, for: 2)
    #expect(run.last.mood == .marching)     // the first 3 seconds still count

    run.watch(work, for: 21)
    #expect(run.names.last == "back")
    run.watch(reddit, for: 4)
    #expect(run.last.mood == .suspicious)   // forgiven: the clock started again, so only a look
}

@Test func fiveMoreMinutesIsRationed() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 60, now: run.now)

    run.watch(reddit, for: 7)
    #expect(run.last.mood == .marching)
    let first = run.manager.fiveMoreMinutes(now: run.now)
    #expect(first)
    run.watch(reddit, for: 290)
    #expect(run.last.mood == .watching)     // left alone for the five minutes
    run.watch(reddit, for: 20)
    #expect(run.last.mood == .closing)      // and then it starts again

    let second = run.manager.fiveMoreMinutes(now: run.now)
    let third = run.manager.fiveMoreMinutes(now: run.now)
    #expect(second)
    #expect(third == false)
}

@Test func thisIsWorkLetsItThroughUntilTheSessionEnds() {
    var run = Run()
    run.manager.start(task: "Research", minutes: 25, now: run.now)
    run.watch(reddit, for: 7)
    let letThrough = run.manager.thisIsWork()
    #expect(letThrough?.entry == "reddit.com")
    run.watch(reddit, for: 120)
    #expect(run.last.mood == .watching)
    #expect(run.names.contains("close") == false)

    run.manager.end(now: run.now)
    run.manager.start(task: "Something else", minutes: 25, now: run.now)
    run.watch(reddit, for: 6)
    #expect(run.last.mood == .marching)
}

@Test func outsideASessionHeOnlyNags() {
    var run = Run()
    run.manager.onDuty = true
    run.watch(reddit, for: 299)
    #expect(run.last.mood == .watching)
    run.watch(reddit, for: 2)
    #expect(run.last.mood == .suspicious)
    #expect(run.events == [.nag(run.last.offence!, minutes: 5)])

    run.watch(reddit, for: 600)
    #expect(run.last.mood == .suspicious)   // never further than that
    #expect(run.names == ["nag", "nag", "nag"])
}

@Test func offDutyAndNoSessionHeSeesNothing() {
    var run = Run()
    run.watch(reddit, for: 600)
    #expect(run.last.mood == .off)
    #expect(run.events.isEmpty)
}

@Test func heWaitsWhileYouAreAway() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 25, now: run.now)
    var away = reddit
    away.idle = 500
    run.watch(away, for: 300)
    #expect(run.last.mood == .watching)
    #expect(run.events.isEmpty)
}

@Test func aGuessFromATitleNeverGoesPastTellingOff() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 25, now: run.now)
    let firefox = Seen(app: "Firefox", bundleID: "org.mozilla.firefox", title: "r/all - Reddit")
    run.watch(firefox, for: 300)
    #expect(run.last.mood == .scolding)
    #expect(run.names == ["doubt", "scold"])
}

@Test func theSessionEndsOnTimeWithAReport() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 2, now: run.now)
    run.watch(reddit, for: 8)
    run.watch(work, for: 113)
    #expect(run.manager.session == nil)
    #expect(run.last.mood == .off)
    guard case .sessionOver(let report)? = run.events.last else {
        Issue.record("the session did not end with a report")
        return
    }
    #expect(report.minutes == 2)
    #expect(report.tellingsOff == 1)
    #expect(report.closed == 0)
    #expect(report.worst == "reddit.com")
}

@Test func timeAsleepDoesNotCount() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 600, now: run.now)
    run.watch(reddit, for: 2)
    run.now.addTimeInterval(3600)           // the lid was shut for an hour
    run.watch(reddit, for: 1)
    #expect(run.last.mood == .suspicious)   // 1 + 3 seconds, not an hour: a look, not caught
    #expect(run.events.isEmpty)
}

/// However long the lid was shut, opening it never shuts a tab with no warning.
@Test func afterTheLidComesUpHeStillWarnsFirst() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 600, now: run.now)
    run.watch(reddit, for: 4)
    run.now.addTimeInterval(3600)
    run.watch(reddit, for: 1)
    #expect(run.last.mood == .marching)
    #expect(run.names == ["march"])
}

/// A close that does not work is not tried again and again: he leaves it a minute.
@Test func ifHeCannotCloseItHeLeavesItAMinuteAndTriesAgain() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 25, now: run.now)
    run.watch(reddit, for: 11)
    #expect(run.last.mood == .closing)
    run.manager.couldNotClose()
    run.watch(reddit, for: 50)
    #expect(run.last.mood == .watching)
    #expect(run.names.filter { $0 == "close" }.count == 1)
    run.watch(reddit, for: 25)
    #expect(run.names.filter { $0 == "close" }.count == 2)
}

@Test func aFasterLadderKeepsTheSameWordsAndNumbers() {
    var run = Run()
    run.manager.ladder = Ladder().faster(by: 10)
    run.manager.start(task: "Write the report", minutes: 20, now: run.now)
    run.watch(reddit, for: 3)
    #expect(run.last.mood == .countdown)
    #expect(run.last.closesIn == 3)          // a third of a second left reads as 3
    run.watch(work, for: 118)
    #expect(run.manager.session == nil)      // 20 minutes passed in 120 seconds
}

// MARK: Grey areas

private let docs = Seen(app: "Safari", bundleID: "com.apple.Safari", title: "Q3 plan", url: "https://docs.example.com/d/123?token=secret#top")
private let news = Seen(app: "Safari", bundleID: "com.apple.Safari", title: "Headlines", url: "https://news.example.com/today")
private let chat = Seen(app: "Slack", bundleID: "com.tinyspeck.slackmacgap", title: "general")

@Test func heOnlyAsksClaudeWhenToldToAndOnlyOncePerThing() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 25, now: run.now)
    run.watch(news, for: 60)
    #expect(run.events.isEmpty)                      // off by default

    run.manager.asksClaude = true
    run.watch(news, for: 19)
    #expect(run.events.isEmpty)                      // a glance is not worth a question
    run.watch(news, for: 3)
    #expect(run.names == ["wonder"])
    run.watch(news, for: 120)
    #expect(run.names == ["wonder"])                 // and he does not ask twice
}

@Test func theQuestionLeavesOutWhatComesAfterTheQuestionMark() {
    var run = Run()
    run.manager.asksClaude = true
    run.manager.start(task: "Write the report", minutes: 25, now: run.now)
    run.watch(docs, for: 25)
    #expect(run.events == [.wonder(Question(key: "docs.example.com", app: "Safari", title: "Q3 plan",
                                            address: "https://docs.example.com/d/123", task: "Write the report"))])
}

@Test func whatClaudeCallsOffTaskGetsATellingOffAndNothingMore() {
    var run = Run()
    run.manager.asksClaude = true
    run.manager.start(task: "Write the report", minutes: 25, now: run.now)
    run.watch(news, for: 25)
    run.manager.judged("news.example.com", onTask: false, why: "It is a news site.")
    run.watch(news, for: 300)
    #expect(run.last.mood == .scolding)
    #expect(run.last.offence?.kind == .judged)
    #expect(run.last.offence?.why == "It is a news site.")
    #expect(run.names == ["wonder", "doubt", "scold"])

    run.manager.judged("docs.example.com", onTask: true, why: "")
    run.watch(docs, for: 300)
    #expect(run.last.mood == .watching)
}

@Test func thisIsWorkOnAGuessIsRememberedForGood() {
    var run = Run()
    run.manager.asksClaude = true
    run.manager.start(task: "Write the report", minutes: 25, now: run.now)
    run.watch(chat, for: 25)
    run.manager.judged("Slack", onTask: false, why: "Chat.")
    run.watch(chat, for: 40)
    #expect(run.last.mood == .scolding)
    let letThrough = run.manager.thisIsWork()
    #expect(letThrough?.isGuess == true)
    #expect(run.manager.alwaysFine == ["Slack"])

    run.manager.end(now: run.now)
    run.manager.start(task: "Something else", minutes: 25, now: run.now)
    run.watch(chat, for: 120)
    #expect(run.last.mood == .watching)
    #expect(run.names.filter { $0 == "wonder" }.count == 1)   // he does not even ask
}

@Test func blockItPutsAGuessOnTheBlockListAndTheLadderCarriesOn() {
    var run = Run()
    run.manager.asksClaude = true
    run.manager.start(task: "Write the report", minutes: 25, now: run.now)
    run.watch(news, for: 25)
    run.manager.judged("news.example.com", onTask: false, why: "News.")
    run.watch(news, for: 40)
    #expect(run.last.mood == .scolding)
    let blocked = run.manager.blockIt()
    #expect(blocked?.entry == "news.example.com")
    #expect(run.manager.blockList.entries.contains("news.example.com"))
    run.watch(news, for: 60)
    #expect(run.last.mood == .closing)               // now he can act on it
    #expect(run.last.offence?.kind == .site)
}

@Test func theMacsOwnFurnitureAndUnreadableBrowsersAreNeverJudged() {
    #expect(Things.key(for: Seen(app: "Finder", bundleID: "com.apple.finder")) == nil)
    #expect(Things.key(for: Seen(app: "Firefox", bundleID: "org.mozilla.firefox", title: "Anything")) == nil)
    #expect(Things.key(for: Seen(app: "Safari", bundleID: "com.apple.Safari", url: "file:///Users/me/a.html")) == nil)
    #expect(Things.key(for: docs) == "docs.example.com")
    #expect(Things.key(for: chat) == "Slack")
}

// MARK: Scrolling

/// Scrolls with a short stop now and then, the way a feed is read.
private func scrollFeed(_ run: inout Run, _ seen: Seen, seconds: Int) {
    var moving = seen
    moving.scrolling = true
    for second in 0..<seconds {
        run.watch(second % 10 < 7 ? moving : seen, for: 1)
    }
}

@Test func nonStopScrollingInASessionGetsATellingOff() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 25, now: run.now)
    scrollFeed(&run, news, seconds: 175)
    #expect(run.last.mood == .watching)
    scrollFeed(&run, news, seconds: 50)
    #expect(run.last.offence?.kind == .scrolling)
    #expect(run.manager.scrolledMinutes >= 3)
    scrollFeed(&run, news, seconds: 120)
    #expect(run.last.mood == .scolding)              // and never past that
    #expect(run.names == ["doubt", "scold"])
}

@Test func aRealPauseStartsTheScrollingAgain() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 25, now: run.now)
    scrollFeed(&run, news, seconds: 170)
    run.watch(news, for: 16)                          // reading, not scrolling
    scrollFeed(&run, news, seconds: 170)
    #expect(run.last.mood == .watching)
    #expect(run.events.isEmpty)
}

@Test func readingALongPageForWorkIsNotDoomScrolling() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 25, now: run.now)
    var moving = docs
    moving.scrolling = true
    for _ in 0..<20 {                                 // scroll a bit, read for 20 seconds
        run.watch(moving, for: 3)
        run.watch(docs, for: 20)
    }
    #expect(run.events.isEmpty)
}

@Test func outsideASessionScrollingABlockedSiteIsFlaggedEarly() {
    var run = Run()
    run.manager.onDuty = true
    scrollFeed(&run, reddit, seconds: 200)
    #expect(run.names == ["scrolling"])
    #expect(run.last.mood == .suspicious)
    scrollFeed(&run, news, seconds: 400)              // not blocked, no session: none of his business
    #expect(run.names == ["scrolling", "back"])
}

// MARK: The report card

@Test func theSessionReportNamesWhatTookTheMostTime() {
    var run = Run()
    run.manager.start(task: "Write the report", minutes: 10, now: run.now)
    run.watch(reddit, for: 40)
    let first = run.manager.fiveMoreMinutes(now: run.now)
    #expect(first)
    run.watch(work, for: 10)
    let report = run.manager.end(now: run.now)
    #expect(report?.worst == "reddit.com")
    #expect(report?.snoozes == 1)
    #expect(report?.tellingsOff == 1)
}

@Test func theReportCardGradesTheDay() {
    #expect(ReportCard([]).grade == "–")
    let clean = Report(task: "A", minutes: 50, offTaskMinutes: 1, tellingsOff: 0, closed: 0)
    #expect(ReportCard([clean]).grade == "A")
    let wobbly = Report(task: "B", minutes: 50, offTaskMinutes: 8, tellingsOff: 3, closed: 1, worst: "reddit.com")
    let card = ReportCard([clean, wobbly])
    #expect(card.minutes == 100)
    #expect(card.worst == "reddit.com")
    #expect(card.grade == "B")
    let bad = Report(task: "C", minutes: 30, offTaskMinutes: 20, tellingsOff: 6, closed: 4, worst: "youtube.com")
    #expect(ReportCard([bad]).grade == "F")
    #expect(ReportCard([bad]).review.contains("youtube.com"))
}

@Test func everyLineHasAVersionForEveryPick() {
    let offence = Offence(entry: "reddit.com", name: "reddit.com", kind: .site, app: "Safari", bundleID: "com.apple.Safari", url: nil)
    for pick in 0..<6 {
        #expect(!Lines.scold(offence, task: "T", pick: pick).isEmpty)
        #expect(!Lines.caught(offence, pick: pick).isEmpty)
        #expect(!Lines.started(task: "T", minutes: 25, pick: pick).isEmpty)
        #expect(!Lines.backOnTask(pick: pick).isEmpty)
    }
}

@Test func theDayBookComesBackFromItsFileAsItWent() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Pacific/Auckland")!
    let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 9))!
    let lateMonday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 23, minute: 50))!
    let tuesday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 0, minute: 10))!

    var book = DayBook()
    book.add(Report(task: "Write the report", minutes: 25, offTaskMinutes: 3, tellingsOff: 1, closed: 0, snoozes: 1, excuses: 0, worst: "reddit.com"), on: monday, calendar: calendar)
    book.add(Report(task: "Slides", minutes: 45, offTaskMinutes: 0, tellingsOff: 0, closed: 0), on: lateMonday, calendar: calendar)
    book.add(Report(task: "Mail", minutes: 15, offTaskMinutes: 0, tellingsOff: 0, closed: 0), on: tuesday, calendar: calendar)
    #expect(DayBook.key(for: monday, calendar: calendar) == "2026-12-07")
    #expect(book.reports(on: monday, calendar: calendar).count == 2)
    #expect(book.reports(on: tuesday, calendar: calendar).map(\.task) == ["Mail"])

    let data = try #require(book.data)
    let back = try #require(DayBook(data: data))
    #expect(back == book)
    #expect(back.reports(on: monday, calendar: calendar).first?.worst == "reddit.com")

    // What it holds: the task, counts and one name. Nothing else.
    let text = try #require(String(data: data, encoding: .utf8))
    #expect(!text.contains("http"))

    var forgetful = back
    forgetful.forget(monday, calendar: calendar)
    #expect(forgetful.reports(on: monday, calendar: calendar).isEmpty)
    #expect(forgetful.reports(on: tuesday, calendar: calendar).count == 1)

    #expect(DayBook(data: Data("not a day book".utf8)) == nil)
}

@Test func theDayBookKeepsFourteenDays() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Pacific/Auckland")!
    let first = calendar.date(from: DateComponents(year: 2026, month: 11, day: 20, hour: 10))!
    var book = DayBook()
    for day in 0..<20 {
        let date = calendar.date(byAdding: .day, value: day, to: first)!
        book.add(Report(task: "Day \(day)", minutes: 25, offTaskMinutes: 0, tellingsOff: 0, closed: 0), on: date, calendar: calendar)
    }
    #expect(book.days.count == DayBook.keptDays)
    #expect(book.reports(on: first, calendar: calendar).isEmpty)
    let last = calendar.date(byAdding: .day, value: 19, to: first)!
    #expect(book.reports(on: last, calendar: calendar).map(\.task) == ["Day 19"])
}

/// The user (12 Dec 2026): "Even the writing style, it's very overly too much. It's just:
/// say straight to the point." What he says when he catches you, counts and closes fits
/// on one short line.
@Test func whatHeSaysWhenHeCatchesYouIsAFewWords() {
    let offence = Offence(entry: "reddit.com", name: "reddit.com", kind: .site, app: "Safari", bundleID: "com.apple.Safari", url: nil)
    for pick in 0..<6 {
        let caught = Lines.caught(offence, pick: pick)
        #expect(caught.contains("reddit.com"))
        #expect(caught.split(separator: " ").count <= 4)
        #expect(!caught.contains("?"))                    // he does not ask, he tells
        #expect(Lines.backToTheOffice(pick: pick).split(separator: " ").count <= 4)
        #expect(Lines.youClicked(pick: pick).split(separator: " ").count <= 3)
    }
    #expect(Lines.countdown(offence, seconds: 3) == "3")
}
