import Foundation

/// One clip's numbers, as the script that made the rig lists them.
struct ClipNumbers: Decodable, Equatable, Identifiable, Sendable {
    struct Row: Decodable, Equatable, Identifiable, Sendable {
        var key: String
        /// What the number is for, from the script's own comments.
        var note: String
        // One number: what it is now, what the script has, and the range to drag it in.
        var value: Double?
        var plain: Double?
        var low: Double?
        var high: Double?
        var whole: Bool?
        // Or a few numbers together, like the frames of a clip that plays once.
        var values: [Double]?
        var plains: [Double]?
        /// Or something that is not a number, which stays in the script.
        var fixed: String?
        var id: String { key }
    }

    var name: String
    var loops: Bool
    var about: String
    var numbers: [Row]
    var id: String { name }
}

/// Where a model's Blender file and its scripts are, so that the numbers that shape a
/// clip can be changed from the Studio page and the clip made again.
///
/// The export script writes `<name>.usdz` into a folder called `export` next to
/// `<name>.blend`. So for a model picked from such a folder, the Blender file is one
/// folder up, with `make_<name>.py` (the script that made the rig and holds the numbers)
/// and `export_avatar.py` beside it. See docs/AVATAR.md.
struct AnimationBench: Equatable, Sendable {
    let name: String
    let blender: URL
    let blend: URL
    let script: URL
    let exporter: URL
    let exportFolder: URL

    static let blenderKey = "blenderPath"
    static let usualBlender = "/Applications/Blender.app/Contents/MacOS/Blender"

    /// The numbers that differ from the script's, kept next to the Blender file.
    var numbersFile: URL { blend.deletingPathExtension().appendingPathExtension("numbers.json") }

    enum Problem: Error, LocalizedError {
        case builtIn
        case notAnExport(String)
        case missing(String)
        case noBlender(String)
        case couldNotStart(String)
        case failed(String)
        case unreadable

        var errorDescription: String? {
            switch self {
            case .builtIn:
                return "This is the model built into the app, which has no Blender file with it. To change the numbers, pick avatar/blender/export/octopus.usdz from the project folder on the Avatar page."
            case .notAnExport(let file):
                return "\(file) is not in a folder called export next to its Blender file, so the Blender file cannot be found."
            case .missing(let file):
                return "\(file) is not there. It should be next to the Blender file, one folder up from the model."
            case .noBlender(let path):
                return "Blender was not found at \(path)."
            case .couldNotStart(let why):
                return "Blender could not be started. \(why)"
            case .failed(let said):
                return "Blender stopped with an error. \(said)"
            case .unreadable:
                return "The list of numbers that came back from Blender could not be read."
            }
        }
    }

    /// The bench for a model, or why it has none.
    static func find(for model: URL) -> Result<AnimationBench, Problem> {
        if model.path.hasPrefix(Bundle.main.bundlePath) { return .failure(.builtIn) }
        let folder = model.deletingLastPathComponent()
        guard folder.lastPathComponent == "export" else { return .failure(.notAnExport(model.lastPathComponent)) }
        let home = folder.deletingLastPathComponent()
        let name = model.deletingPathExtension().lastPathComponent
        let blend = home.appendingPathComponent(name + ".blend")
        let script = home.appendingPathComponent("make_" + name + ".py")
        let exporter = home.appendingPathComponent("export_avatar.py")
        for file in [blend, script, exporter] where !FileManager.default.fileExists(atPath: file.path) {
            return .failure(.missing(file.lastPathComponent))
        }
        let path = UserDefaults.standard.string(forKey: blenderKey) ?? usualBlender
        guard FileManager.default.isExecutableFile(atPath: path) else { return .failure(.noBlender(path)) }
        return .success(AnimationBench(name: name, blender: URL(fileURLWithPath: path), blend: blend,
                                       script: script, exporter: exporter, exportFolder: folder))
    }

    /// Every number of every clip, with what the numbers file has laid over the script's.
    func read() async throws -> [ClipNumbers] {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("micromanager-numbers-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: out) }
        _ = try await Self.run(blender, ["-b", "--factory-startup", "--python-exit-code", "1", "-P", script.path,
                                         "--", "--numbers", out.path, blend.path])
        struct Sheet: Decodable { var clips: [ClipNumbers] }
        guard let data = try? Data(contentsOf: out),
              let sheet = try? JSONDecoder().decode(Sheet.self, from: data) else { throw Problem.unreadable }
        return sheet.clips
    }

    /// Writes one clip's numbers into the numbers file. Only the ones that differ from
    /// the script's are kept: with none, the clip leaves the file.
    func keep(_ changed: [String: Any], for clip: String) throws {
        var all = (try? JSONSerialization.jsonObject(with: Data(contentsOf: numbersFile))) as? [String: Any] ?? [:]
        all[clip] = changed.isEmpty ? nil : changed
        if all.isEmpty {
            try? FileManager.default.removeItem(at: numbersFile)
        } else {
            let data = try JSONSerialization.data(withJSONObject: all, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: numbersFile, options: .atomic)
        }
    }

    /// Has Blender make one clip again from its numbers, and exports the model. Returns
    /// what the script said about numbers it would not take, if anything.
    func remake(_ clip: String) async throws -> [String] {
        let made = try await Self.run(blender, ["-b", blend.path, "--python-exit-code", "1", "-P", script.path,
                                                "--", "--actions", clip])
        _ = try await Self.run(blender, ["-b", blend.path, "--python-exit-code", "1", "-P", exporter.path,
                                         "--", exportFolder.path, name])
        return made.split(separator: "\n").map(String.init).filter { $0.contains("left alone") }
            .map { $0.replacingOccurrences(of: "OCTOPUS left alone: ", with: "") }
    }

    private final class Running: @unchecked Sendable {
        let process = Process()
    }

    /// Runs a tool to the end and hands back what it printed. Stopped after two minutes.
    private static func run(_ tool: URL, _ arguments: [String]) async throws -> String {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<String, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let running = Running()
                let pipe = Pipe()
                running.process.executableURL = tool
                running.process.arguments = arguments
                running.process.standardOutput = pipe
                running.process.standardError = pipe
                do {
                    try running.process.run()
                } catch {
                    done.resume(throwing: Problem.couldNotStart(error.localizedDescription))
                    return
                }
                let stop = DispatchWorkItem { if running.process.isRunning { running.process.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + 120, execute: stop)
                let said = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                running.process.waitUntilExit()
                stop.cancel()
                if running.process.terminationStatus == 0 {
                    done.resume(returning: said)
                } else {
                    // The last lines are the ones that say what went wrong.
                    let lines = said.split(separator: "\n").map(String.init)
                        .filter { !$0.hasPrefix("Blender ") && !$0.isEmpty && $0 != "Blender quit" }
                    done.resume(throwing: Problem.failed(lines.suffix(3).joined(separator: " ")))
                }
            }
        }
    }
}

/// The Studio page's hold on the numbers: what was read, what has been changed and not
/// made yet, and what Blender said the last time.
@MainActor
final class AnimationNumbers: ObservableObject {
    static let shared = AnimationNumbers()

    enum Edit: Equatable {
        case number(Double)
        case list([Double])
    }

    @Published private(set) var clips: [ClipNumbers] = []
    /// Why there is nothing to change, when there is not.
    @Published private(set) var problem: String?
    /// Changed on the page, not made in Blender yet. By clip, then by the number's name.
    @Published private(set) var changed: [String: [String: Edit]] = [:]
    /// What is going on now: "Reading…", "Making walk again…". Nil when nothing is.
    @Published private(set) var busy: String?
    /// What came of the last thing asked for.
    @Published private(set) var said: String?

    private(set) var bench: AnimationBench?
    private var readFor: URL?

    /// Looks for the Blender file of the model in use. Nothing is run.
    func look(for model: URL?) {
        guard model != readFor else { return }
        readFor = model
        clips = []
        changed = [:]
        said = nil
        guard let model else { bench = nil; problem = nil; return }
        switch AnimationBench.find(for: model) {
        case .success(let found): bench = found; problem = nil
        case .failure(let why): bench = nil; problem = why.localizedDescription
        }
    }

    /// Asks Blender for the numbers.
    func read() async {
        guard let bench, busy == nil else { return }
        busy = "Reading the numbers from Blender…"
        defer { busy = nil }
        do {
            clips = try await bench.read()
            problem = nil
        } catch {
            said = error.localizedDescription
        }
    }

    func numbers(of clip: String) -> ClipNumbers? { clips.first { $0.name == clip } }

    func number(_ row: ClipNumbers.Row, of clip: String) -> Double {
        if case .number(let value)? = changed[clip]?[row.key] { return value }
        return row.value ?? 0
    }

    func list(_ row: ClipNumbers.Row, of clip: String) -> [Double] {
        if case .list(let values)? = changed[clip]?[row.key] { return values }
        return row.values ?? []
    }

    /// True when the page has something for this clip that Blender has not made yet.
    func waits(_ clip: String) -> Bool { !(changed[clip] ?? [:]).isEmpty }

    func set(_ value: Double, for row: ClipNumbers.Row, of clip: String) {
        var held = min(max(value, row.low ?? value), row.high ?? value)
        if row.whole == true { held = held.rounded() } else { held = (held * 1000).rounded() / 1000 }
        change(clip, row.key, abs(held - (row.value ?? 0)) < 0.0005 ? nil : .number(held))
    }

    /// A few numbers typed with commas between them. False when they cannot be read, or
    /// there are not as many as there were.
    @discardableResult
    func set(list text: String, for row: ClipNumbers.Row, of clip: String) -> Bool {
        let parts = text.split(whereSeparator: { $0 == "," || $0 == " " }).map { Double($0) }
        guard !parts.isEmpty, parts.count == (row.values ?? []).count, !parts.contains(nil) else { return false }
        let values = parts.compactMap { $0 }.map { row.whole == true ? $0.rounded() : $0 }
        change(clip, row.key, values == (row.values ?? []) ? nil : .list(values))
        return true
    }

    /// Puts every number of the clip back to what the script has. Still to be made.
    func backToTheScript(_ clip: String) {
        for row in numbers(of: clip)?.numbers ?? [] {
            if let plain = row.plain { change(clip, row.key, plain == row.value ? nil : .number(plain)) }
            if let plains = row.plains { change(clip, row.key, plains == row.values ? nil : .list(plains)) }
        }
    }

    private func change(_ clip: String, _ key: String, _ edit: Edit?) {
        var mine = changed[clip] ?? [:]
        mine[key] = edit
        changed[clip] = mine.isEmpty ? nil : mine
    }

    /// Writes the clip's numbers to the file, has Blender make the clip again and export
    /// the model, and has every copy of him read it.
    func make(_ clip: String) async {
        guard let bench, busy == nil, let sheet = numbers(of: clip) else { return }
        busy = "Making \(clip) again in Blender…"
        defer { busy = nil }
        // What goes in the file: every number of this clip that is not the script's own.
        var differs: [String: Any] = [:]
        for row in sheet.numbers {
            if let plain = row.plain {
                let now = number(row, of: clip)
                if abs(now - plain) > 0.0005 { differs[row.key] = row.whole == true ? Int(now) as Any : now as Any }
            } else if let plains = row.plains {
                let now = list(row, of: clip)
                if now != plains { differs[row.key] = row.whole == true ? now.map { Int($0) } as Any : now as Any }
            }
        }
        let started = Date()
        do {
            try bench.keep(differs, for: clip)
            let refused = try await bench.remake(clip)
            changed[clip] = nil
            clips = (try? await bench.read()) ?? clips
            AvatarRegistry.shared.reload()
            let took = String(format: "%.0f", max(1, Date().timeIntervalSince(started)))
            said = refused.isEmpty ? "\(clip) was made again and exported, in \(took) s."
                                   : "\(clip) was made again, but not with everything: " + refused.joined(separator: "; ") + "."
        } catch {
            said = error.localizedDescription
        }
    }
}
