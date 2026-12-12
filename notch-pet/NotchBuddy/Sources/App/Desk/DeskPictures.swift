import AppKit
import SceneKit

/// For makers: the desk's own 3D view of him, at his desk size with the room round his
/// square, played through what he does on the desk on the real clock, into PNGs, with
/// nothing on screen. `MicroManager -deskPictures /a/folder` runs it and quits.
///
/// It is the same `SceneAvatar` the desk draws him with (the turn as he walks, the hit
/// stop, the shake), so it shows what the screen would: Simon saw "half his arms are cut
/// off" (12 Dec 2026) and this is how to check that nothing of him reaches the edge of
/// what is drawn. `desk.png` is a sheet of moments, with his square marked and anything
/// that touches the view's edge in red, and the log gets one `desk pictures:` line for
/// each step with how far he reached.
@MainActor
enum DeskPictures {
    static func drawThenQuit(in folder: String) {
        let dir = URL(fileURLWithPath: folder)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let side = DeskAvatarCharacter.side, room = DeskAvatarCharacter.room
        let whole = side + 2 * room
        let avatar = SceneAvatar()
        avatar.room = room
        guard let view = avatar.makeNativeView() as? SCNView else {
            say("desk pictures: no 3D view")
            exit(1)
        }
        view.frame = NSRect(x: 0, y: 0, width: whole, height: whole)
        avatar.setShowing(true)
        avatar.setState(.idle, force: true)
        // A view in no window does not move its clips on, so the view's own scene and
        // camera are drawn here, on the real clock, as the screen would draw them.
        let renderer = SCNRenderer(device: nil, options: nil)
        func draw() -> NSImage {
            if renderer.scene !== view.scene { renderer.scene = view.scene }
            renderer.pointOfView = view.pointOfView
            return renderer.snapshot(atTime: CACurrentMediaTime(), with: CGSize(width: whole, height: whole), antialiasingMode: .multisampling4X)
        }

        var shots: [(String, NSImage)] = []
        var worst = (side: 0.0, top: 0.0)
        var touched: [String] = []
        let start = Date()
        var last = CACurrentMediaTime()
        func tick(_ seconds: Double, every: Double = 0, _ name: String = "") {
            let end = Date().addingTimeInterval(seconds)
            var nextShot = every > 0 ? Date() : .distantFuture
            while Date() < end {
                let now = CACurrentMediaTime()
                avatar.update(dt: now - last)
                last = now
                RunLoop.main.run(until: Date().addingTimeInterval(1.0 / 60))
                let image = draw()
                let reach = measure(image, side: side, room: room)
                worst = (max(worst.side, reach.side), max(worst.top, reach.top))
                if reach.touches, !touched.contains(name) { touched.append(name) }
                if Date() >= nextShot {
                    shots.append((name, image))
                    nextShot = Date().addingTimeInterval(every)
                }
            }
        }
        func step(_ name: String, _ seconds: Double, every: Double, _ act: () -> Void) {
            let before = worst
            worst = (0, 0)
            act()
            tick(seconds, every: every, name)
            say(String(format: "desk pictures: %@ reached %.2f of half his square to a side, %.2f to the top%@",
                       name, worst.side, worst.top, touched.contains(name) ? ", and touched the edge" : ""))
            worst = (max(before.side, worst.side), max(before.top, worst.top))
        }

        tick(0.5)
        step("idle", 3, every: 1.5) { avatar.setState(.idle, force: false) }
        step("emerge", 1.4, every: 0.35) { avatar.setState(.marching, force: false); avatar.lookX = 0; avatar.playClip("emerge") }
        step("march", 1.5, every: 0.75) { avatar.lookX = -0.9 }
        step("close", 2.0, every: 0.4) { avatar.lookX = 0; avatar.setState(.closing, force: false) }
        step("walk", 1.5, every: 0.75) { avatar.lookX = 0.9; avatar.setState(.walking, force: false) }
        step("idle after", 3, every: 1.0) { avatar.lookX = 0; avatar.setState(.idle, force: false) }
        step("notice", 1.2, every: 0.4) { avatar.playClip("notice") }
        step("suspicious", 1.5, every: 0.75) { avatar.setState(.suspicious, force: false) }
        step("scold", 2, every: 0.5) { avatar.setState(.scolding, force: false) }
        step("point", 2, every: 0.5) { avatar.setState(.watching, force: false); avatar.playClip("point") }
        step("present", 2.5, every: 0.6) { avatar.setState(.idle, force: false); avatar.playClip("present") }
        step("carry", 1.5, every: 0.75) { avatar.lookX = -0.9; avatar.setState(.carrying, force: false) }
        step("stroll", 1.5, every: 0.75) { avatar.setState(.strolling, force: false) }
        step("wait", 2, every: 1.0) { avatar.lookX = 0; avatar.setState(.waiting, force: false) }
        step("retreat", 1.2, every: 0.3) { avatar.setState(.idle, force: false); avatar.playClip("retreat") }
        step("idle at the end", 3, every: 1.0) { avatar.setState(.idle, force: false) }

        write(sheet(shots, whole: whole, side: side, room: room), to: dir.appendingPathComponent("desk.png"))
        say(String(format: "desk pictures: %d moments in %.0f s; the most he reached was %.2f of half his square to a side and %.2f to the top (the view's edge is at %.2f)%@",
                   shots.count, Date().timeIntervalSince(start), worst.side, worst.top, (side / 2 + room) / (side / 2),
                   touched.isEmpty ? "; nothing touched the edge" : "; touched the edge in: " + touched.joined(separator: ", ")))
        say("desk pictures: in \(dir.path)")
        exit(0)
    }

    /// How far out of the middle of his square he reaches, as a share of half the square,
    /// and whether anything of him is on the outermost row of pixels of the view.
    private static func measure(_ image: NSImage, side: CGFloat, room: CGFloat) -> (side: Double, top: Double, touches: Bool) {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return (0, 0, false) }
        let w = cg.width, h = cg.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let context = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return (0, 0, false) }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var minX = w, maxX = -1, minY = h, touches = false
        for y in 0..<h {
            for x in 0..<w where pixels[(y * w + x) * 4 + 3] > 12 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y)
                if x == 0 || y == 0 || x == w - 1 || y == h - 1 { touches = true }
            }
        }
        guard maxX >= 0 else { return (0, 0, false) }
        // Pixels to points, and from the middle of the view (which is the middle of his square).
        let scale = Double(w) / Double(side + 2 * room)
        let half = Double(side) / 2, mid = Double(w) / 2
        let across = max(mid - Double(minX), Double(maxX + 1) - mid) / scale
        let up = (mid - Double(minY)) / scale
        return (across / half, up / half, touches)
    }

    private static func sheet(_ shots: [(String, NSImage)], whole: CGFloat, side: CGFloat, room: CGFloat) -> NSImage {
        let cell: CGFloat = 220, columns = 8
        let rows = (shots.count + columns - 1) / columns
        let label: CGFloat = 16
        let image = NSImage(size: CGSize(width: cell * CGFloat(columns), height: (cell + label) * CGFloat(max(rows, 1))))
        image.lockFocus()
        NSColor(calibratedRed: 0.36, green: 0.52, blue: 0.68, alpha: 1).setFill()
        NSRect(origin: .zero, size: image.size).fill()
        for (index, shot) in shots.enumerated() {
            let x = CGFloat(index % columns) * cell
            let y = image.size.height - CGFloat(index / columns + 1) * (cell + label)
            let frame = NSRect(x: x, y: y, width: cell, height: cell)
            shot.1.draw(in: frame)
            // His square, inside the room.
            let inset = room / whole * cell
            NSColor(white: 1, alpha: 0.35).setStroke()
            NSBezierPath(rect: frame.insetBy(dx: inset, dy: inset)).stroke()
            NSColor(white: 1, alpha: 0.8).setStroke()
            NSBezierPath(rect: frame.insetBy(dx: 0.5, dy: 0.5)).stroke()
            (shot.0 as NSString).draw(at: CGPoint(x: x + 4, y: y + cell + 2),
                                      withAttributes: [.foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: 11)])
        }
        image.unlockFocus()
        return image
    }

    private static func write(_ image: NSImage, to file: URL) {
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return say("desk pictures: could not write") }
        try? png.write(to: file)
    }

    private static func say(_ words: String) {
        FileHandle.standardOutput.write(Data((words + "\n").utf8))
    }
}
