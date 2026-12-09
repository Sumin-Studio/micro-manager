import AppKit
import AvatarKit
import SceneKit
import SwiftUI

/// The clock of the Studio's view, kept apart from the rest so that only the scrubber
/// is drawn again on every frame.
@MainActor
final class StudioClock: ObservableObject {
    /// Seconds into the clip that is showing.
    @Published var time = 0.0
    @Published var playing = true
}

/// Which way he faces on the platform.
enum StudioFacing: String, CaseIterable, Identifiable {
    case front, left, right
    var id: String { rawValue }
    var title: String {
        switch self {
        case .front: return "Facing you"
        case .left:  return "Walking left"
        case .right: return "Walking right"
        }
    }
}

/// Where his eyes are sent.
enum StudioGaze: String, CaseIterable, Identifiable {
    case ahead, left, right, up, down
    var id: String { rawValue }
    var across: Double { self == .left ? -1 : self == .right ? 1 : 0 }
    var upward: Double { self == .up ? 1 : self == .down ? -1 : 0 }
}

/// The model on a small platform, for looking at one clip at a time: stop it, step
/// through it, change how fast it plays. What is set here is the tuning the notch and the
/// desk use (AvatarKit's Tuning), kept in a file next to the model.
///
/// The model here is an exact one: its clips are wherever this clock says, so a clip
/// can be stopped and moved back and forth.
@MainActor
final class StudioStage: ObservableObject {
    let clock = StudioClock()
    let view: SCNView

    @Published private(set) var file: String?
    @Published private(set) var problem: String?
    @Published private(set) var coverage: Coverage?
    /// The clip picked, by its name in the list. What is showing may be a stand-in for it.
    @Published private(set) var clip = "idle"
    /// What the model plays for it: the clip itself, a stand-in, or nothing.
    @Published private(set) var showing: String?
    /// The loop under a one-shot.
    @Published var under = "idle" { didSet { if under != oldValue { select(clip) } } }
    @Published var facing = StudioFacing.front { didSet { face() } }
    @Published var gaze = StudioGaze.ahead { didSet { look() } }
    @Published private(set) var tuning = Tuning()
    @Published private(set) var straightOn = false

    /// What the page shows of the rig: every bone, the ones found, and the model's own clip names.
    @Published private(set) var bones: [String] = []
    @Published private(set) var eyeNames: [String] = []
    @Published private(set) var headName: String?
    @Published private(set) var ownClips: [String] = []
    @Published private(set) var notes: [String] = []
    /// Where things land in the clip that is showing, for the marks on the scrubber.
    @Published private(set) var marks: [ClipSheet.Mark] = []
    /// Whether he freezes, flashes and shakes on those marks here too, as he does in the notch.
    @Published var hitsShow = true

    private let stage = Stage()
    private let leaner = SCNNode()
    private let turner = SCNNode()
    private let platform = SCNNode()
    private var model: AvatarModel?
    private var timer: Timer?
    private var last = CACurrentMediaTime()
    /// Where the clip is, every frame. The clock the page reads is told less often, so
    /// that the page is not drawn again sixty times a second.
    private var moment = 0.0
    private var ticks = 0
    /// Held on a hit until this time.
    private var frozenUntil = 0.0
    /// A shake that is going on: when it started and how far it goes.
    private var jolted: (from: Double, far: CGFloat)?

    static let side: CGFloat = 340

    init() {
        view = SCNView(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side))
        view.scene = stage.scene
        view.pointOfView = stage.camera
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.autoenablesDefaultLighting = false
        // The clock here moves the clips, not SceneKit's own.
        view.isPlaying = false
        view.rendersContinuously = false
        view.allowsCameraControl = true
        stage.scene.rootNode.addChildNode(leaner)
        leaner.addChildNode(turner)
        stage.scene.rootNode.addChildNode(platform)
        aim()
    }

    // MARK: The model

    /// Reads the model in use. Called when the page shows, and when the model changes on disk.
    func load() {
        model?.node.removeFromParentNode()
        model = nil
        coverage = nil
        problem = nil
        showing = nil
        bones = []
        eyeNames = []
        headName = nil
        ownClips = []
        notes = []
        AnimationNumbers.shared.look(for: SceneAvatar.modelURL())
        guard let url = SceneAvatar.modelURL() else {
            file = nil
            buildPlatform(feet: -0.5)
            return
        }
        file = url.lastPathComponent
        tuning = SceneAvatar.tuning(for: url)
        stage.light(tuning)
        pace()
        do {
            let read = try AvatarModel(contentsOf: url, exact: true, tuning: own(tuning))
            model = read
            coverage = read.coverage
            bones = read.boneNames
            eyeNames = read.eyeNames
            headName = read.headName
            ownClips = read.ownClips
            notes = read.notes
            turner.addChildNode(read.node)
            buildPlatform(feet: -CGFloat(read.extent.y) / 2)
        } catch {
            problem = error.localizedDescription
            buildPlatform(feet: -0.5)
        }
        select(clip)
        face()
        look()
    }

    /// A disc under his feet, with a mark on the side he faces at rest.
    private func buildPlatform(feet: CGFloat) {
        platform.childNodes.forEach { $0.removeFromParentNode() }
        func paint(_ white: CGFloat) -> SCNMaterial {
            let material = SCNMaterial()
            material.lightingModel = .lambert
            material.diffuse.contents = NSColor(white: white, alpha: 1)
            return material
        }
        let top = SCNCylinder(radius: 0.66, height: 0.03)
        top.radialSegmentCount = 72
        top.materials = [paint(0.95)]
        let disc = SCNNode(geometry: top)
        disc.position = SCNVector3(0, feet - 0.015, 0)
        platform.addChildNode(disc)

        let base = SCNCylinder(radius: 0.7, height: 0.05)
        base.radialSegmentCount = 72
        base.materials = [paint(0.78)]
        let foot = SCNNode(geometry: base)
        foot.position = SCNVector3(0, feet - 0.055, 0)
        platform.addChildNode(foot)

        let mark = SCNBox(width: 0.1, height: 0.012, length: 0.05, chamferRadius: 0.004)
        mark.materials = [paint(0.25)]
        let front = SCNNode(geometry: mark)
        front.position = SCNVector3(0, feet + 0.004, 0.58)
        platform.addChildNode(front)
    }

    // MARK: Clips

    var isOneShot: Bool { ClipList.oneShots.contains(clip) }

    /// How long the clip showing is, as it was animated.
    var length: Double { showing.flatMap { model?.length(of: $0) } ?? 0 }
    var framesPerSecond: Double { model?.sheet?.fps ?? 24 }
    var speed: Double { showing.map { tuning.speed(of: $0) } ?? 1 }

    func select(_ name: String) {
        clip = name
        moment = 0
        clock.time = 0
        frozenUntil = 0
        guard let model else { showing = nil; marks = []; return }
        for once in ClipList.oneShots { model.stopOnce(once) }
        if isOneShot {
            model.play(under)
            showing = model.playOnce(name) ? name : nil
        } else {
            showing = model.play(name)
        }
        marks = showing.map { model.marks(of: $0) } ?? []
        view.sceneTime = 0
    }

    // MARK: The clock

    func start() {
        guard timer == nil else { return }
        last = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            // The page has gone without saying so: the clock stops itself.
            guard self != nil else { timer.invalidate(); return }
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        view.rendersContinuously = true
    }

    /// Nothing is drawn while the page is not showing.
    func stop() {
        timer?.invalidate()
        timer = nil
        view.rendersContinuously = false
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let passed = min(now - last, 0.1)
        last = now
        shake(at: now)
        guard clock.playing, length > 0, now >= frozenUntil else { return }
        var time = moment + passed * speed
        // Passing a mark, he stops on it for a moment, flashes and shakes, as in the notch.
        if hitsShow, let mark = marks.first(where: { $0.at > moment + 0.0001 && $0.at <= time }) {
            let share = mark.kind == "hit" ? 1 : mark.kind == "tap" ? tuning.tapShare : 0
            if share > 0 {
                time = mark.at
                let stop = tuning.hitStop * share
                frozenUntil = now + stop
                model?.flash(tuning.hitFlash * share, for: max(stop, 1.0 / 24))
                jolt(tuning.hitShake * share)
            }
        }
        // A loop goes round. A one-shot starts over, so it can be watched again and again.
        if time >= length { time = time.truncatingRemainder(dividingBy: length) }
        moment = max(0, min(time, max(0, length - 0.0001)))
        view.sceneTime = moment
        ticks += 1
        if ticks % 4 == 0 { clock.time = moment }
    }

    /// The same shake as in the notch (see SceneAvatar), moved by this page's own clock.
    private func jolt(_ amount: Double) {
        guard amount > 0 else { return }
        jolted = (CACurrentMediaTime(), CGFloat(amount) * 0.1)
    }

    private func shake(at now: Double) {
        guard let (from, far) = jolted else { return }
        let places: [(CGFloat, CGFloat)] = [(0.15, -1), (-0.5, 0.7), (0.4, -0.45), (-0.25, 0.28), (0.12, -0.14)]
        let step = Int((now - from) * 24)
        if step < places.count {
            leaner.position = SCNVector3(places[step].0 * far, places[step].1 * far, 0)
        } else {
            leaner.position = SCNVector3(0, 0, 0)
            jolted = nil
        }
    }

    /// How often he is drawn here: the same as in the notch.
    private func pace() {
        view.preferredFramesPerSecond = tuning.frames >= 4 ? Int(tuning.frames) : 60
    }

    /// Moves the clip to a moment of it. The scrubber and the frame steps come here.
    func show(_ time: Double) {
        moment = max(0, min(time, max(0, length - 0.0001)))
        frozenUntil = 0
        clock.time = moment
        view.sceneTime = moment
    }

    /// One frame on or back, stopping the clip.
    func step(_ frames: Int) {
        clock.playing = false
        let count = max(1, Int((length * framesPerSecond).rounded()))
        let frame = Int((moment * framesPerSecond).rounded()) + frames
        show(Double(((frame % count) + count) % count) / framesPerSecond)
    }

    // MARK: Looking at him

    private func face() {
        let turn = CGFloat(tuning.turn * .pi / 180)
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.25
        turner.eulerAngles = SCNVector3(0, facing == .front ? 0 : facing == .left ? -turn : turn, 0)
        SCNTransaction.commit()
    }

    /// His eyes go where the page says, and his head and the whole of him as far as the
    /// tuning has them follow.
    private func look() {
        model?.look(yaw: Float(gaze.across * tuning.lookAcross * .pi / 180),
                    pitch: -Float(gaze.upward * tuning.lookUp * .pi / 180))
        model?.turnHead(yaw: Float(gaze.across * tuning.headAcross * .pi / 180),
                        pitch: -Float(gaze.upward * tuning.headUp * .pi / 180))
        leaner.eulerAngles = SCNVector3(-gaze.upward * tuning.leanUp * .pi / 180, gaze.across * tuning.leanAcross * .pi / 180, 0)
    }

    /// The tuning as this copy of him takes it: every clip at the speed it was animated,
    /// because the Studio's own clock does the speeding up.
    private func own(_ tuning: Tuning) -> Tuning {
        var plain = tuning
        plain.speeds = [:]
        return plain
    }

    /// From a little above, so the platform shows. Or straight on, as the notch and the desk show him.
    func aim(straightOn: Bool = false) {
        self.straightOn = straightOn
        let camera = stage.camera
        camera.position = straightOn ? SCNVector3(0, 0, 3.9) : SCNVector3(0, 0.75, 3.85)
        camera.look(at: SCNVector3(0, straightOn ? 0 : -0.06, 0))
        view.pointOfView = camera
    }

    // MARK: Tuning

    /// The file the numbers are kept in.
    var tuningFile: URL? { SceneAvatar.modelURL().map(SceneAvatar.tuningURL(for:)) }

    /// Changes a number, saves it, and hands it to every copy of him on screen.
    func tune(_ change: (inout Tuning) -> Void) {
        var next = tuning
        change(&next)
        next = next.safe
        guard next != tuning else { return }
        let rigChanged = next.rig != tuning.rig
        tuning = next
        if let file = tuningFile { try? next.write(to: file) }
        if rigChanged {
            // Which bones and which clips are whose is read as the model is: every copy
            // of him is read again, this one included.
            AvatarRegistry.shared.reload()
            return
        }
        model?.apply(own(next))
        stage.light(next)
        pace()
        face()
        look()
        AvatarRegistry.shared.tuned(next)
    }

    /// Changes something about the rig. The same as `tune`, said where it is used.
    func rig(_ change: (inout Rig) -> Void) { tune { change(&$0.rig) } }

    func setSpeed(_ speed: Double) {
        guard let showing else { return }
        tune { $0.setSpeed(speed, of: showing) }
    }

    /// One picture of the view as it is now, for checking it without a window.
    /// `struck` draws him as he is on the frame a hit lands: white, and knocked aside.
    func picture(struck: Bool = false) -> NSImage {
        guard struck else { return view.snapshot() }
        model?.flash(tuning.hitFlash, for: 0.1)
        let far = CGFloat(tuning.hitShake) * 0.1
        leaner.position = SCNVector3(0.15 * far, -far, 0)
        SCNTransaction.flush()
        defer { leaner.position = SCNVector3(0, 0, 0) }
        return view.snapshot()
    }
}

/// The Studio's SceneKit view inside SwiftUI.
struct StudioSceneView: NSViewRepresentable {
    let view: SCNView
    func makeNSView(context: Context) -> SCNView { view }
    func updateNSView(_ nsView: SCNView, context: Context) {}
}

/// The Studio's platform drawn into a PNG, for a practice run: micromanager://studio/picture.
@MainActor
enum StudioPicture {
    private static var stage: StudioStage?

    private static func say(_ words: String) {
        FileHandle.standardOutput.write(Data((words + "\n").utf8))
    }

    /// micromanager://studio/tune?headAcross=20&light=1400&faces=90&uses=sleep:celebrate
    /// changes the tuning through the same code the page's sliders and menus call.
    static func tune(_ items: [URLQueryItem]) {
        let stage = self.stage ?? StudioStage()
        self.stage = stage
        stage.load()
        let before = stage.tuning
        stage.tune { tuning in
            for item in items {
                let text = item.value ?? ""
                let number = Double(text) ?? 0
                switch item.name {
                case "headAcross": tuning.headAcross = number
                case "headUp": tuning.headUp = number
                case "leanAcross": tuning.leanAcross = number
                case "leanUp": tuning.leanUp = number
                case "blinks": tuning.blinks = text == "yes"
                case "blinkEvery": tuning.blinkEvery = number
                case "sweep": tuning.sweep = number
                case "sweepTime": tuning.sweepTime = number
                case "turnQuick": tuning.turnQuick = number
                case "light": tuning.light = number
                case "softLight": tuning.softLight = number
                case "lightAcross": tuning.lightAcross = number
                case "lightDown": tuning.lightDown = number
                case "size": tuning.size = number
                case "hitStop": tuning.hitStop = number
                case "hitShake": tuning.hitShake = number
                case "hitFlash": tuning.hitFlash = number
                case "tapShare": tuning.tapShare = number
                case "frames": tuning.frames = number
                case "faces": tuning.rig.faces = number
                case "eyeL": tuning.rig.eyeL = text
                case "eyeR": tuning.rig.eyeR = text
                case "head": tuning.rig.head = text
                case "uses":
                    let parts = text.split(separator: ":").map(String.init)
                    if parts.count == 2 { tuning.rig.uses[parts[0]] = parts[1] } else if parts.count == 1 { tuning.rig.uses[parts[0]] = nil }
                default: break
                }
            }
        }
        let after = stage.tuning
        say("tuning: \(after == before ? "nothing changed" : "changed")\(after.rig != before.rig ? ", the rig too, so the model is read again" : ""), kept in \(stage.tuningFile?.path ?? "no file")")
    }

    /// micromanager://studio/numbers?read=1 asks Blender for the numbers.
    /// micromanager://studio/numbers?clip=walk&set=step:60,seconds:2&make=1 changes some and makes the clip again.
    static func numbers(_ items: [URLQueryItem]) async {
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        let numbers = AnimationNumbers.shared
        numbers.look(for: SceneAvatar.modelURL())
        if let problem = numbers.problem { say("numbers: \(problem)"); return }
        if numbers.clips.isEmpty || value("read") != nil {
            await numbers.read()
            say("numbers: \(numbers.clips.count) clips, \(numbers.clips.reduce(0) { $0 + $1.numbers.count }) numbers\(numbers.said.map { ". " + $0 } ?? "")")
        }
        guard let clip = value("clip"), let sheet = numbers.numbers(of: clip) else { return }
        for pair in (value("set") ?? "").split(separator: ",") {
            let parts = pair.split(separator: ":").map(String.init)
            guard parts.count == 2, let row = sheet.numbers.first(where: { $0.key == parts[0] }) else { continue }
            if row.plains != nil { numbers.set(list: parts[1].replacingOccurrences(of: "/", with: ","), for: row, of: clip) }
            else if let number = Double(parts[1]) { numbers.set(number, for: row, of: clip) }
        }
        if value("back") != nil { numbers.backToTheScript(clip) }
        say("numbers: \(clip) " + sheet.numbers.filter { $0.plain != nil }.map { "\($0.key)=\(numbers.number($0, of: clip))" }.joined(separator: " ")
            + (numbers.waits(clip) ? " (not made yet)" : ""))
        if value("make") != nil {
            await numbers.make(clip)
            say("numbers: \(numbers.said ?? "nothing was said")")
        }
    }

    static func take(clip: String, at time: Double, facing: StudioFacing, gaze: StudioGaze, straightOn: Bool, struck: Bool = false) {
        let stage = self.stage ?? StudioStage()
        self.stage = stage
        stage.load()
        stage.clock.playing = false
        stage.select(clip)
        stage.facing = facing
        stage.gaze = gaze
        stage.aim(straightOn: straightOn)
        stage.show(time)
        // A moment for the turn to finish.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            MainActor.assumeIsolated {
                let file = FileManager.default.temporaryDirectory.appendingPathComponent("micromanager-studio-\(clip).png")
                let picture = stage.picture(struck: struck)
                if let data = picture.tiffRepresentation, let bitmap = NSBitmapImageRep(data: data) {
                    try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
                }
                let words = "picture: \(file.path) (\(stage.showing ?? "nothing") at \(String(format: "%.2f", stage.clock.time)) of \(String(format: "%.2f", stage.length)) s)\n"
                FileHandle.standardOutput.write(Data(words.utf8))
            }
        }
    }
}
