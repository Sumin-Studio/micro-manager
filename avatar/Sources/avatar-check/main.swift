import AppKit
import AvatarKit
import SceneKit

// Looks at a model the way the app will, without the app.
//
//   swift run avatar-check /path/to/avatar.usdz              which clips it has
//   swift run avatar-check /path/to/avatar.usdz /a/folder    and a picture of every clip
//   swift run avatar-check /someone/elses.usdz /a/folder --borrow /path/to/ours.usdz
//                                                            the same, for a model with no clip
//                                                            list: it plays ours on its own bones

@MainActor
func run() -> Int32 {
    var arguments = Array(CommandLine.arguments.dropFirst())
    var lender: URL?
    if let flag = arguments.firstIndex(of: "--borrow"), flag + 1 < arguments.count {
        lender = URL(fileURLWithPath: arguments[flag + 1])
        arguments.removeSubrange(flag...(flag + 1))
    }
    guard let path = arguments.first else {
        print("Give it a model: avatar-check /path/to/avatar.usdz [/folder/for/pictures] [--borrow /path/to/ours.usdz]")
        return 2
    }
    let model: AvatarModel
    // The numbers the app would use for this model: its lights, how far its eyes turn.
    let tuning = Tuning.read(beside: URL(fileURLWithPath: path))
    do {
        model = try AvatarModel(contentsOf: URL(fileURLWithPath: path), exact: true, borrowing: lender)
    } catch {
        print(error.localizedDescription)
        return 1
    }

    if let sheet = model.sheet {
        print("Clip list: \(sheet.clips.count) clips at \(sheet.fps) frames a second, from \(sheet.source ?? "?"), exported \(sheet.exported ?? "?")")
    }
    for row in model.coverage.rows {
        let mark: String
        switch row.status {
        case .found: mark = "yes             "
        case .standIn(let other): mark = "plays \(other)".padding(toLength: 16, withPad: " ", startingAt: 0)
        case .missing: mark = "no              "
        }
        print("  \(row.name.padding(toLength: 11, withPad: " ", startingAt: 0)) \(mark)  \(row.loops ? "loop" : "once")  \(row.playsFor)")
    }
    print(model.coverage.summary)
    print(model.hasEyes ? "Eyes: found, they will follow the pointer." : "Eyes: not found.")
    if tuning.smoke {
        let tip = tuning.rig.smokeFrom ?? "cig_tip"
        let clips = tuning.smokeClips.joined(separator: ", ")
        if !model.hasSmoke {
            print("Smoke: on in the tuning, but the model has no bone called \(tip), so none will show.")
        } else if tuning.smokeRate > 0 {
            print("Smoke: on, from \(tip), rising in \(clips)\(tuning.smokePuff > 0 ? ", and his breath out at each puff" : "").")
        } else {
            print(tuning.smokePuff > 0 ? "Smoke: only his breath out at each puff, in \(clips)." : "Smoke: on, but smokeRate and smokePuff are both 0, so none will show.")
        }
    }
    if let borrowed = model.borrowed {
        print("Borrowing its clips from \(borrowed.from). \(borrowed.match.summary)")
        for part in Part.allCases {
            if let bone = borrowed.bones[part] { print("  \(part.rawValue.padding(toLength: 11, withPad: " ", startingAt: 0)) \(bone)") }
        }
        if borrowed.inOnePiece { print(borrowed.noBones ? "It has no bones, so it moves in one piece." : "No bone for his hips, so the whole of him moves in one piece.") }
    }
    for note in model.notes { print("Note: \(note)") }

    guard arguments.count > 1 else { return 0 }
    let folder = URL(fileURLWithPath: arguments[1])
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

    let size = CGSize(width: 240, height: 240)

    /// A fresh copy of the model for every strip, so one clip can never leak into the next.
    func shots(_ pose: (AvatarModel, SCNRenderer, Int) -> Void) -> [NSImage] {
        guard let copy = try? AvatarModel(contentsOf: model.url, exact: true, borrowing: lender) else { return [] }
        let stage = Stage()
        stage.light(tuning)
        stage.scene.rootNode.addChildNode(copy.node)
        stage.frame(viewSize: size)
        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = stage.scene
        renderer.pointOfView = stage.camera
        return (0..<4).map { step in
            pose(copy, renderer, step)
            return renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
        }
    }

    // Four moments of every clip, side by side. Then the eyes, turned each way.
    var strips: [(String, [NSImage])] = []
    for name in model.clipNames.sorted() {
        guard let length = model.length(of: name) else { continue }
        let once = ClipList.oneShots.contains(name)
        strips.append((once ? "\(name) (once, over idle)" : name, shots { copy, renderer, step in
            if step == 0 {
                if once { copy.play("idle"); copy.playOnce(name) } else { copy.play(name) }
            }
            // A one-shot is caught in its middle, where it does the most.
            renderer.sceneTime = once ? length * Double(step + 1) / 5 : length * Double(step) / 4
        }))
    }
    let across = Float(tuning.lookAcross * .pi / 180), up = Float(tuning.lookUp * .pi / 180)
    let turns: [(Float, Float)] = [(-across, 0), (across, 0), (0, -up), (0, up)]
    strips.append(("eyes: to his right, to his left, up, down", shots { copy, _, step in
        copy.look(yaw: turns[step].0, pitch: turns[step].1)
    }))

    let label: CGFloat = 22
    let sheet = NSImage(size: CGSize(width: size.width * 4, height: (size.height + label) * CGFloat(strips.count)))
    sheet.lockFocus()
    NSColor(white: 0.12, alpha: 1).setFill()
    NSRect(origin: .zero, size: sheet.size).fill()
    for (row, strip) in strips.enumerated() {
        let top = sheet.size.height - CGFloat(row) * (size.height + label)
        (strip.0 as NSString).draw(at: CGPoint(x: 8, y: top - label + 4),
                                   withAttributes: [.foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: 13)])
        for (column, shot) in strip.1.enumerated() {
            shot.draw(in: NSRect(x: CGFloat(column) * size.width, y: top - label - size.height, width: size.width, height: size.height))
        }
    }
    sheet.unlockFocus()
    let file = folder.appendingPathComponent("clips.png")
    if let tiff = sheet.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
       let png = bitmap.representation(using: .png, properties: [:]) {
        try? png.write(to: file)
        print("Pictures: \(file.path)")
    }
    return 0
}

exit(MainActor.assumeIsolated { run() })
