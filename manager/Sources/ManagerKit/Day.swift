import Foundation

/// The day he keeps. It is set on a call: when the app is first opened, and at the start
/// of each day after that. The user's words: "you set up today's working hours and today's
/// banned websites. It will remember the banned websites from the past. Really, that's it."
///
/// The banned sites are the block list, which is saved from day to day. This is the rest:
/// the hours.
public struct DayPlan: Equatable, Sendable, Codable {
    /// The day it was made for, as "2026-12-12".
    public var day: String
    public var starts: Date
    public var ends: Date

    /// A new day starts at four in the morning, so working past midnight is still today.
    public static let newDayAt = 4

    public init(starts: Date, ends: Date, calendar: Calendar = .current) {
        day = Self.day(of: starts, calendar: calendar)
        self.starts = starts
        self.ends = ends
    }

    /// The day a moment belongs to.
    public static func day(of date: Date, calendar: Calendar = .current) -> String {
        let shifted = date.addingTimeInterval(-TimeInterval(newDayAt) * 3600)
        let parts = calendar.dateComponents([.year, .month, .day], from: shifted)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// When the day a moment belongs to runs out: the next four in the morning.
    public static func endOfDay(for date: Date, calendar: Calendar = .current) -> Date {
        calendar.nextDate(after: date, matching: DateComponents(hour: newDayAt, minute: 0, second: 0),
                          matchingPolicy: .nextTime) ?? date.addingTimeInterval(12 * 3600)
    }

    public func isToday(_ now: Date, calendar: Calendar = .current) -> Bool {
        day == Self.day(of: now, calendar: calendar)
    }

    /// He is watching: its hours are not over. Hours set late at night can run past four
    /// in the morning, and they still count.
    public func isOn(at now: Date) -> Bool {
        now < ends
    }

    /// You quit for the day ("I quit"): its hours end now. It is still today's plan, so he
    /// does not ring to set the day up again until tomorrow.
    public mutating func stop(at now: Date) {
        ends = min(ends, now)
    }

    /// There is no plan for today, so he rings to make one. Never while the last plan's
    /// hours are still running.
    public static func isOwed(_ plan: DayPlan?, now: Date, calendar: Calendar = .current) -> Bool {
        guard let plan else { return true }
        return !plan.isToday(now, calendar: calendar) && !plan.isOn(at: now)
    }
}

/// One answer to "how long are we working today".
public struct Hours: Equatable, Sendable {
    /// As it is on the answer: "Until 5 pm".
    public var title: String
    /// As he says it back: "until 5 pm".
    public var words: String
    public var ends: Date

    /// Three answers, by the time it is now. In the working day they are five, six and
    /// "Just an hour". Later on they are the next two whole hours and "Just an hour".
    public static func choices(now: Date, calendar: Calendar = .current) -> [Hours] {
        // Five and six only count while they are still in this day (before four in the morning).
        let last = DayPlan.endOfDay(for: now, calendar: calendar)
        var ends: [Date] = []
        for hour in [17, 18] {
            if let at = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now),
               at.timeIntervalSince(now) >= 30 * 60, at < last { ends.append(at) }
        }
        if ends.count < 2 {
            // Late in the day: the next whole hours that are half an hour off at the least.
            ends = []
            var at = calendar.nextDate(after: now, matching: DateComponents(minute: 0, second: 0),
                                       matchingPolicy: .nextTime) ?? now.addingTimeInterval(3600)
            while ends.count < 2 {
                if at.timeIntervalSince(now) >= 30 * 60 { ends.append(at) }
                at = at.addingTimeInterval(3600)
            }
        }
        var made = ends.map { Hours(title: "Until " + clock($0, calendar: calendar),
                                    words: "until " + clock($0, calendar: calendar), ends: $0) }
        made.append(Hours(title: "Just an hour", words: "for an hour", ends: now.addingTimeInterval(3600)))
        return made
    }

    /// A time as he says it: "5 pm", "5:30 pm", "noon", "midnight".
    public static func clock(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0, minute = parts.minute ?? 0
        if minute == 0, hour == 0 { return "midnight" }
        if minute == 0, hour == 12 { return "noon" }
        let twelve = hour % 12 == 0 ? 12 : hour % 12
        let half = hour < 12 ? "am" : "pm"
        return minute == 0 ? "\(twelve) \(half)" : String(format: "%d:%02d %@", twelve, minute, half)
    }
}

/// A kind of thing that pulls people away from work. When you say you want to pick, he
/// asks about each in turn: banning it puts its lines on the block list, allowing it
/// takes them off.
public enum SiteKind: String, CaseIterable, Sendable {
    case social, video, news, shopping, games, chat

    public var title: String {
        switch self {
        case .social:   return "Social media"
        case .video:    return "Video and streaming"
        case .news:     return "News"
        case .shopping: return "Shopping"
        case .games:    return "Games"
        case .chat:     return "Chat apps"
        }
    }

    /// A few of them by name, so the question is clear.
    public var suchAs: String {
        switch self {
        case .social:   return "Reddit, X, Instagram, TikTok"
        case .video:    return "YouTube, Netflix, Twitch"
        case .news:     return "Hacker News, BBC, the Guardian"
        case .shopping: return "Amazon, eBay, Etsy"
        case .games:    return "Steam, chess, Roblox"
        case .chat:     return "Messages, Discord, WhatsApp"
        }
    }

    /// Its lines, as the block list keeps them. Social media and video together are the
    /// list a new user starts with.
    public var entries: [String] {
        switch self {
        case .social:   return ["reddit.com", "x.com", "twitter.com", "instagram.com", "tiktok.com", "facebook.com"]
        case .video:    return ["youtube.com", "netflix.com", "twitch.tv"]
        case .news:     return ["news.ycombinator.com", "bbc.com", "cnn.com", "nytimes.com", "theguardian.com"]
        case .shopping: return ["amazon.com", "ebay.com", "etsy.com"]
        case .games:    return ["Steam", "store.steampowered.com", "chess.com", "roblox.com"]
        case .chat:     return ["Messages", "Discord", "discord.com", "WhatsApp", "web.whatsapp.com", "Telegram"]
        }
    }
}

/// The setup call. He rings, asks how long you are working today and what to keep you
/// off, and you answer by picking from the list under the chat.
///
/// It keeps the questions, what you have picked so far, and what he says next. It changes
/// no setting: the last turn hands back what you picked (`Outcome`), and the app saves it.
/// Hang up before that and nothing changes.
public struct DaySetup: Equatable, Sendable {
    public enum Step: Sendable {
        /// How long are we working today.
        case hours
        /// Keep the banned sites as they are, or pick.
        case sites
        /// Picking: one kind of site at a time.
        case kinds
        /// macOS has to let him see windows and tabs. Only asked when it has not.
        case access
        case done
    }

    /// What he says next, and what you can answer, in order.
    public struct Turn: Equatable, Sendable {
        public var lines: [String] = []
        public var choices: [String] = []
        /// What to save. Only on the last turn: the call is over then.
        public var outcome: Outcome?
    }

    public struct Outcome: Equatable, Sendable {
        public var ends: Date
        /// How he says the end: "until 5 pm".
        public var until: String
        public var sites: [String]
        /// You said he may ask macOS to let him see. The app shows the prompts.
        public var askMacOS: Bool
    }

    public private(set) var step = Step.hours
    public private(set) var sites: [String]
    public private(set) var kind: SiteKind?

    private let hours: [Hours]
    private let firstTime: Bool
    private let needsAccess: Bool
    private let hour: Int
    private var picked: Hours?
    private var askMacOS = false

    /// `sites` is the block list as it stands. `firstTime` is somebody who has never set
    /// him up. `needsAccess` is whether macOS still has to let him see windows or tabs.
    public init(sites: [String], now: Date, firstTime: Bool = false, needsAccess: Bool = false,
                calendar: Calendar = .current) {
        self.sites = sites
        self.firstTime = firstTime
        self.needsAccess = needsAccess
        hours = Hours.choices(now: now, calendar: calendar)
        hour = calendar.component(.hour, from: now)
    }

    /// How the call starts: hello, and the first question.
    public func opening() -> Turn {
        Turn(lines: [Lines.setupHello(firstTime: firstTime, hour: hour), Lines.setupAskHours],
             choices: hours.map(\.title))
    }

    /// The question he is on, asked again: for a call that was cut off and picked up again.
    public func asking() -> Turn {
        switch step {
        case .hours:  return Turn(lines: [Lines.setupAskHours], choices: hours.map(\.title))
        case .sites:  return Turn(lines: [Lines.setupAskSites(sites, firstTime: firstTime)], choices: siteChoices)
        case .kinds:  return Turn(lines: [Lines.setupAskKind(kind ?? .social)], choices: Self.kindChoices)
        case .access: return Turn(lines: [Lines.setupAskAccess], choices: Self.accessChoices)
        case .done:   return Turn()
        }
    }

    static let kindChoices = ["Ban it", "Allow it"]
    static let accessChoices = ["Allow it", "Not now"]
    private var siteChoices: [String] {
        sites.isEmpty ? ["Let me pick", "Nothing today"] : ["Keep these", "Let me pick"]
    }

    /// You picked the answer at `place` in the list he gave. One that is not there is
    /// asked again.
    public mutating func choose(_ place: Int) -> Turn {
        switch step {
        case .hours:
            guard hours.indices.contains(place) else { return asking() }
            picked = hours[place]
            step = .sites
            return Turn(lines: [Lines.setupHours(hours[place]), Lines.setupAskSites(sites, firstTime: firstTime)],
                        choices: siteChoices)

        case .sites:
            guard siteChoices.indices.contains(place) else { return asking() }
            if siteChoices[place] == "Let me pick" {
                step = .kinds
                kind = SiteKind.allCases[0]
                return Turn(lines: [Lines.setupPicking, Lines.setupAskKind(SiteKind.allCases[0])], choices: Self.kindChoices)
            }
            return afterSites(Lines.setupKept(sites.count))

        case .kinds:
            guard let asked = kind, Self.kindChoices.indices.contains(place) else { return asking() }
            if place == 0 {
                for entry in asked.entries where !sites.contains(where: { $0.lowercased() == entry.lowercased() }) {
                    sites.append(entry)
                }
            } else {
                let off = Set(asked.entries.map { $0.lowercased() })
                sites.removeAll { off.contains($0.lowercased()) }
            }
            if let at = SiteKind.allCases.firstIndex(of: asked), at + 1 < SiteKind.allCases.count {
                let next = SiteKind.allCases[at + 1]
                kind = next
                return Turn(lines: [Lines.setupKind(asked, banned: place == 0), Lines.setupAskKind(next)], choices: Self.kindChoices)
            }
            kind = nil
            return afterSites(Lines.setupKind(asked, banned: place == 0) + " " + Lines.setupPicked(sites.count))

        case .access:
            guard Self.accessChoices.indices.contains(place) else { return asking() }
            askMacOS = place == 0
            return finish([Lines.setupAccess(askMacOS)])

        case .done:
            return Turn()
        }
    }

    private mutating func afterSites(_ line: String) -> Turn {
        guard needsAccess else { return finish([line]) }
        step = .access
        return Turn(lines: [line, Lines.setupAskAccess], choices: Self.accessChoices)
    }

    private mutating func finish(_ lines: [String]) -> Turn {
        step = .done
        let chosen = picked ?? hours[0]
        return Turn(lines: lines + [Lines.setupDone(chosen)],
                    outcome: Outcome(ends: chosen.ends, until: chosen.words, sites: sites, askMacOS: askMacOS))
    }
}
