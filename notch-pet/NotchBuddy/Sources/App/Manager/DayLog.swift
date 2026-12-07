import Foundation
import ManagerKit

/// The only thing the manager ever writes down: how each focus session went, by day.
/// What is in it, and how long it is kept, is `DayBook` in ManagerKit. This is only the file.
///
/// The file is Application Support/NotchBuddy/manager-days.json.
/// A practice run keeps it in memory and never touches that file.
@MainActor
final class DayLog {
    static let shared = DayLog()
    private init() {}

    private var book = DayBook()
    private var saves = false

    private static var file: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("NotchBuddy", isDirectory: true).appendingPathComponent("manager-days.json")
    }

    func load(saving: Bool) {
        saves = saving
        guard saving, let data = try? Data(contentsOf: Self.file), let saved = DayBook(data: data) else { return }
        book = saved
    }

    var today: [Report] { book.reports(on: Date()) }

    func add(_ report: Report) {
        book.add(report, on: Date())
        save()
    }

    func forgetToday() {
        book.forget(Date())
        save()
    }

    private func save() {
        guard saves, let data = book.data else { return }
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Self.file, options: .atomic)
    }
}
