import AppKit
import SwiftUI

/// The anime anger mark: four bent strokes in a cross, like a vein standing out. They sit
/// by his head for as long as he is cross (`BotState.isAngry`), in the notch and out on
/// the desk, and they throb. They are drawn in his own view and sized from him, so they
/// go where he goes. Placeholder like the rest of the look: every number here can be
/// changed on the Studio page, and is kept in the effects file under "marks".
struct AngerMarks: Codable, Equatable {
    var on = true
    /// The most there are at once, 1 to 3. He gets one when he tells you off, two when he
    /// marches over and three when he shuts it.
    var most = 3.0
    /// How big the first one is, as a share of his body's width. The others are smaller.
    var size = 0.46
    /// How thick the strokes are, as a share of the mark's size.
    var thick = 0.14
    /// The clear space between the strokes, as a share of the mark's size.
    var gap = 0.15
    /// How round each stroke's bend is. 0 is a sharp corner, 1 is a quarter of a circle.
    var bend = 1.0
    /// Where the first one sits: degrees round him from straight up. Above 0 is to the right.
    var angle = 40.0
    /// How far out from his middle it sits. 1 is on his edge.
    var out = 1.05
    /// Its tilt, in degrees.
    var tilt = 10.0
    /// How much it swells on each beat, 0 to 1.
    var throb = 0.3
    /// How many beats a second.
    var beat = 2.0
    /// How many times a second it is redrawn. 12 is "on twos", like hand-drawn animation.
    var steps = 12.0
    /// A line round the strokes, so the mark reads on any desktop: how thick, as a share
    /// of the mark's size. 0 is none.
    var edge = 0.04
    /// A soft warm red, quieter than the first one, after the cosy village game the user gave as the look.
    var colour = Paint(206, 96, 84)
    var edgeColour = Paint.milk

    static let mostRange = 1.0...3.0
    static let sizeRange = 0.15...1.2
    static let thickRange = 0.06...0.34
    static let gapRange = 0.0...0.4
    static let bendRange = 0.0...1.0
    static let angleRange = -180.0...180.0
    static let outRange = 0.0...1.8
    static let tiltRange = -45.0...45.0
    static let throbRange = 0.0...1.0
    static let beatRange = 0.5...6.0
    static let stepsRange = 4.0...24.0
    static let edgeRange = 0.0...0.16

    init() {}

    private enum Key: String, CodingKey {
        case on, most, size, thick, gap, bend, angle, out, tilt, throb, beat, steps, edge, colour, edgeColour
    }

    /// A file that leaves something out, or has one bad value, gets the plain value for it.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        let plain = AngerMarks()
        func read<Value: Decodable>(_ key: Key, _ plain: Value) -> Value {
            (try? box.decodeIfPresent(Value.self, forKey: key)) ?? plain
        }
        on = read(.on, plain.on)
        most = read(.most, plain.most)
        size = read(.size, plain.size)
        thick = read(.thick, plain.thick)
        gap = read(.gap, plain.gap)
        bend = read(.bend, plain.bend)
        angle = read(.angle, plain.angle)
        out = read(.out, plain.out)
        tilt = read(.tilt, plain.tilt)
        throb = read(.throb, plain.throb)
        beat = read(.beat, plain.beat)
        steps = read(.steps, plain.steps)
        edge = read(.edge, plain.edge)
        colour = read(.colour, plain.colour)
        edgeColour = read(.edgeColour, plain.edgeColour)
        self = safe
    }

    /// The same marks with every number inside its limits.
    var safe: AngerMarks {
        func hold(_ value: Double, _ range: ClosedRange<Double>) -> Double {
            value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : range.lowerBound
        }
        var held = self
        held.most = hold(most, Self.mostRange).rounded()
        held.size = hold(size, Self.sizeRange)
        held.thick = hold(thick, Self.thickRange)
        held.gap = hold(gap, Self.gapRange)
        held.bend = hold(bend, Self.bendRange)
        held.angle = hold(angle, Self.angleRange)
        held.out = hold(out, Self.outRange)
        held.tilt = hold(tilt, Self.tiltRange)
        held.throb = hold(throb, Self.throbRange)
        held.beat = hold(beat, Self.beatRange)
        held.steps = hold(steps, Self.stepsRange)
        held.edge = hold(edge, Self.edgeRange)
        return held
    }

    /// Everything about them, by the names the file has.
    var listed: [String: Any] {
        guard let data = try? JSONEncoder().encode(self) else { return [:] }
        return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
    }

    /// These marks with some of those values put over them. Nil if they cannot be read.
    func merged(with values: [String: Any]) -> AngerMarks? {
        var all = listed
        for (name, value) in values { all[name] = value }
        guard let data = try? JSONSerialization.data(withJSONObject: all) else { return nil }
        return try? JSONDecoder().decode(AngerMarks.self, from: data)
    }

    /// Only what is different about them from `other`.
    func differences(from other: AngerMarks) -> [String: Any] {
        let theirs = other.listed
        return listed.filter { name, value in
            guard let was = theirs[name] else { return true }
            return !(value as AnyObject).isEqual(was)
        }
    }

    /// These marks with some values put in by name: "size:0.6,colour:#AA3344". For
    /// trying a look in a practice run.
    func with(_ changes: String) -> AngerMarks {
        var values: [String: Any] = [:]
        let all = listed
        for change in changes.split(separator: ",") {
            let parts = change.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            if all[parts[0]] is String {
                values[parts[0]] = parts[1]
            } else if let number = Double(parts[1]) {
                values[parts[0]] = number
            } else {
                values[parts[0]] = parts[1] == "true"
            }
        }
        return merged(with: values)?.safe ?? self
    }

    /// How many he has in a state: more the crosser he is. None when he is not cross.
    func count(for state: BotState) -> Int {
        guard on else { return 0 }
        let wanted: Int
        switch state {
        case .scolding: wanted = 1
        case .marching: wanted = 2
        case .closing:  wanted = 3
        default:        wanted = 0
        }
        return min(wanted, Int(most))
    }

    /// How many he has while an effect plays: the state he is in for that moment.
    func count(for moment: Moment) -> Int {
        switch moment {
        case .scold:         return count(for: .scolding)
        case .march, .count: return count(for: .marching)
        case .shut:          return count(for: .closing)
        default:             return 0
        }
    }
}

enum AngerMarkArt {
    /// Each one after the first comes this long after the one before.
    static let stagger = 0.12

    /// Where each mark sits next to the first, how big it is, and where in the beat it is.
    private static let spots: [(turn: Double, out: Double, size: Double, beat: Double)] = [
        (0, 0, 1, 0),
        (-92, 0.12, 0.72, 0.4),
        (52, 0.16, 0.56, 0.7),
    ]

    /// One mark's four strokes round the origin, `size` across. Each stroke bends round
    /// its own corner of the mark, with its back to the middle.
    static func strokes(size: CGFloat, thick: CGFloat, gap: CGFloat, bend: CGFloat) -> Path {
        let near = (gap + thick) / 2
        let far = max(size / 2 - thick / 2, near + 0.5)
        let round = (far - near) * bend
        var path = Path()
        for (x, y) in [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)] as [(CGFloat, CGFloat)] {
            let corner = CGPoint(x: x * near, y: y * near)
            let end = CGPoint(x: x * far, y: y * near)
            path.move(to: CGPoint(x: x * near, y: y * far))
            if round > 0.3 {
                path.addArc(tangent1End: corner, tangent2End: end, radius: round)
            } else {
                path.addLine(to: corner)
            }
            path.addLine(to: end)
        }
        return path
    }

    /// Draws the marks round him. `body` is his middle and `radius` half his width.
    /// `times` is how long each mark has been there, the first one first: below 0, it
    /// is still to come. `calm` holds them still, for people who ask for less motion.
    static func draw(_ marks: AngerMarks, times: [Double], calm: Bool = false, body: CGPoint, radius: CGFloat,
                     context: GraphicsContext) {
        let first = radius * 2 * CGFloat(marks.size)
        for (index, since) in times.prefix(spots.count).enumerated() where since >= 0 {
            let spot = spots[index]
            let size = first * CGFloat(spot.size)
            let thick = size * CGFloat(marks.thick)
            // Held on a step, so it moves like something drawn by hand.
            let held = calm ? 10 : (since * marks.steps).rounded(.down) / marks.steps
            // It pops in: small, then too big, then itself.
            let pop = calm ? 1 : held < 1 / marks.steps ? 0.55 : held < 2 / marks.steps ? 1.25 : 1
            let beats = held * marks.beat + spot.beat
            let phase = beats - beats.rounded(.down)
            let swell = calm ? 1 : 1 + marks.throb * pow(1 - phase, 3)
            let lean = calm ? 0 : (Int(beats.rounded(.down)) % 2 == 0 ? 1.0 : -1.0) * marks.throb * 14

            let angle = (marks.angle + spot.turn) * .pi / 180
            let reach = radius * CGFloat(marks.out + spot.out)
            var layer = context
            layer.translateBy(x: body.x + reach * CGFloat(sin(angle)), y: body.y - reach * CGFloat(cos(angle)))
            layer.rotate(by: .degrees(marks.tilt + lean))
            layer.scaleBy(x: CGFloat(pop * swell), y: CGFloat(pop * swell))

            let path = strokes(size: size, thick: thick, gap: size * CGFloat(marks.gap), bend: CGFloat(marks.bend))
            if marks.edge > 0 {
                layer.stroke(path, with: .color(marks.edgeColour.color),
                             style: StrokeStyle(lineWidth: thick + size * CGFloat(marks.edge) * 2, lineCap: .round, lineJoin: .round))
            }
            layer.stroke(path, with: .color(marks.colour.color),
                         style: StrokeStyle(lineWidth: thick, lineCap: .round, lineJoin: .round))
        }
    }

    /// How long each of `count` marks has been there, `time` after the first one came.
    static func times(count: Int, at time: Double) -> [Double] {
        (0..<max(count, 0)).map { time - Double($0) * stagger }
    }
}

/// The marks over him, in his own view. His body is drawn at 0.3 of the view's width
/// round its middle, or `drop` below the middle where the view leaves room above him.
struct AngerMarksLayer: View {
    /// How many he has now. 0 when he is not cross.
    let count: Int
    var drop: CGFloat = 0

    @ObservedObject private var book = EffectBook.shared
    /// When each mark came, the first one first.
    @State private var born: [Date] = []

    var body: some View {
        let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        TimelineView(.animation(minimumInterval: 1 / 24, paused: born.isEmpty || calm)) { line in
            Canvas { context, size in
                guard !born.isEmpty else { return }
                AngerMarkArt.draw(book.marks, times: born.map { line.date.timeIntervalSince($0) }, calm: calm,
                                  body: CGPoint(x: size.width / 2, y: size.height / 2 + drop),
                                  radius: size.width * 0.3, context: context)
            }
        }
        .allowsHitTesting(false)
        .onAppear { keep(count) }
        .onChange(of: count) { _, now in keep(now) }
    }

    /// One more comes a moment after the last. One too many goes.
    private func keep(_ wanted: Int) {
        var next = born
        while next.count > wanted { next.removeLast() }
        var after = 0.0
        while next.count < wanted {
            next.append(Date().addingTimeInterval(after))
            after += AngerMarkArt.stagger
        }
        if next != born { born = next }
    }
}
