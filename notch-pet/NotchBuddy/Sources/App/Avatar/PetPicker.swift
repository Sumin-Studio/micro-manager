import AppKit
import AvatarKit
import UniformTypeIdentifiers

/// Your own pet: a 3D model file picked on the settings page. The user (12 Dec 2026):
/// "you should be able to configure the settings for uploading your own model, your GLB".
///
/// The file is copied into the app's own folder, so the pet stays when the file you
/// picked is moved, and nothing is ever written next to your file. A model with no clip
/// list of its own plays the built-in cat's clips on its own bones (`SceneAvatar.read`).
@MainActor
enum PetPicker {
    /// The pet in use, by its file's name. nil for the cat built into the app.
    static var picked: String? {
        guard let path = UserDefaults.standard.string(forKey: SceneAvatar.modelPathKey), !path.isEmpty,
              FileManager.default.fileExists(atPath: path) else { return nil }
        return URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
    }

    /// Back to the cat built into the app. Your copy of the other model is kept.
    static func useCat() {
        UserDefaults.standard.set("", forKey: SceneAvatar.modelPathKey)
        show()
    }

    /// Asks for a model file and, if it can be read, makes it the pet. `done` gets nil, or
    /// what went wrong in a few words. Nothing changes if you cancel.
    static func upload(done: @escaping @MainActor (String?) -> Void) {
        let panel = NSOpenPanel()
        // A GLB is read by AvatarKit itself: SceneKit cannot open one.
        panel.allowedContentTypes = ["glb", "usdz"].compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Pick a 3D model: a .glb or .usdz file."
        panel.prompt = "Use as my pet"
        // The island floats over every window: the file picker goes over the island.
        if let island = NSApp.windows.first(where: { $0 is IslandPanel }) {
            panel.level = NSWindow.Level(rawValue: island.level.rawValue + 1)
        }
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            MainActor.assumeIsolated {
                guard response == .OK, let file = panel.url else { return }
                done(use(file))
            }
        }
    }

    /// Copies the model in, reads it as the app will, and shows it. Returns nil, or what
    /// went wrong.
    static func use(_ file: URL) -> String? {
        guard let taken = take(file, into: folder) else { return "Can't read that file." }
        AvatarSettingsView.faceFront(taken.copy)
        UserDefaults.standard.set(taken.copy.path, forKey: SceneAvatar.modelPathKey)
        show()
        return nil
    }

    /// Copies the model into a folder and reads the copy as the app will. nil if it
    /// cannot be copied or read, and then the copy is gone again: only the app's own
    /// copy, your file is where it was.
    static func take(_ file: URL, into folder: URL) -> (copy: URL, model: AvatarModel)? {
        guard let copy = copyIn(file, to: folder) else { return nil }
        do {
            return (copy, try SceneAvatar.read(copy))
        } catch {
            FileHandle.standardOutput.write(Data("avatar: a picked model could not be read (\(error.localizedDescription))\n".utf8))
            try? FileManager.default.removeItem(at: copy)
            return nil
        }
    }

    /// For makers, with nothing on screen and nothing saved: `MicroManager -petTry
    /// /a/model.glb -petFolder /a/folder` takes the model as "Upload your own" would,
    /// into that folder, says in the log what it got, and quits.
    static func tryOutThenQuit(_ file: String, in folder: String) {
        if let taken = take(URL(fileURLWithPath: file), into: URL(fileURLWithPath: folder, isDirectory: true)) {
            let borrowed = taken.model.borrowed.map { " Borrowing from \($0.from). \($0.match.summary)" } ?? ""
            print("pet: read \(taken.copy.lastPathComponent). \(taken.model.coverage.summary)\(borrowed)")
        } else {
            print("pet: could not take that model")
        }
        exit(0)
    }

    /// Where the app keeps the models you picked.
    static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("NotchBuddy", isDirectory: true).appendingPathComponent("Pets", isDirectory: true)
    }

    /// A copy of the model in the app's folder, under a name nothing there has, with its
    /// clip list and tuning if it came with them. Nothing is written over.
    private static func copyIn(_ file: URL, to folder: URL) -> URL? {
        let files = FileManager.default
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            let name = file.deletingPathExtension().lastPathComponent, kind = file.pathExtension
            var copy = folder.appendingPathComponent(name).appendingPathExtension(kind)
            var count = 2
            while files.fileExists(atPath: copy.path) {
                copy = folder.appendingPathComponent("\(name)-\(count)").appendingPathExtension(kind)
                count += 1
            }
            try files.copyItem(at: file, to: copy)
            for (from, to) in [(ClipSheet.url(beside: file), ClipSheet.url(beside: copy)),
                               (Tuning.url(beside: file), Tuning.url(beside: copy))]
            where files.fileExists(atPath: from.path) && !files.fileExists(atPath: to.path) {
                try? files.copyItem(at: from, to: to)
            }
            return copy
        } catch {
            return nil
        }
    }

    /// Every copy of him reads the model again, in 3D.
    private static func show() {
        AvatarRegistry.shared.kind = .scene
    }
}
