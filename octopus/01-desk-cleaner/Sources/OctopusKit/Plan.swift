import Foundation

/// One step of a tidy: this Desktop item goes to that folder.
public struct Move: Codable, Equatable, Sendable {
    /// Name of an item that sits directly on the Desktop.
    public var file: String
    /// Full path of the folder it goes into, or "Trash".
    public var to: String

    public init(file: String, to: String) {
        self.file = file
        self.to = to
    }
}

/// What Claude hands back. Claude only plans. The app does the moving.
public struct Plan: Codable, Equatable, Sendable {
    public var moves: [Move]
    /// Set when the instruction is not clear enough to act on.
    public var question: String?
    /// True when the instruction means "put it back".
    public var undo: Bool?
    /// A short note for the user when there is nothing to move.
    public var say: String?

    public init(moves: [Move] = [], question: String? = nil, undo: Bool? = nil, say: String? = nil) {
        self.moves = moves
        self.question = question
        self.undo = undo
        self.say = say
    }

    /// The shape Claude must answer in.
    public static let schema = """
    {"type":"object","properties":{\
    "moves":{"type":"array","items":{"type":"object","properties":{\
    "file":{"type":"string","description":"Exact name of an item on the Desktop"},\
    "to":{"type":"string","description":"Full path of the folder it goes into, or the word Trash"}},\
    "required":["file","to"]}},\
    "question":{"type":"string","description":"One short question, only if the instruction cannot be acted on"},\
    "undo":{"type":"boolean","description":"True only if the user wants the last tidy put back"},\
    "say":{"type":"string","description":"One short line for the user when nothing moves"}},\
    "required":["moves"]}
    """
}

/// One thing on the Desktop, as Claude sees it.
public struct DesktopItem: Equatable, Sendable {
    public var name: String
    public var isFolder: Bool
    public var modified: Date?
    public var bytes: Int?
}

public enum DesktopList {
    public static var desktop: URL {
        let fm = FileManager.default
        return fm.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
    }

    /// Everything that sits directly on the Desktop. Hidden files are left out.
    public static func items(in desktop: URL = DesktopList.desktop) throws -> [DesktopItem] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .contentModificationDateKey, .fileSizeKey]
        let urls = try FileManager.default.contentsOfDirectory(
            at: desktop, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
        )
        return urls.map { url in
            let values = try? url.resourceValues(forKeys: Set(keys))
            // An app or other bundle looks like one file in Finder, so treat it as one.
            let folder = (values?.isDirectory ?? false) && !(values?.isPackage ?? false)
            return DesktopItem(
                name: url.lastPathComponent,
                isFolder: folder,
                modified: values?.contentModificationDate,
                bytes: folder ? nil : values?.fileSize
            )
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The list as plain lines of text for Claude.
    public static func describe(_ items: [DesktopItem]) -> String {
        let day = DateFormatter()
        day.dateFormat = "yyyy-MM-dd HH:mm"
        let size = ByteCountFormatter()
        size.countStyle = .file
        return items.map { item in
            var line = "- \"\(item.name)\" | \(item.isFolder ? "folder" : "file")"
            if let modified = item.modified { line += " | changed \(day.string(from: modified))" }
            if let bytes = item.bytes { line += " | \(size.string(fromByteCount: Int64(bytes)))" }
            return line
        }
        .joined(separator: "\n")
    }
}
