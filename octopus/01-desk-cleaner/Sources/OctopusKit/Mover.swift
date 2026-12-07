import Foundation

/// Moves Desktop items the way a plan says, and can put them back.
///
/// The safety rules live here and nowhere else:
/// - It only moves. "Delete" means the Trash.
/// - It never writes over a file. A name clash gets a new name ("photo 2.png").
/// - Only things sitting directly on the Desktop can be moved.
/// - Every move is written to the log as it happens, so undo always works.
public struct Mover: Sendable {
    public let desktop: URL
    public let logFile: URL
    /// Files may only go into folders under these.
    public let allowedRoots: [URL]

    public static var defaultLogFile: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return support.appendingPathComponent("Octopus/moves.jsonl")
    }

    public init(desktop: URL? = nil, logFile: URL? = nil, allowedRoots: [URL]? = nil) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        self.desktop = (desktop ?? DesktopList.desktop).standardizedFileURL
        self.logFile = logFile ?? Self.defaultLogFile
        self.allowedRoots = (allowedRoots ?? [home, URL(fileURLWithPath: "/Volumes")]).map(\.standardizedFileURL)
    }

    // MARK: The log

    /// One line in the log.
    public struct Entry: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable {
            case start   // a tidy began (note holds the instruction)
            case move    // a file went to a folder
            case trash   // a file went to the Trash
            case folder  // a folder was made for the tidy
            case undone  // the whole tidy was put back
        }
        public var batch: String
        public var kind: Kind
        /// Where it was.
        public var from: String?
        /// Where it is now.
        public var to: String?
        public var time: Date
        public var note: String?
    }

    public func readLog() -> [Entry] {
        guard let text = try? String(contentsOf: logFile, encoding: .utf8) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return text.split(separator: "\n").compactMap { try? decoder.decode(Entry.self, from: Data($0.utf8)) }
    }

    private func log(_ entry: Entry) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: logFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !fm.fileExists(atPath: logFile.path) { fm.createFile(atPath: logFile.path, contents: nil) }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var line = try encoder.encode(entry)
        line.append(0x0A)
        let handle = try FileHandle(forWritingTo: logFile)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: line)
        try handle.synchronize()
    }

    // MARK: Do it

    public struct Skipped: Error, Equatable, Sendable {
        public var file: String
        public var why: String

        public init(file: String, why: String) {
            self.file = file
            self.why = why
        }
    }

    public struct Report: Equatable, Sendable {
        /// What really happened, in order.
        public var moved: [Entry] = []
        public var skipped: [Skipped] = []

        public init() {}
    }

    private struct Skip: Error { let why: String }

    /// One tidy in progress. Moves are handed to it one at a time, so the show
    /// can walk to each file before it moves.
    public struct Job: Sendable {
        let mover: Mover
        let batch: String

        /// Move one item. A move that is not safe is skipped, not forced.
        public func carryOut(_ move: Move) -> Result<Entry, Skipped> {
            do {
                return .success(try mover.carryOut(move, batch: batch))
            } catch let skip as Skip {
                return .failure(Skipped(file: move.file, why: skip.why))
            } catch {
                return .failure(Skipped(file: move.file, why: error.localizedDescription))
            }
        }
    }

    /// Start a tidy. Nil if the log cannot be written: then nothing may move at all.
    public func begin(instruction: String) -> Job? {
        let batch = UUID().uuidString
        do {
            try log(Entry(batch: batch, kind: .start, time: Date(), note: instruction))
            return Job(mover: self, batch: batch)
        } catch {
            return nil
        }
    }

    /// Carry out all the moves in one go, without the show.
    public func carryOut(_ moves: [Move], instruction: String) -> Report {
        var report = Report()
        guard let job = begin(instruction: instruction) else {
            report.skipped = moves.map { Skipped(file: $0.file, why: "the move log could not be written") }
            return report
        }
        for move in moves {
            switch job.carryOut(move) {
            case .success(let entry): report.moved.append(entry)
            case .failure(let skipped): report.skipped.append(skipped)
            }
        }
        return report
    }

    fileprivate func carryOut(_ move: Move, batch: String) throws -> Entry {
        let fm = FileManager.default
        let asked = move.file

        // Only a plain name of something sitting on the Desktop.
        guard !asked.isEmpty, !asked.contains("/"), asked != ".", asked != "..", !asked.hasPrefix(".") else {
            throw Skip(why: "not a plain Desktop item")
        }
        guard let source = find(asked) else { throw Skip(why: "not on the Desktop") }
        let name = source.lastPathComponent

        // The Trash.
        let wanted = move.to.trimmingCharacters(in: .whitespaces)
        if wanted.caseInsensitiveCompare("Trash") == .orderedSame || wanted.hasSuffix("/.Trash") {
            var landed: NSURL?
            try fm.trashItem(at: source, resultingItemURL: &landed)
            let entry = Entry(batch: batch, kind: .trash, from: source.path, to: landed?.path, time: Date())
            do { try log(entry) } catch {
                if let landed = landed as URL? { try? fm.moveItem(at: landed, to: source) }
                throw Skip(why: "the move log could not be written")
            }
            return entry
        }

        // A folder.
        guard wanted.hasPrefix("/") || wanted.hasPrefix("~") else {
            throw Skip(why: "\"\(wanted)\" is not a full folder path")
        }
        let folder = URL(fileURLWithPath: (wanted as NSString).expandingTildeInPath).standardizedFileURL
        guard allowedRoots.contains(where: { Self.isInside(folder, $0) }) else {
            throw Skip(why: "\(folder.path) is not a place files may go")
        }
        guard folder != desktop else { throw Skip(why: "already on the Desktop") }
        guard !Self.isInside(folder, source.standardizedFileURL) else {
            throw Skip(why: "a folder cannot go inside itself")
        }

        // Make the folder if it is not there yet, and log each one made.
        var isDirectory: ObjCBool = false
        if fm.fileExists(atPath: folder.path, isDirectory: &isDirectory) {
            guard isDirectory.boolValue else { throw Skip(why: "\(folder.lastPathComponent) is a file, not a folder") }
        } else {
            var missing: [URL] = []
            var walk = folder
            while !fm.fileExists(atPath: walk.path), walk.path != "/" {
                missing.insert(walk, at: 0)
                walk = walk.deletingLastPathComponent()
            }
            for made in missing {
                try fm.createDirectory(at: made, withIntermediateDirectories: false)
                try log(Entry(batch: batch, kind: .folder, to: made.path, time: Date()))
            }
        }

        // Never write over anything.
        let target = Self.freeSpot(for: name, in: folder)
        try fm.moveItem(at: source, to: target)
        let entry = Entry(batch: batch, kind: .move, from: source.path, to: target.path, time: Date())
        do { try log(entry) } catch {
            try? fm.moveItem(at: target, to: source)
            throw Skip(why: "the move log could not be written")
        }
        return entry
    }

    // MARK: Put it back

    public struct UndoReport: Equatable, Sendable {
        public var restored = 0
        /// Plain sentences about anything that could not go back.
        public var problems: [String] = []
        /// False when there was no tidy left to undo.
        public var found = true
    }

    /// The newest tidy that has not been put back yet.
    public func lastTidy() -> (batch: String, count: Int, instruction: String?)? {
        let entries = readLog()
        let undone = Set(entries.filter { $0.kind == .undone }.map(\.batch))
        guard let last = entries.last(where: { ($0.kind == .move || $0.kind == .trash) && !undone.contains($0.batch) })
        else { return nil }
        let mine = entries.filter { $0.batch == last.batch }
        return (
            last.batch,
            mine.filter { $0.kind == .move || $0.kind == .trash }.count,
            mine.first { $0.kind == .start }?.note
        )
    }

    /// Put the newest tidy back where it was. Call again to go one tidy further back.
    public func undoLast() -> UndoReport {
        var report = UndoReport()
        guard let tidy = lastTidy() else {
            report.found = false
            return report
        }
        let fm = FileManager.default
        // Newest first, so files leave a folder before the folder is removed.
        for entry in readLog().filter({ $0.batch == tidy.batch }).reversed() {
            switch entry.kind {
            case .move, .trash:
                guard let from = entry.from else { continue }
                let original = URL(fileURLWithPath: from)
                let name = original.lastPathComponent
                guard let to = entry.to, fm.fileExists(atPath: to) else {
                    report.problems.append(entry.kind == .trash
                        ? "\(name) is in the Trash. Put it back from there."
                        : "\(name) is no longer where I left it.")
                    continue
                }
                // If something new took its old spot, it comes back under a free name.
                let target = Self.freeSpot(for: name, in: original.deletingLastPathComponent())
                do {
                    try fm.moveItem(at: URL(fileURLWithPath: to), to: target)
                    report.restored += 1
                } catch {
                    report.problems.append(entry.kind == .trash
                        ? "\(name) is in the Trash. Put it back from there."
                        : "\(name) could not go back: \(error.localizedDescription)")
                }
            case .folder:
                // rmdir only removes a folder that is empty. It cannot take files with it.
                if let made = entry.to { rmdir(made) }
            case .start, .undone:
                break
            }
        }
        try? log(Entry(batch: tidy.batch, kind: .undone, time: Date()))
        return report
    }

    // MARK: Helpers

    /// The Desktop item with this name. If the exact name is not there, accept
    /// one that only differs in how spaces or accents are written. Screenshot
    /// names hold an unusual space before "pm" that is easy to lose on the way.
    public func find(_ name: String) -> URL? {
        let fm = FileManager.default
        let exact = desktop.appendingPathComponent(name)
        if fm.fileExists(atPath: exact.path) || (try? fm.destinationOfSymbolicLink(atPath: exact.path)) != nil {
            return exact
        }
        let wanted = Self.looseName(name)
        let close = ((try? fm.contentsOfDirectory(atPath: desktop.path)) ?? [])
            .filter { !$0.hasPrefix(".") && Self.looseName($0) == wanted }
        return close.count == 1 ? desktop.appendingPathComponent(close[0]) : nil
    }

    /// A name with every kind of space turned into a plain one and accents in one form.
    public static func looseName(_ text: String) -> String {
        String(text.precomposedStringWithCanonicalMapping.map { $0.isWhitespace ? " " : $0 })
    }

    /// True if `url` is `root` or somewhere under it.
    static func isInside(_ url: URL, _ root: URL) -> Bool {
        let path = url.standardizedFileURL.pathComponents
        let base = root.standardizedFileURL.pathComponents
        return path.count >= base.count && Array(path.prefix(base.count)) == base
    }

    /// A path in `folder` that nothing uses yet: "a.png", then "a 2.png", "a 3.png".
    static func freeSpot(for name: String, in folder: URL) -> URL {
        let fm = FileManager.default
        var candidate = folder.appendingPathComponent(name)
        let ext = (name as NSString).pathExtension
        let stem = (name as NSString).deletingPathExtension
        var number = 2
        while fm.fileExists(atPath: candidate.path) || (try? fm.destinationOfSymbolicLink(atPath: candidate.path)) != nil {
            candidate = folder.appendingPathComponent(ext.isEmpty ? "\(stem) \(number)" : "\(stem) \(number).\(ext)")
            number += 1
        }
        return candidate
    }
}
