import Foundation

/// Every animation the character can be asked to play (30 of them). The same list is in
/// notch-pet/docs/AVATAR.md, for whoever animates him.
public enum ClipList {
    public struct Entry: Equatable, Sendable {
        public var name: String
        /// A loop runs for as long as the state lasts. The others play once, on top of the loop.
        public var loops: Bool
        /// When it plays, in plain words.
        public var playsFor: String
        /// What plays when the model has no clip of this name. Nil: nothing.
        public var standIn: String?
    }

    public static let all: [Entry] = [
        Entry(name: "idle", loops: true, playsFor: "Nothing is going on", standIn: nil),
        Entry(name: "sleep", loops: true, playsFor: "Asleep after a while with nothing to do", standIn: "idle"),
        Entry(name: "work", loops: true, playsFor: "An agent is working or searching", standIn: "idle"),
        Entry(name: "think", loops: true, playsFor: "Thinking, or planning a tidy", standIn: "idle"),
        Entry(name: "alert", loops: true, playsFor: "Something needs your answer", standIn: "idle"),
        Entry(name: "error", loops: true, playsFor: "Something went wrong", standIn: "idle"),
        Entry(name: "celebrate", loops: true, playsFor: "A job is done", standIn: "idle"),
        Entry(name: "dizzy", loops: true, playsFor: "Slapped three times", standIn: "idle"),
        Entry(name: "walk", loops: true, playsFor: "Walking across the desk", standIn: "work"),
        Entry(name: "carry", loops: true, playsFor: "Carrying a file to its folder", standIn: "walk"),
        Entry(name: "watch", loops: true, playsFor: "A focus session is on and all is well", standIn: "idle"),
        Entry(name: "suspicious", loops: true, playsFor: "You have drifted, not yet told off", standIn: "watch"),
        Entry(name: "scold", loops: true, playsFor: "Telling you off", standIn: "alert"),
        Entry(name: "march", loops: true, playsFor: "Walking over to the window", standIn: "walk"),
        Entry(name: "close", loops: true, playsFor: "Shutting the tab", standIn: "alert"),
        Entry(name: "stroll", loops: true, playsFor: "Walking the floor in a calm session", standIn: "walk"),
        Entry(name: "wait", loops: true, playsFor: "Arms crossed by your window after a close, until you are back on task", standIn: "suspicious"),
        Entry(name: "gulp", loops: false, playsFor: "A file is dropped on him", standIn: nil),
        Entry(name: "blink", loops: false, playsFor: "Now and then, and when his state changes", standIn: nil),
        Entry(name: "greet", loops: false, playsFor: "The app starts", standIn: nil),
        Entry(name: "happy", loops: false, playsFor: "Pleased, proud or fond", standIn: nil),
        Entry(name: "surprised", loops: false, playsFor: "Surprised", standIn: nil),
        Entry(name: "annoyed", loops: false, playsFor: "Poked or slapped", standIn: nil),
        Entry(name: "listening", loops: false, playsFor: "He starts listening to you", standIn: nil),
        Entry(name: "box", loops: false, playsFor: "Turning into the box that swallows a file", standIn: nil),
        Entry(name: "notice", loops: false, playsFor: "The moment he catches you drifting", standIn: nil),
        Entry(name: "emerge", loops: false, playsFor: "Dropping out of the notch onto the desk (hit on the landing)", standIn: nil),
        Entry(name: "retreat", loops: false, playsFor: "Springing back up into the notch (hit on the take-off)", standIn: nil),
        Entry(name: "point", loops: false, playsFor: "“I'm watching you”, at the start of a session (hit on the point)", standIn: nil),
        Entry(name: "present", loops: false, playsFor: "Holding up the report card at the end of a session (hit when it is up)", standIn: nil),
    ]

    public static let names: [String] = all.map(\.name)
    public static let oneShots: Set<String> = Set(all.filter { !$0.loops }.map(\.name))

    public static func entry(_ name: String) -> Entry? { all.first { $0.name == name } }

    /// The clip that plays when `name` is asked for and the model has `available`.
    /// Follows the stand-ins: carry, then walk, then work, then idle. Nil when nothing fits.
    public static func resolve(_ name: String, in available: Set<String>) -> String? {
        var next: String? = name
        var seen: Set<String> = []
        while let current = next, !seen.contains(current) {
            if available.contains(current) { return current }
            seen.insert(current)
            next = entry(current)?.standIn
        }
        return nil
    }
}

/// How much of the list a model covers, for the Avatar page.
public struct Coverage: Equatable, Sendable {
    public enum Status: Equatable, Sendable {
        case found
        /// The model has no such clip. This one plays in its place.
        case standIn(String)
        /// The model has no such clip and nothing to play in its place.
        case missing
    }

    public struct Row: Equatable, Sendable, Identifiable {
        public var name: String
        public var loops: Bool
        public var playsFor: String
        public var status: Status
        public var id: String { name }
    }

    public var rows: [Row]
    /// Clips in the model that the app never asks for: a spelling slip, most likely.
    public var unknown: [String]

    public init(available: Set<String>) {
        rows = ClipList.all.map { entry in
            let status: Status
            if available.contains(entry.name) {
                status = .found
            } else if let other = ClipList.resolve(entry.name, in: available) {
                status = .standIn(other)
            } else {
                status = .missing
            }
            return Row(name: entry.name, loops: entry.loops, playsFor: entry.playsFor, status: status)
        }
        unknown = available.subtracting(ClipList.names).sorted()
    }

    public var found: Int { rows.filter { $0.status == .found }.count }
    public var wanted: Int { rows.count }

    /// "5 of 30 clips. Missing: ..." in one line.
    public var summary: String {
        let missing = rows.filter { $0.status != .found }.map(\.name)
        var words = "\(found) of \(wanted) clips."
        if !missing.isEmpty { words += " Not there yet: " + missing.joined(separator: ", ") + "." }
        if !unknown.isEmpty { words += " Not on the list: " + unknown.joined(separator: ", ") + "." }
        return words
    }
}
