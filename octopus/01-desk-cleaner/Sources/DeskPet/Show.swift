import AppKit
import OctopusKit

/// The show: he does the tidy the slow, visible way. One file at a time he
/// walks to it, picks it up, carries it to its folder and drops it in.
/// The real file moves at the moment he picks it up.
@MainActor
final class Show {
    private let stage: Stage
    /// Where each Desktop icon sits. Finder for the real Desktop, nothing for a practice folder.
    private let iconSpots: () -> [String: NSPoint]
    private var carried: NSImageView?
    /// Stand-in folder icons by the Dock, for folders that are not on the Desktop.
    private var dropOffs: [String: NSView] = [:]

    /// How far above his middle a carried icon rides, and where he stands under a file:
    /// 50 for a body 48 tall, more for a bigger one.
    private var headGap: CGFloat { stage.sprite.bodyRect.height / 2 + 26 }
    /// Same size as a Desktop icon, so the pick-up lines up with the real one.
    private let iconSize: CGFloat = 64

    init(stage: Stage, iconSpots: @escaping () -> [String: NSPoint] = { DesktopIcons.positions() }) {
        self.stage = stage
        self.iconSpots = iconSpots
    }

    private var content: NSView { stage.window.contentView! }

    /// Where his middle is.
    private var spot: NSPoint {
        get { NSPoint(x: stage.sprite.frame.midX, y: stage.sprite.frame.midY) }
        set {
            stage.sprite.setFrameOrigin(NSPoint(
                x: newValue.x - stage.sprite.frame.width / 2,
                y: newValue.y - stage.sprite.frame.height / 2
            ))
            placeCarried()
        }
    }

    /// Where the carried picture goes now: in his paws if he has them, else on his head.
    private func carriedFrame() -> NSRect {
        let him = stage.sprite.frame
        if let hold = stage.sprite.hold, hold.width > 1, hold.height > 1 {
            // Sized by how far apart his paws are when he faces you, and not squeezed when
            // he turns: walking, turned, his paws come in to the paper's edges. A little
            // below them, so it covers his tummy, not his face, and stops at his feet.
            let side = hold.height * 0.8
            return NSRect(x: him.minX + hold.midX - side / 2, y: him.minY + hold.midY - 0.1 * side - side / 2,
                          width: side, height: side)
        }
        return NSRect(x: him.midX - iconSize / 2, y: him.midY + headGap - iconSize / 2, width: iconSize, height: iconSize)
    }

    private func placeCarried() {
        guard let carried else { return }
        carried.frame = carriedFrame()
    }

    // MARK: The whole run

    func run(_ moves: [Move], instruction: String, mover: Mover) async -> Mover.Report {
        var report = Mover.Report()
        guard let job = mover.begin(instruction: instruction) else {
            report.skipped = moves.map { Mover.Skipped(file: $0.file, why: "the move log could not be written") }
            return report
        }
        stage.isAway = true
        stage.box.isHidden = true

        for move in moves {
            // Ask Finder fresh each time: icons can shuffle when one leaves.
            let icons = iconSpots()
            let file = mover.find(move.file)
            let picture = NSWorkspace.shared.icon(forFile: file?.path ?? mover.desktop.appendingPathComponent(move.file).path)
            let fileSpot = icons[Mover.looseName(move.file)] ?? unknownSpot

            // Walk over and stand right under it.
            stage.sprite.pose = .walk
            await walk(to: NSPoint(x: fileSpot.x, y: fileSpot.y - headGap))

            // Pick it up. This is the real move.
            stage.sprite.pose = .grab
            let result = await Task.detached { job.carryOut(move) }.value
            switch result {
            case .failure(let skipped):
                report.skipped.append(skipped)
                await shake()
                continue
            case .success(let entry):
                report.moved.append(entry)
                await pickUp(picture, from: fileSpot)

                // Carry it to where it goes and drop it in.
                let target = await dropPoint(for: entry, mover: mover)
                stage.sprite.pose = .carry
                await walk(to: clamp(NSPoint(x: target.x - (stage.sprite.bodyRect.width / 2 + 30),
                                             y: max(target.y - 4, stage.home.midY))))
                stage.sprite.pose = .drop
                await drop(into: target)
            }
        }

        // Home, tidy away the stand-in folders, and bow.
        stage.sprite.pose = .walk
        await walk(to: NSPoint(x: stage.home.midX, y: stage.home.midY))
        for view in dropOffs.values { view.animator().alphaValue = 0 }
        stage.sprite.pose = .bow
        await bow()
        for view in dropOffs.values { view.removeFromSuperview() }
        dropOffs = [:]
        stage.sprite.pose = .idle
        stage.isAway = false
        stage.place()
        return report
    }

    // MARK: Where things are

    /// Used when Finder will not say where an icon is: the top right, where icons usually start.
    private var unknownSpot: NSPoint {
        let screen = stage.window.frame
        return NSPoint(x: screen.maxX - 70, y: screen.maxY - 120)
    }

    private func clamp(_ point: NSPoint) -> NSPoint {
        let screen = stage.window.frame.insetBy(dx: 30, dy: 30)
        return NSPoint(x: min(max(point.x, screen.minX), screen.maxX), y: min(max(point.y, screen.minY), screen.maxY))
    }

    /// The point a carried icon should fall into.
    private func dropPoint(for entry: Mover.Entry, mover: Mover) async -> NSPoint {
        if entry.kind == .trash {
            // The Trash is the last thing in the Dock, right under his home spot.
            return NSPoint(x: stage.home.midX, y: stage.floor - 28)
        }
        let folder = URL(fileURLWithPath: entry.to ?? "").deletingLastPathComponent().standardizedFileURL
        if folder.deletingLastPathComponent() == mover.desktop {
            // A folder that sits on the Desktop. A brand new one takes a moment to show up.
            for _ in 0..<4 {
                if let spot = iconSpots()[Mover.looseName(folder.lastPathComponent)] { return spot }
                await pause(0.4)
            }
        }
        return dropOff(for: folder)
    }

    /// A folder somewhere else (another drive, Documents) has no icon on screen,
    /// so a stand-in appears on the Dock line next to him, with its name.
    private func dropOff(for folder: URL) -> NSPoint {
        let size = NSSize(width: 96, height: 72)
        let view: NSView
        if let existing = dropOffs[folder.path] {
            view = existing
        } else {
            let left = stage.home.minX + stage.sprite.bodyRect.minX
            let x = left - 70 - CGFloat(dropOffs.count) * (size.width + 6) - size.width / 2
            view = NSView(frame: NSRect(x: max(8, x), y: stage.floor, width: size.width, height: size.height))

            let picture = NSImageView(frame: NSRect(x: (size.width - 48) / 2, y: 0, width: 48, height: 48))
            picture.image = FileManager.default.fileExists(atPath: folder.path)
                ? NSWorkspace.shared.icon(forFile: folder.path)
                : NSWorkspace.shared.icon(for: .folder)
            picture.imageScaling = .scaleProportionallyUpOrDown
            view.addSubview(picture)

            let label = NSTextField(labelWithString: folder.lastPathComponent)
            let style = DeskStyle.current
            label.font = style.tagFont
            label.textColor = style.tagText
            label.alignment = .center
            label.lineBreakMode = .byTruncatingMiddle
            label.wantsLayer = true
            label.layer?.backgroundColor = style.tagFill.cgColor
            label.layer?.cornerRadius = style.tagCorner
            label.sizeToFit()
            let width = min(label.frame.width + 10, size.width)
            label.frame = NSRect(x: (size.width - width) / 2, y: 52, width: width, height: 16)
            view.addSubview(label)

            view.alphaValue = 0
            content.addSubview(view, positioned: .below, relativeTo: stage.sprite)
            view.animator().alphaValue = 1
            dropOffs[folder.path] = view
        }
        return NSPoint(x: view.frame.midX, y: view.frame.minY + 24)
    }

    // MARK: Moves

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    /// Counts walks, so a walk that starts while another is under way takes over from it.
    private var walkTurn = 0

    /// Walk in a straight line with a small hop per step.
    private func walk(to target: NSPoint, speed: CGFloat? = nil) async {
        walkTurn += 1
        let mine = walkTurn
        let start = spot
        let distance = hypot(target.x - start.x, target.y - start.y)
        guard distance > 1 else { return }
        stage.sprite.facesLeft = target.x < start.x
        let duration = max(0.25, Double(distance / (speed ?? stage.sprite.walkSpeed)))
        let hops = max(1, (distance / 48).rounded())
        let height = stage.sprite.hopHeight
        let began = CACurrentMediaTime()
        while true {
            let t = min(1, (CACurrentMediaTime() - began) / duration)
            let eased = Self.along(t, duration: duration)
            let hop = height > 0 ? abs(sin(eased * hops * .pi)) * height : 0
            spot = NSPoint(
                x: start.x + (target.x - start.x) * eased,
                y: start.y + (target.y - start.y) * eased + hop
            )
            if t >= 1 { break }
            try? await Task.sleep(for: .milliseconds(8))
            if walkTurn != mine { return }
        }
        spot = target
    }

    /// How far along a walk he is at `t` (0 to 1) of its time: he speeds up and slows
    /// down over 0.2 s at each end and goes at one steady pace between, so his steps
    /// keep time with how fast he goes. (An ease over the whole walk ran half as fast
    /// again in the middle.)
    static func along(_ t: Double, duration: Double) -> Double {
        let ramp = min(0.2 / max(duration, 0.01), 1.0 / 3)
        let top = 1 / (1 - ramp)
        if t <= ramp { return top * t * t / (2 * ramp) }
        if t >= 1 - ramp { return 1 - top * (1 - t) * (1 - t) / (2 * ramp) }
        return top * (t - ramp / 2)
    }

    // MARK: The manager's walk

    /// He marches out to a point and stays there. With paws, he stands so that the paw he
    /// bonks with comes down on the point (the close button); all of him stays on screen.
    func march(to target: NSPoint) async {
        stage.isAway = true
        stage.box.isHidden = true
        stage.sprite.pose = .march
        await walk(to: keepOnScreen(middle(forPawAt: target)), speed: stage.sprite.marchSpeed)
    }

    /// Where his middle goes so the paw he bonks with lands on a point.
    private func middle(forPawAt point: NSPoint) -> NSPoint {
        guard let paw = stage.sprite.slamSpot else { return clamp(point) }
        let size = stage.sprite.frame.size
        return NSPoint(x: point.x - (paw.x - size.width / 2), y: point.y - (paw.y - size.height / 2))
    }

    /// All of his body on the screen (the empty edge of his view may hang off it): for a
    /// window at the very top, or off the side, or full screen, he stands as near its
    /// button as he can get.
    private func keepOnScreen(_ point: NSPoint) -> NSPoint {
        let size = stage.sprite.frame.size
        let body = stage.sprite.bodyRect
        let screen = NSRect(origin: .zero, size: stage.window.frame.size)
        let low = NSPoint(x: screen.minX + size.width / 2 - body.minX, y: screen.minY + size.height / 2 - body.minY)
        let high = NSPoint(x: screen.maxX - (body.maxX - size.width / 2), y: screen.maxY - (body.maxY - size.height / 2))
        return NSPoint(x: min(max(point.x, low.x), high.x), y: min(max(point.y, low.y), high.y))
    }

    /// He drops out of the notch: from `top` straight down to `bottom` (where the middle of
    /// him lands), falling faster as he goes, in `seconds`. That is the time to the landing
    /// mark in his `emerge` clip, so the clip lands as he does.
    func drop(from top: NSPoint, to bottom: NSPoint, in seconds: Double) async {
        walkTurn += 1
        stage.isAway = true
        stage.box.isHidden = true
        spot = top
        stage.sprite.pose = .emerge
        let began = CACurrentMediaTime()
        let duration = max(seconds, 0.1)
        while true {
            let t = min(1, (CACurrentMediaTime() - began) / duration)
            // Gravity: slow out of the notch, fast at the bottom.
            let fallen = t * t
            spot = NSPoint(x: top.x, y: top.y + (bottom.y - top.y) * fallen)
            if t >= 1 { break }
            try? await Task.sleep(for: .milliseconds(8))
        }
        spot = bottom
    }

    /// The Dock has gone from under him. He hangs there for `hang` seconds with a surprised
    /// look, then falls straight down to `bottom` in `seconds` (the time to the landing mark
    /// in his `emerge` clip, so the clip lands as he does). False if a walk took over.
    func fall(to bottom: NSPoint, hang: Double, in seconds: Double) async -> Bool {
        walkTurn += 1
        let mine = walkTurn
        stage.isAway = true
        let top = spot
        stage.sprite.pose = .startle
        await pause(hang)
        guard walkTurn == mine else { return false }
        stage.sprite.pose = .emerge
        let began = CACurrentMediaTime()
        let duration = max(seconds, 0.1)
        while true {
            let t = min(1, (CACurrentMediaTime() - began) / duration)
            // Gravity: slow at first, fast at the bottom.
            spot = NSPoint(x: top.x, y: top.y + (bottom.y - top.y) * t * t)
            stage.placeBox()
            if t >= 1 { break }
            try? await Task.sleep(for: .milliseconds(8))
            if walkTurn != mine { return false }
        }
        spot = bottom
        return true
    }

    /// The Dock is back: he hops up onto it, to `top`. False if a walk took over.
    func hop(to top: NSPoint) async -> Bool {
        walkTurn += 1
        let mine = walkTurn
        stage.isAway = true
        let start = spot
        let began = CACurrentMediaTime()
        let duration = 0.3
        while true {
            let t = min(1, (CACurrentMediaTime() - began) / duration)
            // Up fast and over the edge, then down onto it.
            let risen = 1 - (1 - t) * (1 - t)
            spot = NSPoint(x: start.x + (top.x - start.x) * risen,
                           y: start.y + (top.y - start.y) * risen + sin(t * .pi) * 16)
            stage.placeBox()
            if t >= 1 { break }
            try? await Task.sleep(for: .milliseconds(8))
            if walkTurn != mine { return false }
        }
        spot = top
        return true
    }

    /// He crouches for `crouch` seconds (the time to the take-off mark in his `retreat`
    /// clip), then springs straight up to `top`, fast at first and slowing as he goes in.
    func springUp(to top: NSPoint, crouch: Double, rise: Double) async {
        walkTurn += 1
        stage.box.isHidden = true
        stage.sprite.pose = .retreat
        await pause(crouch)
        let start = spot
        let began = CACurrentMediaTime()
        let duration = max(rise, 0.1)
        while true {
            let t = min(1, (CACurrentMediaTime() - began) / duration)
            let risen = 1 - (1 - t) * (1 - t)
            spot = NSPoint(x: start.x + (top.x - start.x) * risen, y: start.y + (top.y - start.y) * risen)
            if t >= 1 { break }
            try? await Task.sleep(for: .milliseconds(8))
        }
        spot = top
    }

    /// He walks over in `pose` (a march, an amble, a stroll) and stays there.
    func go(to target: NSPoint, as pose: CharacterView.Pose, speed: CGFloat) async {
        stage.isAway = true
        stage.box.isHidden = true
        stage.sprite.pose = pose
        await walk(to: clamp(target), speed: speed)
    }

    /// He walks back to his spot on the Dock.
    func comeHome() async {
        stage.box.isHidden = true
        stage.sprite.pose = .walk
        await walk(to: NSPoint(x: stage.home.midX, y: stage.home.midY))
        stage.sprite.pose = .idle
        stage.isAway = false
        stage.place()
    }

    /// The file's picture appears right where the real icon was, just over his head, and
    /// comes down into his paws (or settles on his head, with no paws to hold it).
    private func pickUp(_ picture: NSImage, from place: NSPoint) async {
        let start = NSRect(x: place.x - iconSize / 2, y: place.y - iconSize / 2, width: iconSize, height: iconSize)
        let view = NSImageView(frame: start)
        view.image = picture
        view.imageScaling = .scaleProportionallyUpOrDown
        content.addSubview(view, positioned: .above, relativeTo: stage.sprite)
        let began = CACurrentMediaTime()
        let duration = 0.3
        while true {
            let t = min(1, (CACurrentMediaTime() - began) / duration)
            let eased = t * t * (3 - 2 * t)
            let end = carriedFrame()
            view.frame = NSRect(x: start.minX + (end.minX - start.minX) * eased,
                                y: start.minY + (end.minY - start.minY) * eased,
                                width: start.width + (end.width - start.width) * eased,
                                height: start.height + (end.height - start.height) * eased)
            if t >= 1 { break }
            try? await Task.sleep(for: .milliseconds(8))
        }
        carried = view
        placeCarried()
    }

    /// The carried picture falls into its folder and is gone.
    private func drop(into target: NSPoint) async {
        guard let view = carried else { return }
        carried = nil
        let start = NSPoint(x: view.frame.midX, y: view.frame.midY)
        let held = max(view.frame.width, view.frame.height)
        let began = CACurrentMediaTime()
        let duration = 0.38
        while true {
            let t = min(1, (CACurrentMediaTime() - began) / duration)
            let eased = t * t
            let size = held * (1 - 0.7 * eased)
            // A small arc up, then down into the folder.
            let arc = sin(t * .pi) * 14
            view.frame = NSRect(
                x: start.x + (target.x - start.x) * eased - size / 2,
                y: start.y + (target.y - start.y) * eased + arc - size / 2,
                width: size, height: size
            )
            view.alphaValue = 1 - 0.85 * eased
            if t >= 1 { break }
            try? await Task.sleep(for: .milliseconds(8))
        }
        view.removeFromSuperview()
        await pause(0.15)
    }

    /// "I can't take this one."
    private func shake() async {
        let middle = spot
        for offset in [-5, 5, -4, 4, 0] as [CGFloat] {
            spot = NSPoint(x: middle.x + offset, y: middle.y)
            await pause(0.05)
        }
    }

    private func bow() async {
        let middle = spot
        for _ in 0..<2 {
            for dip in [-3, -6, -6, -3, 0] as [CGFloat] {
                spot = NSPoint(x: middle.x, y: middle.y + dip)
                await pause(0.045)
            }
            await pause(0.08)
        }
    }
}
