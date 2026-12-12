import AvatarKit
import Foundation

/// Notices when the model file, or the clip list next to it, has been written again, so
/// a fresh export from Blender shows up without anyone picking the file a second time.
/// A tuning file edited by hand is taken up too, without reading the model again.
@MainActor
final class ModelWatch {
    private var timer: Timer?
    /// When the two files were last changed, as of the last time the model was read.
    private var seen: [Date?] = []
    private var settling: [Date?]?
    /// The rig as of the last time the model was read. A change to it needs the model read again.
    private var rig = Rig()
    private let changed: () -> Void

    init(changed: @escaping () -> Void) {
        self.changed = changed
        seen = Self.stamps()
        rig = Self.rigNow()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.check() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// The model has just been read (again): what is on disk now is what is showing.
    func caughtUp() {
        seen = Self.stamps()
        settling = nil
        rig = Self.rigNow()
    }

    private static func rigNow() -> Rig {
        SceneAvatar.modelURL().map { SceneAvatar.tuning(for: $0).rig } ?? Rig()
    }

    private static func stamps() -> [Date?] {
        guard let model = SceneAvatar.modelURL() else { return [] }
        return [model, ClipSheet.url(beside: model), SceneAvatar.tuningURL(for: model)].map {
            (try? FileManager.default.attributesOfItem(atPath: $0.path))?[.modificationDate] as? Date
        }
    }

    private func check() {
        guard AvatarRegistry.shared.kind == .scene else { return }
        let now = Self.stamps()
        guard now != seen else { settling = nil; return }
        // Blender writes the model, then the list. Wait for a look with nothing new in it,
        // so half an export is never read.
        if settling == now {
            // Only the numbers changed: no need to read the whole model again. Unless the
            // rig did: which bones and which clips are whose is read as the model is.
            if now.count == 3, seen.count == 3, Array(now.prefix(2)) == Array(seen.prefix(2)),
               let model = SceneAvatar.modelURL(), SceneAvatar.tuning(for: model).rig == rig {
                AvatarRegistry.shared.tuned(SceneAvatar.tuning(for: model))
            } else {
                changed()
            }
        } else {
            settling = now
        }
    }
}

/// What the Avatar page says about the model in use.
@MainActor
struct ModelReport {
    var file: String
    /// "octopus.blend, 7 Dec 2026 at 20:14, Blender 5.1.1"
    var from: String?
    var coverage: Coverage?
    var notes: [String] = []
    /// Set for a model with no clip list of its own: it plays the built-in clips on its
    /// own bones. One or two sentences on how its bones were matched.
    var borrowing: String?
    /// Why it could not be read. Then the sphere is showing.
    var problem: String?

    /// Nil when no model is picked and none is built in.
    static func read() -> ModelReport? {
        guard let url = SceneAvatar.modelURL() else { return nil }
        var report = ModelReport(file: url.lastPathComponent)
        do {
            let model = try SceneAvatar.read(url)
            report.coverage = model.coverage
            report.notes = model.notes
            if let borrowed = model.borrowed {
                var words = "No clip list came with it, so he plays the built-in animations on its own bones. "
                if borrowed.noBones {
                    words += "It has no bones, so he moves in one piece."
                } else {
                    words += borrowed.match.summary
                    if borrowed.inOnePiece { words += " With no bone for his hips, the whole of him moves in one piece." }
                }
                report.borrowing = words
            }
            if let sheet = model.sheet {
                var parts: [String] = []
                if let source = sheet.source { parts.append(source) }
                if let exported = sheet.exported { parts.append(when(exported)) }
                if let blender = sheet.blender { parts.append("Blender \(blender)") }
                if !parts.isEmpty { report.from = parts.joined(separator: ", ") }
            }
        } catch {
            report.problem = error.localizedDescription
        }
        return report
    }

    /// The export's time, the way a person would write it.
    private static func when(_ stamp: String) -> String {
        guard let date = ISO8601DateFormatter().date(from: stamp) else { return stamp }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}
