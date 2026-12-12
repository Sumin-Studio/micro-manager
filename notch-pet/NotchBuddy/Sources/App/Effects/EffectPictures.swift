import AppKit
import AvatarKit
import SceneKit
import SwiftUI

/// For makers: every effect drawn round the real cat, at the size he is on the desk,
/// into PNGs, with nothing on screen. `MicroManager -effectPictures /a/folder` runs it
/// and quits. The user wants to see the words with the pet, not with a dot, and how
/// near him they sit is the thing to check: "It should be a lot closer to the actual
/// model itself ... They're almost like little micro reactions" (12 Dec 2026).
///
/// Three sheets: `effects-low.png` (he is low on the screen, by the Dock, so the words
/// go over him), `effects-high.png` (he is high, by a tab, so they go under him) and
/// `effects-notch.png` (a dot the size he is in the notch). The effects are the plain
/// ones, as a new user has them. `-effectPicturesScale 6` tries another size.
@MainActor
enum EffectPictures {
    /// One cell of a sheet, in points. He is 144 points tall in it, as on the desk.
    private static let cell = CGSize(width: 440, height: 380)
    private static let half: CGFloat = 72

    static func drawThenQuit(in folder: String) {
        let dir = URL(fileURLWithPath: folder)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let asked = UserDefaults.standard.double(forKey: "effectPicturesScale")
        let scale = asked > 0 ? asked : EffectBook.plainScale
        let cat = picture(of: "idle")
        if cat == nil { say("effect pictures: the cat could not be drawn, so a dot stands in") }
        write(sheet(pet: cat, at: UnitPoint(x: 0.5, y: 0.72), room: half / cell.height, scale: scale), to: dir, as: "effects-low")
        write(sheet(pet: cat, at: UnitPoint(x: 0.5, y: 0.28), room: half / cell.height, scale: scale), to: dir, as: "effects-high")
        write(sheet(pet: nil, at: UnitPoint(x: 0.5, y: 0.045), room: 16 / cell.height, scale: scale), to: dir, as: "effects-notch")
        say("effect pictures: in \(dir.path)")
        exit(0)
    }

    private static func sheet(pet: NSImage?, at avatar: UnitPoint, room: Double, scale: Double) -> some View {
        let moments = Moment.allCases
        return VStack(spacing: 2) {
            ForEach(0..<(moments.count + 2) / 3, id: \.self) { row in
                HStack(spacing: 2) {
                    ForEach(moments.dropFirst(row * 3).prefix(3), id: \.self) { moment in
                        let effect = Effect.plain(moment)
                        ZStack(alignment: .topLeading) {
                            EffectStill(effect: effect, time: min(0.75, effect.seconds * 0.55), saying: moment == .count ? "3" : nil,
                                        calm: false, avatar: avatar, room: room, pet: pet, scale: scale)
                            Text(moment.rawValue).font(.system(size: 11)).foregroundColor(.white).padding(6)
                        }
                        .frame(width: cell.width, height: cell.height)
                        .background(Color(white: 0.42))
                        .clipped()
                    }
                }
            }
        }
        .background(Color.black)
    }

    private static func write(_ view: some View, to dir: URL, as name: String) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            return say("effect pictures: \(name) could not be drawn")
        }
        try? png.write(to: dir.appendingPathComponent(name + ".png"))
    }

    /// The built-in cat at one moment of a clip, drawn off screen in a square view as
    /// his desk view frames him, on nothing.
    private static func picture(of clip: String) -> NSImage? {
        guard let url = SceneAvatar.builtInModelURL(), let model = try? SceneAvatar.read(url, exact: true) else { return nil }
        let tuning = SceneAvatar.tuning(for: url)
        let side = half / 0.3
        let stage = Stage()
        stage.light(tuning)
        stage.scene.background.contents = NSColor.clear
        stage.scene.rootNode.addChildNode(model.node)
        stage.frame(viewSize: CGSize(width: side, height: side), share: CGFloat(tuning.size), lower: side * 0.018)
        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = stage.scene
        renderer.pointOfView = stage.camera
        model.play(clip)
        return renderer.snapshot(atTime: 0, with: CGSize(width: side * 2, height: side * 2), antialiasingMode: .multisampling4X)
    }

    private static func say(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }
}
