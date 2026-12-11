import Foundation

/// Something on the block list that is in front right now.
public struct Offence: Equatable, Sendable {
    public enum Kind: String, Sendable {
        /// A tab whose address he read. He can close it.
        case site
        /// An app. He can put it away (hide it), never quit it.
        case app
        /// A guess from a window title, because the browser would not show him the address.
        /// He can tell you off for it, and nothing more.
        case title
        /// Not on the block list. Claude said it does not fit the task. Telling off only.
        case judged
        /// Not on the block list. Non-stop scrolling on one site. Telling off only.
        case scrolling
    }

    /// The line of the block list that matched.
    public var entry: String
    /// What to call it out loud: "reddit.com", "Messages".
    public var name: String
    public var kind: Kind
    public var app: String
    public var bundleID: String
    /// The tab's address, for `site`.
    public var url: String?
    /// Claude's reason, for `judged`.
    public var why: String?

    public init(entry: String, name: String, kind: Kind, app: String, bundleID: String, url: String? = nil, why: String? = nil) {
        self.entry = entry
        self.name = name
        self.kind = kind
        self.app = app
        self.bundleID = bundleID
        self.url = url
        self.why = why
    }

    /// True if there is something he can do about it beyond telling you off.
    public var canAct: Bool { kind == .site || kind == .app }
    /// True if it is his own guess and not your block list. You can correct a guess
    /// for good: "This is work" or "Block it".
    public var isGuess: Bool { kind == .judged || kind == .scrolling }
}

/// The sites and apps that count as off task. A line with a dot in it is a site
/// ("reddit.com", "linkedin.com/feed"). Anything else is an app's name ("Messages").
public struct BlockList: Equatable, Sendable {
    public var entries: [String]

    /// What he starts with: the usual feeds.
    public static let starter = [
        "youtube.com", "reddit.com", "x.com", "twitter.com", "instagram.com",
        "tiktok.com", "facebook.com", "netflix.com", "twitch.tv",
    ]

    public init(_ entries: [String] = BlockList.starter) {
        self.entries = entries
    }

    /// Clean up a line the user typed: "https://www.Reddit.com/r/all/" becomes "reddit.com/r/all".
    /// App names keep their capitals. nil if nothing is left.
    public static func tidy(_ raw: String) -> String? {
        var line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return nil }
        guard isSite(line) else { return line }
        line = line.lowercased()
        if let scheme = line.range(of: "://") { line = String(line[scheme.upperBound...]) }
        if line.hasPrefix("www.") { line = String(line.dropFirst(4)) }
        if let cut = line.firstIndex(where: { $0 == "?" || $0 == "#" }) { line = String(line[..<cut]) }
        while line.hasSuffix("/") { line.removeLast() }
        return line.isEmpty ? nil : line
    }

    static func isSite(_ entry: String) -> Bool {
        entry.contains(".") && !entry.contains(where: \.isWhitespace)
    }

    /// The first line of the list that what is in front breaks. `allowing` are lines the
    /// user has said are work for now.
    public func offence(in seen: Seen, allowing allowed: Set<String> = []) -> Offence? {
        let place = seen.url.flatMap(Self.place(of:))
        let browser = Browser.with(bundleID: seen.bundleID)
        let titleWords = Set((seen.title ?? "").lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))

        for entry in entries where !allowed.contains(entry) {
            // An app, by its name or its bundle id.
            let lowered = entry.lowercased()
            if lowered == seen.app.lowercased() || (!seen.bundleID.isEmpty && lowered == seen.bundleID.lowercased()) {
                return Offence(entry: entry, name: seen.app, kind: .app, app: seen.app, bundleID: seen.bundleID, url: nil)
            }
            guard Self.isSite(entry) else { continue }
            let (host, path) = Self.split(entry)

            // A site, by the address of the tab in front.
            if let place {
                let sameHost = place.host == host || place.host.hasSuffix("." + host)
                let underPath = path.isEmpty || place.path == path || place.path.hasPrefix(path + "/")
                if sameHost && underPath {
                    return Offence(entry: entry, name: entry, kind: .site, app: seen.app, bundleID: seen.bundleID, url: seen.url)
                }
                continue
            }

            // No address: in a browser, guess from the title. Short names ("x") match too much to try.
            if browser != nil, seen.url == nil, let brand = host.split(separator: ".").first.map(String.init),
               brand.count >= 4, titleWords.contains(brand) {
                return Offence(entry: entry, name: entry, kind: .title, app: seen.app, bundleID: seen.bundleID, url: nil)
            }
        }
        return nil
    }

    /// "linkedin.com/feed" is the host "linkedin.com" and the path "/feed".
    static func split(_ entry: String) -> (host: String, path: String) {
        guard let slash = entry.firstIndex(of: "/") else { return (entry.lowercased(), "") }
        return (String(entry[..<slash]).lowercased(), String(entry[slash...]))
    }

    /// The host and path of a web address. nil for anything that is not a web page.
    static func place(of url: String) -> (host: String, path: String)? {
        guard let parts = URLComponents(string: url),
              let scheme = parts.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = parts.host?.lowercased(), !host.isEmpty else { return nil }
        if host.hasPrefix("www.") { host = String(host.dropFirst(4)) }
        var path = parts.path
        while path.count > 1 && path.hasSuffix("/") { path.removeLast() }
        return (host, path)
    }
}
