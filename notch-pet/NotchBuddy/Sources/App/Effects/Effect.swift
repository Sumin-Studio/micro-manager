import CoreText
import Foundation
import SwiftUI

/// The manager's big moments. Each one has a manga-style burst that comes out of him,
/// wherever he is: bold Japanese words, focus lines, a flash. It has no edge. Placeholder like the rest of the look, and every number of it can
/// be changed on the Studio page. docs/EFFECTS.md has the list.
enum Moment: String, CaseIterable, Codable, Identifiable {
    case suspicious, scold, march, count, shut, thump, relief, session, review

    var id: String { rawValue }

    var title: String {
        switch self {
        case .suspicious: return "He gets suspicious"
        case .scold:      return "He catches you"
        case .march:      return "He marches over"
        case .count:      return "The last three seconds"
        case .shut:       return "He shuts it"
        case .thump:      return "You poke him"
        case .relief:     return "You are back on task"
        case .session:    return "A session starts"
        case .review:     return "A session ends"
        }
    }
}

/// A colour, kept as "#RRGGBB". Every colour of an effect is one of these, so each can be
/// picked on the Studio page or typed into the file.
struct Paint: Codable, Equatable, Hashable {
    var red: UInt8
    var green: UInt8
    var blue: UInt8

    init(_ red: UInt8, _ green: UInt8, _ blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    static let black = Paint(0, 0, 0)
    static let white = Paint(255, 255, 255)
    static let cream = Paint(255, 243, 214)
    // After the picture the user gave for the colours: a bright sky, white cloud, a lime
    // and mint phone, pink shoes, an orange red top and slate trousers.
    static let sky = Paint(60, 178, 242)
    static let cyan = Paint(64, 212, 246)
    static let ocean = Paint(30, 122, 216)
    static let lime = Paint(214, 222, 58)
    static let lemon = Paint(248, 238, 124)
    static let mint = Paint(146, 226, 140)
    static let leaf = Paint(70, 196, 112)
    static let tangerine = Paint(242, 92, 42)
    static let pink = Paint(250, 152, 188)
    static let hotPink = Paint(240, 84, 152)
    static let slate = Paint(63, 102, 107)
    // The soft set, after the menus of a cosy village game the user gave as the look
    // (11 Dec 2026): cream, sage, leaf, teal, mustard, coral and rose, all warm and quiet,
    // and warm brown wherever there was black.
    static let milk = Paint(255, 249, 234)
    static let sage = Paint(184, 208, 152)
    static let fern = Paint(122, 178, 108)
    static let teal = Paint(62, 170, 156)
    static let pond = Paint(52, 138, 130)
    static let mustard = Paint(232, 198, 98)
    static let coral = Paint(224, 120, 92)
    static let peach = Paint(244, 182, 140)
    static let rose = Paint(214, 134, 154)
    static let blush = Paint(244, 196, 204)
    static let mist = Paint(166, 212, 218)
    static let bark = Paint(148, 112, 76)
    /// The line round things, as the game draws it: a warm brown, never black.
    static let brownLine = Paint(112, 86, 58)
    /// The dark of a burst: a deep warm brown, never black.
    static let cocoa = Paint(74, 59, 44)
    // The plain ones, which a file may name.
    static let yellow = Paint(255, 219, 26)
    static let orange = Paint(245, 124, 32)
    static let red = Paint(232, 48, 30)
    static let blue = Paint(46, 139, 255)

    /// The names the colours had before they could be picked. A file may still use them.
    private static let named: [String: Paint] = [
        "yellow": .yellow, "red": .red, "blue": .blue, "white": .white, "black": .black,
    ]

    /// From "#RRGGBB", "RRGGBB", "#RGB" or one of the old names.
    init?(_ text: String) {
        var hex = text.trimmingCharacters(in: .whitespaces).lowercased()
        if let known = Paint.named[hex] { self = known; return }
        if hex.hasPrefix("#") { hex.removeFirst() }
        if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        self.init(UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF))
    }

    init(_ color: Color) {
        let found = NSColor(color).usingColorSpace(.sRGB) ?? .black
        func part(_ value: CGFloat) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
        self.init(part(found.redComponent), part(found.greenComponent), part(found.blueComponent))
    }

    var hex: String { String(format: "#%02X%02X%02X", red, green, blue) }

    var color: Color {
        Color(.sRGB, red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
    }

    /// This colour with `share` of another mixed in.
    func mixed(with other: Paint, _ share: Double) -> Paint {
        func part(_ mine: UInt8, _ theirs: UInt8) -> UInt8 {
            UInt8((Double(mine) * (1 - share) + Double(theirs) * share).rounded())
        }
        return Paint(part(red, other.red), part(green, other.green), part(blue, other.blue))
    }

    /// This colour with `share` of its own grey mixed in: duller, and no lighter or darker.
    func muted(_ share: Double) -> Paint {
        let weight: Double = 0.299 * Double(red) + 0.587 * Double(green) + 0.114 * Double(blue)
        let grey = UInt8(min(255, weight.rounded()))
        return mixed(with: Paint(grey, grey, grey), share)
    }

    init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let made = Paint(text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "not a colour: \(text)"))
        }
        self = made
    }

    func encode(to encoder: Encoder) throws {
        var box = encoder.singleValueContainer()
        try box.encode(hex)
    }
}

/// Where the words go. The burst itself always comes from him, unless it is put in the
/// middle of the screen.
enum EffectPlace: String, Codable, CaseIterable, Identifiable {
    /// Right by him: under him, or over him when he is low on the screen.
    case byHim
    /// Down either side of him.
    case sides
    /// The middle of the screen, wherever he is.
    case middle
    var id: String { rawValue }
    var title: String {
        switch self {
        case .byHim:  return "By him"
        case .sides:  return "Either side of him"
        case .middle: return "Middle of the screen"
        }
    }
}

struct Effect: Codable, Equatable {
    var on = true
    /// The big word.
    var words = ""
    /// A smaller line under it.
    var small = ""
    /// A mark by the big word's corner, like "!?".
    var mark = ""
    var place = EffectPlace.byHim
    /// Written from top to bottom.
    var upright = false
    /// Focus lines from the edges of the screen toward the words.
    var lines = true
    /// Halftone dots in a corner.
    var tone = false
    /// One short white flash at the start.
    var flash = false
    /// How far it spreads out from him before it has faded away, as a share of the
    /// screen's height. It has no edge: it thins out to nothing.
    var reach = 0.55
    /// How much the burst whitens what is under it, 0 to 0.8.
    var wash = 0.3
    /// How hard it shakes, 0 to 1.
    var shake = 0.5
    /// The big word's size, as a share of his height unit (`EffectArt.unit`). Kept small next to
    /// him: the user found the words "way too big compared to the pet" (11 Dec 2026).
    var size = 0.14
    /// The big word's tilt, in degrees.
    var tilt = -8.0
    /// How long it stays, in seconds.
    var seconds = 1.5
    /// How long after it starts he speaks, in seconds.
    var talk = 0.8

    // What makes it a hit. All of it is off for an effect that is not one.

    /// Impact frames: this many of the first frames (24 a second) are stark, flat pictures,
    /// white then black then the colour, before the burst itself. 0 is none.
    var frames = 0
    /// Their order, one letter a frame: w is white with dark marks, b is black with light
    /// marks, c is the word's colour with dark marks. It starts over if there are more frames.
    var order = "wbc"
    /// How black the black one is, and how far the screen round him dims while he winds up.
    var dark = 0.85
    /// The spiked spark where it lands: how big, as a share of the screen's height. 0 is none.
    var spark = 0.0
    /// The ring that spreads from where it lands: how strong. 0 is none.
    var ring = 0.0
    /// Fast streaks flying out from where it lands.
    var shards = false
    /// Streaks down either side of him, where his arms came down.
    var smear = false

    // The lettering: block print. Big, heavy, sharp letters in one solid colour, leaning,
    // with solid bulges of colour behind them. No line round them, no fade, no shine,
    // unless they are turned up. Every width here is a share of the letters' height.

    /// The font, by its PostScript name. A letter it does not have comes from another font.
    var font = Effect.blockFont
    /// How much the letters swell, to make them heavier still.
    var puff = 0.032
    /// The swell and the line keep the letters' corners sharp. Off, they are rounded.
    var sharp = false
    /// How wide the letters are drawn. 1 is as the font has them.
    var wide = 1.08
    /// How far the letters lean, in degrees.
    var slant = 8.0
    /// How far each letter sits over the next. Below 0 they stand apart.
    var close = -0.02
    /// The big word in two rows: how many of its letters go on the top row, with the rest
    /// on a row under it. 0 is all in one row. A word that runs top to bottom, or down
    /// either side of him, stays as it is.
    var topRow = 0.0
    /// How far the lower row sits to the right of the top one, as a share of the letters'
    /// height. Below 0 it sits to the left.
    var rowStep = 0.5
    /// How far apart the two rows are. Below 0 the lower row sits over the top one.
    var rowGap = 0.04
    /// How big the lower row's letters are next to the top row's. 1 is the same.
    var rowSize = 1.0
    /// How big the line under the big word is, as a share of the big word's letters.
    var smallSize = 0.5
    /// A line round each letter: how thick. 0 is none.
    var outlineWidth = 0.0
    /// The bulges behind the word, from the nearest out: how far each reaches past the
    /// one before. 0 leaves one out.
    var band1Width = 0.1
    var band2Width = 0.0
    var band3Width = 0.0
    /// How far each bulge is pushed down and to the right of the one before, for depth.
    var bandShift = 0.02
    /// How far a hard shadow drops. 0 is none.
    var shadeDrop = 0.0
    /// A shine on each letter, 0 to 1. 0 is none.
    var shine = 0.0
    /// How wide the shine is.
    var shineWidth = 0.09
    /// Each letter a little up or down, turned and sized, for good. 0 to 1.
    var jumble = 0.4
    /// How much each letter wiggles while the word shows, the bulges a beat behind. 0 to 1.
    var wiggle = 0.5
    /// How many times a second it wiggles to and fro.
    var wiggleRate = 2.5
    /// How many times a second the wiggle and what flies out are redrawn. 12 is "on twos":
    /// stepped, like hand-drawn animation. 24 is every frame.
    var steps = 12.0
    /// Colour behind the words: a ground and fat rays in the bulges' colours, fading away
    /// at the edges. Off for every moment to begin with: the user saw it and asked for it
    /// to go, so the bulges alone carry the colour. It stays here as a slider.
    /// at the edges. 0 to 1 is how far it spreads and how strong it is. 0 is none.
    var rays = 0.0
    /// How soon that colour fades away, 0 to 1. Higher, it is gone sooner and its edge is softer.
    var raysSoft = 0.75

    /// How muted the colours behind the words are, 0 to 0.9: this much of each colour's own
    /// grey is mixed into the bulges, the rays, the dots, the line under the word and the
    /// mark. It takes the neon out without making anything lighter. 0 is the colours as
    /// they were picked, which is loud. The word itself is left alone.
    var dull = 0.08
    /// How much white is mixed into those same colours, 0 to 0.9. A little softens them.
    /// A lot, and the colour around white letters reads as a glow.
    var pale = 0.0

    // The colours. Each is "#RRGGBB" in the file, and each is one solid colour.

    /// The big word.
    var colour = Paint.milk
    /// The big word at its bottom, if it is to fade. The same as `colour`, it does not.
    var fade = Paint.milk
    /// The line round each letter, if there is one.
    var outline = Paint.brownLine
    /// The bulges behind the word, from the nearest out. These say what kind of moment it is.
    var band1 = Paint.coral
    var band2 = Paint.peach
    var band3 = Paint.brownLine
    /// The hard shadow, if there is one.
    var shade = Paint.cocoa
    /// The smaller line under the big word.
    var underColour = Paint.milk
    /// The mark by the big word's corner.
    var markColour = Paint.milk
    /// The halftone dots.
    var dotColour = Paint.peach
    /// The dark of the burst: the focus lines, the rings' edge, the black impact frame, the dimming.
    var ink = Paint.cocoa
    /// The light of the burst: what whitens, the flash, the white impact frame, the spark's middle.
    var paper = Paint.milk

    /// The heaviest plain letters that come with macOS, and round ones.
    static let blockFont = "HiraginoSans-W9"
    static let roundFont = "HiraMaruProN-W4"

    init() {}

    private enum Key: String, CodingKey {
        case on, words, small, mark, colour, place, upright, lines, tone, flash, reach, wash, shake, size, tilt, seconds, talk
        case frames, order, dark, spark, ring, shards, smear
        case font, puff, sharp, wide, slant, close, topRow, rowStep, rowGap, rowSize, smallSize, outlineWidth, band1Width, band2Width, band3Width, bandShift
        case shadeDrop, shine, shineWidth, jumble, wiggle, wiggleRate, steps, rays, raysSoft, dull, pale
        case fade, outline, band1, band2, band3, shade, underColour, markColour, dotColour, ink, paper
    }

    /// True when it has anything of a hit about it.
    var hits: Bool { frames > 0 || spark > 0 || ring > 0 || shards || smear }

    /// A file that leaves something out gets the plain value for it.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        let plain = Effect()
        on = try box.decodeIfPresent(Bool.self, forKey: .on) ?? plain.on
        words = try box.decodeIfPresent(String.self, forKey: .words) ?? plain.words
        small = try box.decodeIfPresent(String.self, forKey: .small) ?? plain.small
        mark = try box.decodeIfPresent(String.self, forKey: .mark) ?? plain.mark
        place = try box.decodeIfPresent(EffectPlace.self, forKey: .place) ?? plain.place
        upright = try box.decodeIfPresent(Bool.self, forKey: .upright) ?? plain.upright
        lines = try box.decodeIfPresent(Bool.self, forKey: .lines) ?? plain.lines
        tone = try box.decodeIfPresent(Bool.self, forKey: .tone) ?? plain.tone
        flash = try box.decodeIfPresent(Bool.self, forKey: .flash) ?? plain.flash
        reach = try box.decodeIfPresent(Double.self, forKey: .reach) ?? plain.reach
        wash = try box.decodeIfPresent(Double.self, forKey: .wash) ?? plain.wash
        shake = try box.decodeIfPresent(Double.self, forKey: .shake) ?? plain.shake
        size = try box.decodeIfPresent(Double.self, forKey: .size) ?? plain.size
        tilt = try box.decodeIfPresent(Double.self, forKey: .tilt) ?? plain.tilt
        seconds = try box.decodeIfPresent(Double.self, forKey: .seconds) ?? plain.seconds
        talk = try box.decodeIfPresent(Double.self, forKey: .talk) ?? plain.talk
        frames = try box.decodeIfPresent(Int.self, forKey: .frames) ?? plain.frames
        dark = try box.decodeIfPresent(Double.self, forKey: .dark) ?? plain.dark
        spark = try box.decodeIfPresent(Double.self, forKey: .spark) ?? plain.spark
        ring = try box.decodeIfPresent(Double.self, forKey: .ring) ?? plain.ring
        shards = try box.decodeIfPresent(Bool.self, forKey: .shards) ?? plain.shards
        smear = try box.decodeIfPresent(Bool.self, forKey: .smear) ?? plain.smear
        // One bad value here does not lose the rest of the file: it gets the plain value.
        func read<Value: Decodable>(_ key: Key, _ plain: Value) -> Value {
            (try? box.decodeIfPresent(Value.self, forKey: key)) ?? plain
        }
        font = read(.font, plain.font)
        order = read(.order, plain.order)
        sharp = read(.sharp, plain.sharp)
        puff = read(.puff, plain.puff)
        wide = read(.wide, plain.wide)
        slant = read(.slant, plain.slant)
        close = read(.close, plain.close)
        topRow = read(.topRow, plain.topRow)
        rowStep = read(.rowStep, plain.rowStep)
        rowGap = read(.rowGap, plain.rowGap)
        rowSize = read(.rowSize, plain.rowSize)
        smallSize = read(.smallSize, plain.smallSize)
        outlineWidth = read(.outlineWidth, plain.outlineWidth)
        band1Width = read(.band1Width, plain.band1Width)
        band2Width = read(.band2Width, plain.band2Width)
        band3Width = read(.band3Width, plain.band3Width)
        bandShift = read(.bandShift, plain.bandShift)
        shadeDrop = read(.shadeDrop, plain.shadeDrop)
        shine = read(.shine, plain.shine)
        shineWidth = read(.shineWidth, plain.shineWidth)
        jumble = read(.jumble, plain.jumble)
        wiggle = read(.wiggle, plain.wiggle)
        wiggleRate = read(.wiggleRate, plain.wiggleRate)
        steps = read(.steps, plain.steps)
        rays = read(.rays, plain.rays)
        raysSoft = read(.raysSoft, plain.raysSoft)
        dull = read(.dull, plain.dull)
        pale = read(.pale, plain.pale)
        // A file that gives the word's colour and no fade has a word in one solid colour.
        colour = read(.colour, plain.colour)
        fade = read(.fade, colour)
        outline = read(.outline, plain.outline)
        band1 = read(.band1, plain.band1)
        band2 = read(.band2, plain.band2)
        band3 = read(.band3, plain.band3)
        shade = read(.shade, plain.shade)
        underColour = read(.underColour, plain.underColour)
        markColour = read(.markColour, plain.markColour)
        dotColour = read(.dotColour, plain.dotColour)
        ink = read(.ink, plain.ink)
        paper = read(.paper, plain.paper)
        self = safe
    }

    static let reachRange = 0.15...1.6
    static let washRange = 0.0...0.8
    static let shakeRange = 0.0...1.0
    static let sizeRange = 0.04...0.6
    static let tiltRange = -30.0...30.0
    static let secondsRange = 0.3...4.0
    static let talkRange = 0.0...3.0
    static let framesRange = 0...4
    static let darkRange = 0.0...0.95
    static let sparkRange = 0.0...0.5
    static let ringRange = 0.0...1.0
    static let puffRange = 0.0...0.16
    static let wideRange = 0.7...1.8
    static let slantRange = -25.0...25.0
    static let closeRange = -0.3...0.5
    static let topRowRange = 0.0...8.0
    static let rowStepRange = -1.5...1.5
    static let rowGapRange = -0.6...0.6
    static let rowSizeRange = 0.5...1.6
    static let smallSizeRange = 0.2...1.0
    static let outlineWidthRange = 0.0...0.14
    static let bandWidthRange = 0.0...0.45
    static let bandShiftRange = 0.0...0.12
    static let shadeDropRange = 0.0...0.2
    static let shineRange = 0.0...1.0
    static let shineWidthRange = 0.02...0.3
    static let jumbleRange = 0.0...1.0
    static let wiggleRange = 0.0...1.0
    static let wiggleRateRange = 0.5...8.0
    static let stepsRange = 4.0...24.0
    static let raysRange = 0.0...1.0
    static let raysSoftRange = 0.0...1.0
    static let dullRange = 0.0...0.9
    static let paleRange = 0.0...0.9

    /// The same effect with every number inside its limits.
    var safe: Effect {
        func hold(_ value: Double, _ range: ClosedRange<Double>) -> Double {
            value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : range.lowerBound
        }
        var held = self
        held.reach = hold(reach, Self.reachRange)
        held.wash = hold(wash, Self.washRange)
        held.shake = hold(shake, Self.shakeRange)
        held.size = hold(size, Self.sizeRange)
        held.tilt = hold(tilt, Self.tiltRange)
        held.seconds = hold(seconds, Self.secondsRange)
        held.talk = min(hold(talk, Self.talkRange), held.seconds)
        held.frames = min(max(frames, Self.framesRange.lowerBound), Self.framesRange.upperBound)
        held.dark = hold(dark, Self.darkRange)
        held.spark = hold(spark, Self.sparkRange)
        held.ring = hold(ring, Self.ringRange)
        held.puff = hold(puff, Self.puffRange)
        held.wide = hold(wide, Self.wideRange)
        held.slant = hold(slant, Self.slantRange)
        held.close = hold(close, Self.closeRange)
        held.topRow = hold(topRow, Self.topRowRange).rounded()
        held.rowStep = hold(rowStep, Self.rowStepRange)
        held.rowGap = hold(rowGap, Self.rowGapRange)
        held.rowSize = hold(rowSize, Self.rowSizeRange)
        held.smallSize = hold(smallSize, Self.smallSizeRange)
        held.outlineWidth = hold(outlineWidth, Self.outlineWidthRange)
        held.band1Width = hold(band1Width, Self.bandWidthRange)
        held.band2Width = hold(band2Width, Self.bandWidthRange)
        held.band3Width = hold(band3Width, Self.bandWidthRange)
        held.bandShift = hold(bandShift, Self.bandShiftRange)
        held.shadeDrop = hold(shadeDrop, Self.shadeDropRange)
        held.shine = hold(shine, Self.shineRange)
        held.shineWidth = hold(shineWidth, Self.shineWidthRange)
        held.jumble = hold(jumble, Self.jumbleRange)
        held.wiggle = hold(wiggle, Self.wiggleRange)
        held.wiggleRate = hold(wiggleRate, Self.wiggleRateRange)
        held.steps = hold(steps, Self.stepsRange)
        held.rays = hold(rays, Self.raysRange)
        held.raysSoft = hold(raysSoft, Self.raysSoftRange)
        held.dull = hold(dull, Self.dullRange)
        held.pale = hold(pale, Self.paleRange)
        if held.font.trimmingCharacters(in: .whitespaces).isEmpty { held.font = Effect.blockFont }
        held.order = String(order.lowercased().filter { "wbc".contains($0) }.prefix(8))
        if held.order.isEmpty { held.order = "wbc" }
        return held
    }

    /// A colour that goes behind the words, as muted and as pale as the effect says.
    func tint(_ paint: Paint) -> Color { paint.muted(dull).mixed(with: .white, pale).color }

    /// The lettering and the colours of `other`, on this effect. Its words, its timing and
    /// what makes it a hit stay as they are.
    func dressed(like other: Effect) -> Effect {
        var next = self
        next.font = other.font
        next.sharp = other.sharp
        next.puff = other.puff
        next.wide = other.wide
        next.slant = other.slant
        next.close = other.close
        next.rowStep = other.rowStep
        next.rowGap = other.rowGap
        next.rowSize = other.rowSize
        next.smallSize = other.smallSize
        next.outlineWidth = other.outlineWidth
        next.band1Width = other.band1Width
        next.band2Width = other.band2Width
        next.band3Width = other.band3Width
        next.bandShift = other.bandShift
        next.shadeDrop = other.shadeDrop
        next.shine = other.shine
        next.shineWidth = other.shineWidth
        next.jumble = other.jumble
        next.wiggle = other.wiggle
        next.wiggleRate = other.wiggleRate
        next.steps = other.steps
        next.rays = other.rays
        next.raysSoft = other.raysSoft
        next.dull = other.dull
        next.pale = other.pale
        next.colour = other.colour
        next.fade = other.fade
        next.outline = other.outline
        next.band1 = other.band1
        next.band2 = other.band2
        next.band3 = other.band3
        next.shade = other.shade
        next.underColour = other.underColour
        next.markColour = other.markColour
        next.dotColour = other.dotColour
        next.ink = other.ink
        next.paper = other.paper
        return next
    }

    /// Everything about it, by the names the file has.
    var listed: [String: Any] {
        guard let data = try? JSONEncoder().encode(self) else { return [:] }
        return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
    }

    /// This effect with some of those values put over it. Nil if they cannot be read.
    func merged(with values: [String: Any]) -> Effect? {
        var all = listed
        for (name, value) in values { all[name] = value }
        guard let data = try? JSONSerialization.data(withJSONObject: all) else { return nil }
        return try? JSONDecoder().decode(Effect.self, from: data)
    }

    /// Only what is different about it from `other`.
    func differences(from other: Effect) -> [String: Any] {
        let theirs = other.listed
        return listed.filter { name, value in
            guard let was = theirs[name] else { return true }
            return !(value as AnyObject).isEqual(was)
        }
    }

    /// This effect with some values put in by name, as the file has them:
    /// "puff:0.1,font:HiraginoSans-W8,colour:#FF00AA". For trying a look in a practice run.
    func with(_ changes: String) -> Effect {
        guard let data = try? JSONEncoder().encode(self),
              var all = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return self }
        for change in changes.split(separator: ",") {
            let parts = change.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            if all[parts[0]] is String {
                // Words, the font and the colours: "112233" is a colour, not a number.
                all[parts[0]] = parts[1]
            } else if parts[0] == Key.frames.rawValue, let count = Int(parts[1]) {
                all[parts[0]] = count
            } else if let number = Double(parts[1]) {
                all[parts[0]] = number
            } else if parts[1] == "true" || parts[1] == "false" {
                all[parts[0]] = parts[1] == "true"
            } else {
                all[parts[0]] = parts[1]
            }
        }
        guard let back = try? JSONSerialization.data(withJSONObject: all),
              let made = try? JSONDecoder().decode(Effect.self, from: back) else { return self }
        return made
    }

    /// The word in cream with one warm brown line round it, as the cosy village game draws
    /// its words: the user found stacked colour outlines too busy ("too many colours going
    /// on the text", 11 Dec 2026). The moment's colours stay on what is round the word (the
    /// dots and marks), and wait in the two outer bulges, which are off unless widened.
    mutating func dress(_ light: Paint, _ deep: Paint) {
        colour = .milk
        fade = .milk
        band1 = .brownLine
        band2 = deep
        band3 = light
        dotColour = light
        // The line under the word is there to be read: cream, like the word.
        underColour = .milk
        markColour = light.mixed(with: .milk, 0.5)
    }

    /// How each moment comes. The big word is a sound effect, in Japanese: a bang, a stare,
    /// a gasp, clapping. Anything he says to you, or that explains what is going on, is
    /// the line under it, in English, because the people this is for read English. The words are cream with one warm brown line, small next to
    /// him, and the colours round them carry the meaning: coral for a telling-off, with
    /// peach, mustard or sage; teal, leaf and rose for the good ones. A soft, warm set after
    /// the cosy village game the user gave as the look, with warm brown in place of black.
    /// Yours to change.
    static func plain(_ moment: Moment) -> Effect {
        var e = Effect()
        switch moment {
        case .suspicious:   // the stare
            e.words = "ジーッ…"; e.topRow = 2
            // No dotted glow round him: the user found it out of the cosy theme (11 Dec 2026).
            e.lines = false; e.tone = false; e.reach = 0.3; e.wash = 0; e.shake = 0.15
            e.size = 0.06; e.tilt = -4; e.seconds = 1.4; e.talk = 0
            e.dress(.sage, .pond)
        case .scold:        // "Eh!? What are you doing!?" The shock: two stark frames, then the burst.
            e.words = "えっ！？"; e.small = "What are you doing!?"; e.topRow = 2
            e.lines = false; e.flash = true; e.reach = 0.55; e.wash = 0; e.shake = 0.7
            e.size = 0.1; e.tilt = -7; e.seconds = 1.7; e.talk = 1.4
            e.frames = 2; e.dark = 0.7
            e.dress(.peach, .coral)
        case .march:        // the rumble of something coming
            e.words = "ゴゴゴゴ"; e.place = .sides; e.upright = true
            e.lines = false; e.reach = 0.5; e.wash = 0; e.shake = 0.5
            // The smallest of them: the user found this one "way too big" (12 Dec 2026).
            e.size = 0.055; e.tilt = 6; e.seconds = 1.8; e.talk = 1.2
            e.dress(.mustard, .bark)
        case .count:        // the number is put in as it counts
            e.words = "3"
            e.lines = false; e.reach = 0.45; e.wash = 0; e.shake = 0.3
            e.size = 0.12; e.tilt = 0; e.seconds = 0.7; e.talk = 0
            e.dress(.mustard, .coral)
        case .shut:         // bang: the whole of a hit, as his arms come down
            e.words = "バンッ！"; e.topRow = 2
            e.lines = false; e.flash = true; e.reach = 0.6; e.wash = 0; e.shake = 1
            e.size = 0.11; e.tilt = -10; e.seconds = 1.2; e.talk = 0
            e.frames = 3; e.dark = 0.78; e.spark = 0.2; e.ring = 0.8; e.shards = true; e.smear = true
            e.dress(.sage, .coral)
        case .thump:        // thud: he thumps the desk back at you. Small, and soon over.
            e.words = "ドンッ"
            e.lines = false; e.reach = 0.3; e.wash = 0; e.shake = 0.6
            e.size = 0.05; e.tilt = -8; e.seconds = 0.6; e.talk = 0
            e.frames = 1; e.dark = 0.5; e.spark = 0.1; e.ring = 0.5; e.shards = true
            e.dress(.mustard, .fern)
        case .relief:       // a smile
            e.words = "ニコッ"; e.small = "Back on task!"
            e.lines = false; e.reach = 0.4; e.wash = 0; e.shake = 0.1
            e.size = 0.085; e.tilt = -6; e.seconds = 1.1; e.talk = 0.8
            e.dress(.mustard, .fern)
        case .session:      // the sound of snapping to attention
            e.words = "シャキーン"; e.small = "Focus time!"; e.topRow = 2
            e.lines = false; e.reach = 0.55; e.wash = 0; e.shake = 0.2
            e.size = 0.095; e.tilt = -5; e.seconds = 1.3; e.talk = 1.0
            e.dress(.mist, .teal)
        case .review:       // clapping
            e.words = "パチパチ"; e.small = "Good work!"; e.topRow = 2
            e.lines = false; e.reach = 0.4; e.wash = 0; e.shake = 0
            e.size = 0.075; e.tilt = -4; e.seconds = 1.4; e.talk = 1.1
            e.dress(.blush, .rose)
        }
        return e
    }
}

/// Every moment's effect, as you have changed it. Kept in Application Support, in a file
/// that only lists what you changed: the moments you touched, and for each one only the
/// values that are not as they came. So when the way a moment comes is changed in the
/// app, everything you left alone about it follows.
@MainActor
final class EffectBook: ObservableObject {
    static let shared = EffectBook()
    private init() {}

    @Published private(set) var changed: [Moment: Effect] = [:]
    private var saves = false

    /// How big every effect is next to him: the height everything in it is a share of, as
    /// so many times half his height (see `EffectArt.unit`). Small keeps the words round
    /// him. Kept with the app's other settings, not in the effects file. It was 9 by
    /// this measure until the user saw it on his 240 point cat: "the big text [is] just a
    /// bit too big ... They're almost like little micro reactions" (12 Dec 2026).
    @Published var scale = EffectBook.plainScale {
        didSet { if saves, scale != oldValue { UserDefaults.standard.set(scale, forKey: Self.scaleKey) } }
    }
    static let plainScale = 4.0
    static let scaleRange = 2.0...30.0
    /// A new name, since the measure changed: a number kept under the old one ("effectScale")
    /// was so many times the room round him, and would be wrong here.
    private static let scaleKey = "effectScaleOfHim"

    /// The anger marks by his head while he is cross. Kept in the same file as the
    /// effects, under this name, and like them only what you changed.
    @Published private(set) var marks = AngerMarks()
    private static let marksName = "marks"

    func set(_ marks: AngerMarks) {
        self.marks = marks.safe
        save()
    }

    static var file: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("NotchBuddy", isDirectory: true).appendingPathComponent("effects.json")
    }

    /// A practice run starts from the plain effects and saves nothing.
    func load(saving: Bool) {
        saves = saving
        if saving, let kept = UserDefaults.standard.object(forKey: Self.scaleKey) as? Double {
            scale = min(max(kept, Self.scaleRange.lowerBound), Self.scaleRange.upperBound)
        }
        guard saving, let data = try? Data(contentsOf: Self.file),
              let read = (try? JSONSerialization.jsonObject(with: data)) as? [String: [String: Any]] else { return }
        if let kept = read[Self.marksName], let made = AngerMarks().merged(with: kept) { marks = made.safe }
        var found: [Moment: Effect] = [:]
        for (name, kept) in read {
            // What the file gives goes over the moment as it comes.
            guard let moment = Moment(rawValue: name), let effect = Effect.plain(moment).merged(with: kept)?.safe else { continue }
            if effect != Effect.plain(moment) { found[moment] = effect }
        }
        changed = found
    }

    subscript(moment: Moment) -> Effect { changed[moment] ?? Effect.plain(moment) }

    func isChanged(_ moment: Moment) -> Bool { changed[moment] != nil }

    func set(_ effect: Effect, for moment: Moment) {
        let held = effect.safe
        changed[moment] = held == Effect.plain(moment) ? nil : held
        save()
    }

    /// Every moment gets the lettering and the colours of this one.
    func dressAll(like moment: Moment) {
        let look = self[moment]
        for other in Moment.allCases where other != moment {
            let held = self[other].dressed(like: look).safe
            changed[other] = held == Effect.plain(other) ? nil : held
        }
        save()
    }

    /// Back to how it came.
    func reset(_ moment: Moment) {
        changed[moment] = nil
        save()
    }

    private func save() {
        guard saves else { return }
        var out: [String: [String: Any]] = [:]
        for (moment, effect) in changed {
            let kept = effect.differences(from: Effect.plain(moment))
            if !kept.isEmpty { out[moment.rawValue] = kept }
        }
        let marked = marks.differences(from: AngerMarks())
        if !marked.isEmpty { out[Self.marksName] = marked }
        guard let data = try? JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return }
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Self.file, options: .atomic)
    }
}

/// The fonts on this Mac that can draw some words: the heaviest face of each family.
enum EffectFonts {
    struct Face: Identifiable, Equatable, Sendable {
        /// The PostScript name, as an effect keeps it.
        let name: String
        let title: String
        var id: String { name }
    }

    /// Slow enough to keep off the main thread: it looks at every font there is.
    nonisolated static func drawing(_ text: String) -> [Face] {
        let letters = Array(text.utf16)
        var faces: [Face] = []
        for family in CTFontManagerCopyAvailableFontFamilyNames() as? [String] ?? [] where !family.hasPrefix(".") {
            let wanted = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: family] as CFDictionary)
            guard let members = CTFontDescriptorCreateMatchingFontDescriptors(wanted, nil) as? [CTFontDescriptor] else { continue }
            func weight(_ face: CTFontDescriptor) -> Double {
                let traits = CTFontDescriptorCopyAttribute(face, kCTFontTraitsAttribute) as? [CFString: Any]
                return (traits?[kCTFontWeightTrait] as? Double) ?? 0
            }
            guard let heaviest = members.max(by: { weight($0) < weight($1) }) else { continue }
            let font = CTFontCreateWithFontDescriptor(heaviest, 12, nil)
            var glyphs = [CGGlyph](repeating: 0, count: letters.count)
            guard letters.isEmpty || CTFontGetGlyphsForCharacters(font, letters, &glyphs, letters.count) else { continue }
            let style = (CTFontCopyName(font, kCTFontStyleNameKey) as String?) ?? ""
            faces.append(Face(name: CTFontCopyPostScriptName(font) as String, title: style.isEmpty ? family : "\(family) \(style)"))
        }
        return faces.sorted { $0.title < $1.title }
    }
}
