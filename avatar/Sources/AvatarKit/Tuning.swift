import Foundation

/// What a model needs to be told about its own bones and clips, for a rig the app did
/// not make. Everything here can be left out: then the app goes by names.
public struct Rig: Codable, Equatable, Sendable {
    /// The bones that are his eyes. Nil: the ones called eyeL and eyeR.
    public var eyeL: String?
    public var eyeR: String?
    /// The bone that is his head, for following the pointer. Nil: the one called head.
    public var head: String?
    /// Turns the model by this many degrees so that he faces the front.
    public var faces = 0.0
    /// For one of the app's clips, the model's own clip to play: ["scold": "Angry_Loop"].
    /// A clip that is not listed is looked for under its own name.
    public var uses: [String: String] = [:]
    /// Where smoke comes from, when the tuning turns it on: the bone at the lit end of
    /// what he smokes, and the one at his mouth for a breath out. Nil: the ones called
    /// cig_tip and smoke_mouth.
    public var smokeFrom: String?
    public var breathFrom: String?

    public init() {}

    private enum Key: String, CodingKey { case eyeL, eyeR, head, faces, uses, smokeFrom, breathFrom }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        eyeL = try box.decodeIfPresent(String.self, forKey: .eyeL)
        eyeR = try box.decodeIfPresent(String.self, forKey: .eyeR)
        head = try box.decodeIfPresent(String.self, forKey: .head)
        faces = try box.decodeIfPresent(Double.self, forKey: .faces) ?? 0
        uses = try box.decodeIfPresent([String: String].self, forKey: .uses) ?? [:]
        smokeFrom = try box.decodeIfPresent(String.self, forKey: .smokeFrom)
        breathFrom = try box.decodeIfPresent(String.self, forKey: .breathFrom)
    }

    public static let facesRange = -180.0...180.0

    var safe: Rig {
        var held = self
        func named(_ name: String?) -> String? { (name ?? "").isEmpty ? nil : name }
        held.eyeL = named(eyeL)
        held.eyeR = named(eyeR)
        held.head = named(head)
        held.smokeFrom = named(smokeFrom)
        held.breathFrom = named(breathFrom)
        held.faces = faces.isFinite ? min(max(faces, Self.facesRange.lowerBound), Self.facesRange.upperBound) : 0
        // A clip that uses its own name says nothing, so it is not kept.
        held.uses = uses.filter { !$0.value.isEmpty && $0.key != $0.value }
        return held
    }
}

/// The numbers that are set by eye, kept next to the model in `<name>.tuning.json`.
///
/// The Studio page in the app writes this file. It can also be edited by hand. A number
/// that is missing from the file has the value it has here.
public struct Tuning: Codable, Equatable, Sendable {
    public var version = 1
    /// How fast each clip plays. 1 is as it was animated. A clip that is not listed plays at 1.
    public var speeds: [String: Double] = [:]
    /// How long one loop takes to give way to the next, in seconds.
    public var fade = 0.2
    /// How far he turns to face where he walks, in degrees.
    public var turn = 52.0
    /// How quickly he turns there: the share of what is left that he turns each frame.
    public var turnQuick = 0.2
    /// How much of the view's width he takes. The placeholder's body takes 0.6.
    public var size = 0.6
    /// Moves him up by this share of his own height. Below 0 moves him down.
    public var lift = 0.0
    /// How far his eyes turn toward the pointer, in degrees: across, and up and down.
    public var lookAcross = 26.0
    public var lookUp = 17.0
    /// How far his head turns toward the pointer, on top of whatever clip is playing.
    public var headAcross = 0.0
    public var headUp = 0.0
    /// How far the whole of him leans toward the pointer.
    public var leanAcross = 0.0
    public var leanUp = 0.0
    /// Whether he blinks by himself, and how many seconds apart, more or less.
    public var blinks = true
    public var blinkEvery = 4.25
    /// On duty his eyes sweep from side to side: how far (a share of how far they can go)
    /// and how many seconds there and back takes.
    public var sweep = 0.5
    public var sweepTime = 7.0
    /// The light on him: the main one, the soft one that fills the shadows, and where the
    /// main one comes from, in degrees from straight ahead: to his side, and from above.
    public var light = 900.0
    public var softLight = 350.0
    public var lightAcross = 28.65
    public var lightDown = 34.38
    /// Light in two tones, the way a drawing is shaded: where he faces the main light (from
    /// lightAcross and lightDown, as seen from the front of the screen, so it stays put as
    /// he turns) his colours are as they are, and where he turns away they take on
    /// `toonShadow`, with a clean line between. The app's two lights still apply under it.
    public var toon = false
    /// The colour white takes on in the shadow, as six hex digits ("DCCCC0"). Each of his
    /// colours is multiplied by it there.
    public var toonShadow = "DCCCC0"
    /// Where the shadow starts: how far he has turned from the light, from -1 (only what
    /// faces straight away is in shadow) through 0 (what is side on) to 1 (all but what
    /// faces it straight on).
    public var toonEdge = 0.0
    /// How soft the line between the two is. 0.04 is crisp without jagged steps.
    public var toonSoft = 0.04
    /// When something lands in a clip (a "hit" mark): how long he freezes, in seconds,
    /// how hard he shakes and how white he flashes, 0 to 1. A light one (a "tap" mark)
    /// gets this share of all three.
    public var hitStop = 0.1
    public var hitShake = 0.55
    public var hitFlash = 0.85
    public var tapShare = 0.3
    /// How many times a second he is drawn. 0 is as smooth as the screen. 12 is "on twos",
    /// the way hand-drawn animation moves, and 8 is "on threes".
    public var frames = 0.0
    /// Real smoke (SceneKit's particles) from the lit end of what he smokes, for a model
    /// that has a bone there (`cig_tip`, or the one the rig names). Off unless turned on.
    /// It rises while one of `smokeClips` plays.
    public var smoke = false
    /// How many soft puffs leave the lit end each second.
    public var smokeRate = 90.0
    /// How fast it rises, in his own size each second (his longest side is 1).
    public var smokeRise = 0.14
    /// How big each puff is as it leaves, in his own size. It grows about six times as it goes.
    public var smokeSize = 0.008
    /// How thick it looks at its thickest, 0 to 1. Each puff thins to nothing as it goes.
    public var smokeOpacity = 0.18
    /// How many seconds each puff lasts.
    public var smokeLife = 3.0
    /// A draught: how much it drifts to the viewer's right each second (left below 0).
    public var smokeDrift = -0.03
    /// How much it curls and breaks up as it rises, 0 to 1. 0: a straight soft column.
    public var smokeCurl = 0.3
    /// Its colour, as six hex digits.
    public var smokeColour = "D8D5D1"
    /// The clips it rises in.
    public var smokeClips = ["idle", "wait"]
    /// How big the breath out is where a clip has a "puff" mark, 0 to 1. 0: none.
    public var smokePuff = 0.6
    /// What the model's bones and clips are called, when the app cannot go by names.
    public var rig = Rig()

    public init() {}

    private enum Key: String, CodingKey {
        case version, speeds, fade, turn, turnQuick, size, lift, lookAcross, lookUp
        case headAcross, headUp, leanAcross, leanUp, blinks, blinkEvery, sweep, sweepTime
        case light, softLight, lightAcross, lightDown, toon, toonShadow, toonEdge, toonSoft
        case hitStop, hitShake, hitFlash, tapShare, frames, rig
        case smoke, smokeRate, smokeRise, smokeSize, smokeOpacity, smokeLife, smokeDrift, smokeCurl
        case smokeColour, smokeClips, smokePuff
    }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        let plain = Tuning()
        func number(_ key: Key, _ otherwise: Double) throws -> Double {
            try box.decodeIfPresent(Double.self, forKey: key) ?? otherwise
        }
        version = try box.decodeIfPresent(Int.self, forKey: .version) ?? plain.version
        speeds = try box.decodeIfPresent([String: Double].self, forKey: .speeds) ?? [:]
        fade = try number(.fade, plain.fade)
        turn = try number(.turn, plain.turn)
        turnQuick = try number(.turnQuick, plain.turnQuick)
        size = try number(.size, plain.size)
        lift = try number(.lift, plain.lift)
        lookAcross = try number(.lookAcross, plain.lookAcross)
        lookUp = try number(.lookUp, plain.lookUp)
        headAcross = try number(.headAcross, plain.headAcross)
        headUp = try number(.headUp, plain.headUp)
        leanAcross = try number(.leanAcross, plain.leanAcross)
        leanUp = try number(.leanUp, plain.leanUp)
        blinks = try box.decodeIfPresent(Bool.self, forKey: .blinks) ?? plain.blinks
        blinkEvery = try number(.blinkEvery, plain.blinkEvery)
        sweep = try number(.sweep, plain.sweep)
        sweepTime = try number(.sweepTime, plain.sweepTime)
        light = try number(.light, plain.light)
        softLight = try number(.softLight, plain.softLight)
        lightAcross = try number(.lightAcross, plain.lightAcross)
        lightDown = try number(.lightDown, plain.lightDown)
        toon = try box.decodeIfPresent(Bool.self, forKey: .toon) ?? plain.toon
        toonShadow = try box.decodeIfPresent(String.self, forKey: .toonShadow) ?? plain.toonShadow
        toonEdge = try number(.toonEdge, plain.toonEdge)
        toonSoft = try number(.toonSoft, plain.toonSoft)
        hitStop = try number(.hitStop, plain.hitStop)
        hitShake = try number(.hitShake, plain.hitShake)
        hitFlash = try number(.hitFlash, plain.hitFlash)
        tapShare = try number(.tapShare, plain.tapShare)
        frames = try number(.frames, plain.frames)
        smoke = try box.decodeIfPresent(Bool.self, forKey: .smoke) ?? plain.smoke
        smokeRate = try number(.smokeRate, plain.smokeRate)
        smokeRise = try number(.smokeRise, plain.smokeRise)
        smokeSize = try number(.smokeSize, plain.smokeSize)
        smokeOpacity = try number(.smokeOpacity, plain.smokeOpacity)
        smokeLife = try number(.smokeLife, plain.smokeLife)
        smokeDrift = try number(.smokeDrift, plain.smokeDrift)
        smokeCurl = try number(.smokeCurl, plain.smokeCurl)
        smokeColour = try box.decodeIfPresent(String.self, forKey: .smokeColour) ?? plain.smokeColour
        smokeClips = try box.decodeIfPresent([String].self, forKey: .smokeClips) ?? plain.smokeClips
        smokePuff = try number(.smokePuff, plain.smokePuff)
        rig = try box.decodeIfPresent(Rig.self, forKey: .rig) ?? Rig()
        self = safe
    }

    /// The limits a slider or a hand edit is held to, so a slip cannot make him vanish or freeze.
    public static let speedRange = 0.1...4.0
    public static let fadeRange = 0.0...1.5
    public static let turnRange = 0.0...90.0
    public static let turnQuickRange = 0.02...1.0
    public static let sizeRange = 0.2...1.0
    public static let liftRange = -0.5...0.5
    public static let lookRange = 0.0...60.0
    public static let headRange = 0.0...45.0
    public static let leanRange = 0.0...30.0
    public static let blinkRange = 1.0...20.0
    public static let sweepRange = 0.0...1.0
    public static let sweepTimeRange = 1.0...20.0
    public static let lightRange = 0.0...2500.0
    public static let softLightRange = 0.0...1500.0
    public static let lightAcrossRange = -90.0...90.0
    public static let lightDownRange = 0.0...90.0
    public static let toonEdgeRange = -1.0...1.0
    public static let toonSoftRange = 0.005...0.5
    public static let hitStopRange = 0.0...0.4
    public static let shareRange = 0.0...1.0
    public static let smokeRateRange = 0.0...120.0
    public static let smokeRiseRange = 0.0...1.0
    public static let smokeSizeRange = 0.002...0.2
    public static let smokeLifeRange = 0.3...6.0
    public static let smokeDriftRange = -0.5...0.5
    /// The choices for how often he is drawn. 0 is as smooth as the screen.
    public static let frameChoices = [0.0, 24, 12, 8]

    /// The same numbers, each held inside its limits.
    public var safe: Tuning {
        var held = self
        held.speeds = speeds.compactMapValues { $0.isFinite ? Self.hold($0, in: Self.speedRange) : nil }
        held.fade = Self.hold(fade, in: Self.fadeRange)
        held.turn = Self.hold(turn, in: Self.turnRange)
        held.turnQuick = Self.hold(turnQuick, in: Self.turnQuickRange)
        held.size = Self.hold(size, in: Self.sizeRange)
        held.lift = Self.hold(lift, in: Self.liftRange)
        held.lookAcross = Self.hold(lookAcross, in: Self.lookRange)
        held.lookUp = Self.hold(lookUp, in: Self.lookRange)
        held.headAcross = Self.hold(headAcross, in: Self.headRange)
        held.headUp = Self.hold(headUp, in: Self.headRange)
        held.leanAcross = Self.hold(leanAcross, in: Self.leanRange)
        held.leanUp = Self.hold(leanUp, in: Self.leanRange)
        held.blinkEvery = Self.hold(blinkEvery, in: Self.blinkRange)
        held.sweep = Self.hold(sweep, in: Self.sweepRange)
        held.sweepTime = Self.hold(sweepTime, in: Self.sweepTimeRange)
        held.light = Self.hold(light, in: Self.lightRange)
        held.softLight = Self.hold(softLight, in: Self.softLightRange)
        held.lightAcross = Self.hold(lightAcross, in: Self.lightAcrossRange)
        held.lightDown = Self.hold(lightDown, in: Self.lightDownRange)
        held.toonShadow = Self.colour(toonShadow) ?? Tuning().toonShadow
        held.toonEdge = Self.hold(toonEdge, in: Self.toonEdgeRange)
        held.toonSoft = Self.hold(toonSoft, in: Self.toonSoftRange)
        held.hitStop = Self.hold(hitStop, in: Self.hitStopRange)
        held.hitShake = Self.hold(hitShake, in: Self.shareRange)
        held.hitFlash = Self.hold(hitFlash, in: Self.shareRange)
        held.tapShare = Self.hold(tapShare, in: Self.shareRange)
        held.frames = frames.isFinite && frames >= 4 ? min(frames.rounded(), 60) : 0
        held.smokeRate = Self.hold(smokeRate, in: Self.smokeRateRange)
        held.smokeRise = Self.hold(smokeRise, in: Self.smokeRiseRange)
        held.smokeSize = Self.hold(smokeSize, in: Self.smokeSizeRange)
        held.smokeOpacity = Self.hold(smokeOpacity, in: Self.shareRange)
        held.smokeLife = Self.hold(smokeLife, in: Self.smokeLifeRange)
        held.smokeDrift = Self.hold(smokeDrift, in: Self.smokeDriftRange)
        held.smokeCurl = Self.hold(smokeCurl, in: Self.shareRange)
        held.smokeColour = Self.colour(smokeColour) ?? Tuning().smokeColour
        held.smokeClips = smokeClips.filter { !$0.isEmpty }
        held.smokePuff = Self.hold(smokePuff, in: Self.shareRange)
        held.rig = rig.safe
        return held
    }

    /// Six hex digits, upper case, with or without a "#" in front. Nil for anything else.
    static func colour(_ text: String) -> String? {
        let digits = text.hasPrefix("#") ? String(text.dropFirst()) : text
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit) else { return nil }
        return digits.uppercased()
    }

    private static func hold(_ value: Double, in range: ClosedRange<Double>) -> Double {
        guard value.isFinite else { return range.lowerBound }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    public func speed(of clip: String) -> Double {
        Self.hold(speeds[clip] ?? 1, in: Self.speedRange)
    }

    /// Sets a clip's speed. At 1 the clip is taken off the list, so the file stays short.
    public mutating func setSpeed(_ speed: Double, of clip: String) {
        let held = Self.hold(speed, in: Self.speedRange)
        if abs(held - 1) < 0.005 { speeds[clip] = nil } else { speeds[clip] = (held * 100).rounded() / 100 }
    }

    /// True when his head is asked to follow the pointer at all.
    public var headFollows: Bool { headAcross > 0 || headUp > 0 }

    // MARK: The file

    /// `octopus.usdz` has its tuning in `octopus.tuning.json`, in the same folder.
    public static func url(beside model: URL) -> URL {
        model.deletingPathExtension().appendingPathExtension("tuning.json")
    }

    /// What is in the file. With no file, or one that cannot be read, the plain numbers.
    public static func read(beside model: URL) -> Tuning { read(at: url(beside: model)) }

    public static func read(at file: URL) -> Tuning {
        guard let data = try? Data(contentsOf: file),
              let read = try? JSONDecoder().decode(Tuning.self, from: data) else { return Tuning() }
        return read
    }

    public func write(beside model: URL) throws { try write(to: Self.url(beside: model)) }

    public func write(to file: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(safe).write(to: file, options: .atomic)
    }
}
