import AppKit
import OctopusKit

/// Everything macOS has to allow, asked in one go when the app starts, so
/// nothing pops up in the middle of a tidy. macOS only shows a prompt the
/// first time. Anything already answered passes silently.
@MainActor
enum Permissions {
    static func askAll() async {
        // 1. Microphone and speech, for voice.
        if Listen.notAskedYet { _ = await Listen.ask() }

        // 2. Folders. Just looking inside one makes macOS ask about it:
        //    the Desktop, Documents, Downloads, and any plugged-in drive.
        let fm = FileManager.default
        var folders = [DesktopList.desktop]
        folders += fm.urls(for: .documentDirectory, in: .userDomainMask)
        folders += fm.urls(for: .downloadsDirectory, in: .userDomainMask)
        folders += (fm.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? [])
            .filter { $0.path.hasPrefix("/Volumes/") }
        await Task.detached {
            for folder in folders {
                _ = try? FileManager.default.contentsOfDirectory(atPath: folder.path)
            }
        }.value

        // 3. Finder, to learn where the Desktop icons sit.
        _ = DesktopIcons.positions()

        // 4. Accessibility, to see exactly where the Trash is. This one opens
        //    System Settings, so only bring it up once. It stays in the right-click menu.
        let asked = "askedForAccessibility"
        if !Dock.canSeeTrash, !UserDefaults.standard.bool(forKey: asked) {
            UserDefaults.standard.set(true, forKey: asked)
            Dock.askToSeeTrash()
        }
    }
}
