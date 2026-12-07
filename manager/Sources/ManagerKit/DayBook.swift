import Foundation

/// How each focus session went, by day. The app keeps one of these in a file.
///
/// For a session that is its task, a few counts, and the name of the one thing that took
/// the most off-task time. No window titles and no addresses.
public struct DayBook: Equatable, Sendable {
    public static let keptDays = 14

    /// Sessions by day, "2026-12-07".
    public private(set) var days: [String: [Report]] = [:]

    public init() {}

    /// From what the file holds. Nil when that cannot be read.
    public init?(data: Data) {
        guard let saved = try? JSONDecoder().decode([String: [Report]].self, from: data) else { return nil }
        days = saved
    }

    /// What goes in the file.
    public var data: Data? { try? JSONEncoder().encode(days) }

    /// "2026-12-07", in the Mac's own time zone.
    public static func key(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    public func reports(on date: Date, calendar: Calendar = .current) -> [Report] {
        days[Self.key(for: date, calendar: calendar)] ?? []
    }

    /// Adds a session to its day and lets go of days older than the last fourteen with sessions.
    public mutating func add(_ report: Report, on date: Date, calendar: Calendar = .current) {
        days[Self.key(for: date, calendar: calendar), default: []].append(report)
        let kept = Set(days.keys.sorted().suffix(Self.keptDays))
        days = days.filter { kept.contains($0.key) }
    }

    public mutating func forget(_ date: Date, calendar: Calendar = .current) {
        days[Self.key(for: date, calendar: calendar)] = nil
    }
}
