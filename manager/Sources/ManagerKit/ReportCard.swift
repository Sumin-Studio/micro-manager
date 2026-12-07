import Foundation

/// The day's sessions added up, with a grade and a few words from him.
public struct ReportCard: Equatable, Sendable {
    /// "A" to "F". "–" when there was nothing to grade.
    public var grade: String
    public var sessions: Int
    public var minutes: Int
    public var offTaskMinutes: Int
    public var tellingsOff: Int
    public var closed: Int
    public var snoozes: Int
    public var excuses: Int
    /// What took the most off-task time across the day.
    public var worst: String?
    public var review: String

    public init(_ reports: [Report]) {
        sessions = reports.count
        minutes = reports.reduce(0) { $0 + $1.minutes }
        offTaskMinutes = reports.reduce(0) { $0 + $1.offTaskMinutes }
        tellingsOff = reports.reduce(0) { $0 + $1.tellingsOff }
        closed = reports.reduce(0) { $0 + $1.closed }
        snoozes = reports.reduce(0) { $0 + $1.snoozes }
        excuses = reports.reduce(0) { $0 + $1.excuses }

        // The thing named worst most often, by off-task minutes of the sessions that named it.
        var blame: [String: Int] = [:]
        for report in reports { if let name = report.worst { blame[name, default: 0] += max(1, report.offTaskMinutes) } }
        worst = blame.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }?.key

        guard minutes > 0 else {
            grade = "–"
            review = Lines.review(grade: "–", card: nil)
            return
        }
        // Mostly the share of time on task. Each close and each telling-off costs a little more.
        let onTask = 1 - Double(min(offTaskMinutes, minutes)) / Double(minutes)
        let score = onTask * 100 - Double(closed) * 4 - Double(tellingsOff) * 1.5 - Double(snoozes)
        switch score {
        case 90...:   grade = "A"
        case 80..<90: grade = "B"
        case 68..<80: grade = "C"
        case 55..<68: grade = "D"
        default:      grade = "F"
        }
        review = ""
        review = Lines.review(grade: grade, card: self)
    }
}
