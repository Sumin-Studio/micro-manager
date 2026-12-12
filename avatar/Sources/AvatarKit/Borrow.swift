import Foundation
import QuartzCore
import SceneKit
import simd

// A model that was not made with our export has no clips of its own that the app knows.
// So it borrows the built-in model's: each clip is read as what each part of him does in
// his own space (x to his left, y up, z to his front), and played on whichever bone of
// the other model is that part. `BoneMatch` says which bone is which.
//
// It is a best guess, not a retargeting tool. What it does:
//   - a turn is carried over as a turn in his space, so it does not matter which way a
//     bone's own axes point, or how it sits at rest;
//   - an arm, a leg or a tail is first lined up with ours, so a model that stands with its
//     arms straight out still drops them the way ours does;
//   - only his hips (and root) are moved, by a share of his size, so his own proportions stay;
//   - a part the model lacks hands its turn to the next part down, where that makes sense
//     (no neck: the head takes it), and is otherwise left out;
//   - a model with no hips, or no bones at all, is moved in one piece.

/// The rotation in a transform, without its scale.
func turnOnly(_ matrix: simd_float4x4) -> simd_quatf {
    let x = simd_normalize(simd_make_float3(matrix.columns.0))
    let y = simd_normalize(simd_make_float3(matrix.columns.1))
    let z = simd_normalize(simd_make_float3(matrix.columns.2))
    return simd_quatf(simd_float3x3(x, y, z))
}

/// The shortest turn that takes one direction to another.
func arc(from: simd_float3, to: simd_float3) -> simd_quatf {
    let a = simd_normalize(from), b = simd_normalize(to)
    let dot = simd_dot(a, b)
    if dot > 0.99999 { return simd_quatf(ix: 0, iy: 0, iz: 0, r: 1) }
    if dot < -0.99999 {
        // Straight back: any axis square to it will do.
        let other: simd_float3 = abs(a.x) < 0.9 ? simd_float3(1, 0, 0) : simd_float3(0, 1, 0)
        return simd_quatf(angle: .pi, axis: simd_normalize(simd_cross(a, other)))
    }
    return simd_quatf(from: a, to: b)
}

/// The clips of one model, as what each part of him does in his own space.
struct Lent: Sendable {
    struct Keys<Value: Sendable>: Sendable {
        /// 0 at the clip's start, 1 at its end.
        var times: [Double]
        var values: [Value]
    }

    struct Clip: Sendable {
        var name: String
        var length: Double
        var marks: [ClipSheet.Mark] = []
        /// How far each part is turned from rest, about his own axes.
        var turns: [Part: Keys<simd_quatf>] = [:]
        /// How far each part is moved from rest, where he is one unit tall or wide.
        var moves: [Part: Keys<simd_float3>] = [:]
        /// How much bigger each part is than at rest, along each of his axes.
        var sizes: [Part: Keys<simd_float3>] = [:]
    }

    /// The file it came from.
    var from: String
    var clips: [Clip] = []
    /// Which way each arm, leg and tail bone points at rest.
    var directions: [Part: simd_float3] = [:]
}

/// The bones of a model, and which of them is which part.
@MainActor
struct Skeleton {
    /// How a node sits with no animation, in his space.
    struct Rest {
        /// Which way the node faces, and its parent.
        var turn: simd_quatf
        var parentTurn: simd_quatf
        /// How long one unit of the parent's space is in his.
        var parentSize: Float
        var place: simd_float3
    }

    let space: SCNNode
    let bones: [SCNNode]
    let match: BoneMatch
    private(set) var parts: [Part: SCNNode] = [:]
    private var partOf: [ObjectIdentifier: Part] = [:]

    /// The arm, leg and tail bones, and the part each one points at.
    static let pointsAt: [Part: Part?] = [
        .upperArmL: .pawL, .upperArmR: .pawR, .pawL: nil, .pawR: nil,
        .thighL: .shinL, .thighR: .shinR, .shinL: .footL, .shinR: .footR,
        .tail1: .tail2, .tail2: .tail3, .tail3: nil,
    ]

    /// `top` holds the model. `space` is the node whose axes are his own: x to his left,
    /// y up, z to his front.
    init(under top: SCNNode, in space: SCNNode) {
        self.space = space
        var found: [SCNNode] = []
        var seen = Set<ObjectIdentifier>()
        top.enumerateHierarchy { candidate, _ in
            for bone in candidate.skinner?.bones ?? [] where seen.insert(ObjectIdentifier(bone)).inserted {
                found.append(bone)
            }
        }
        bones = found
        let listed = found.map { bone -> BoneMatch.Bone in
            var above = bone.parent
            while let up = above, !seen.contains(ObjectIdentifier(up)) { above = up.parent }
            let parent = above.flatMap { up in found.firstIndex { $0 === up } }
            let place = bone.simdConvertPosition(simd_float3(repeating: 0), to: space)
            return BoneMatch.Bone(name: bone.name ?? "", parent: parent, across: Double(place.x))
        }
        match = BoneMatch(bones: listed)
        for (part, index) in match.found { put(found[index], for: part) }
    }

    private mutating func put(_ node: SCNNode, for part: Part) {
        parts[part] = node
        partOf[ObjectIdentifier(node)] = part
    }

    /// A node that is not a bone takes a part: the whole of a model with no hips.
    mutating func stand(_ node: SCNNode, in part: Part) { put(node, for: part) }

    func part(of node: SCNNode) -> Part? { partOf[ObjectIdentifier(node)] }

    func rest(of node: SCNNode) -> Rest {
        let own = node.simdConvertTransform(matrix_identity_float4x4, to: space)
        let above = node.parent.map { $0.simdConvertTransform(matrix_identity_float4x4, to: space) }
            ?? matrix_identity_float4x4
        return Rest(turn: turnOnly(own), parentTurn: turnOnly(above),
                    parentSize: simd_length(simd_make_float3(above.columns.0)),
                    place: simd_make_float3(own.columns.3))
    }

    /// Which way an arm, leg or tail bone points at rest: toward the next part down, or
    /// its first bone below. Nil for any other part, and for a bone with nothing below it.
    func direction(of part: Part) -> simd_float3? {
        guard let node = parts[part], let aim = Self.pointsAt[part] else { return nil }
        var next: SCNNode?
        if let aim, let far = parts[aim], isBelow(far, node) { next = far }
        if next == nil { next = node.childNodes.first { child in bones.contains { $0 === child } } }
        guard let next else { return nil }
        let reach = rest(of: next).place - rest(of: node).place
        return simd_length(reach) > 1e-5 ? simd_normalize(reach) : nil
    }

    private func isBelow(_ node: SCNNode, _ top: SCNNode) -> Bool {
        var above = node.parent
        while let up = above {
            if up === top { return true }
            above = up.parent
        }
        return false
    }
}

@MainActor
enum Borrow {
    /// The part each part hangs off, where a missing one can hand its turn down.
    static let hangsOff: [Part: Part] = [
        .hips: .root, .spine: .hips, .chest: .spine, .neck: .chest, .head: .neck,
        .tail2: .tail1, .tail3: .tail2, .pawL: .upperArmL, .pawR: .upperArmR,
        .shinL: .thighL, .shinR: .thighR, .footL: .shinL, .footR: .shinR,
    ]

    /// Where one part of the borrowed clips goes on the other model.
    struct Seat {
        let node: SCNNode
        /// Takes a turn in his space into the space of the node's parent.
        let toLocal: simd_quatf
        /// How the node faces at rest, once its limb is lined up with ours.
        let lined: simd_quatf
        /// It does not sit as its own rest has it, so every loop has to hold it there.
        let moved: Bool
        let position: simd_float3
        let scale: simd_float3
        let parentSize: Float
        /// The parts whose turns it plays: its own last, and before it any it hangs off
        /// that the model lacks.
        let feeds: [Part]
    }

    /// Finds a seat for every part the model has. `directions` are the lender's.
    static func seats(for skeleton: Skeleton, under top: SCNNode, directions: [Part: simd_float3]) -> [Part: Seat] {
        var seats: [Part: Seat] = [:]
        func walk(_ node: SCNNode, carried: simd_quatf) {
            var mine = carried
            if let part = skeleton.part(of: node) {
                let rest = skeleton.rest(of: node)
                if let want = directions[part], let have = skeleton.direction(of: part) {
                    mine = arc(from: carried.act(have), to: want) * carried
                }
                var feeds = [part]
                var above = hangsOff[part]
                while let up = above, skeleton.parts[up] == nil {
                    feeds.insert(up, at: 0)
                    above = hangsOff[up]
                }
                seats[part] = Seat(
                    node: node,
                    toLocal: (carried * rest.parentTurn).inverse,
                    lined: mine * rest.turn,
                    moved: abs(simd_dot(mine.vector, carried.vector)) < 0.99999,
                    position: node.simdPosition, scale: node.simdScale,
                    parentSize: max(rest.parentSize, 1e-6), feeds: feeds
                )
            }
            for child in node.childNodes { walk(child, carried: mine) }
        }
        walk(top, carried: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1))
        return seats
    }

    /// One clip, as animations for the other model's nodes. `loops` says the clip is a
    /// loop: a loop holds a lined-up limb in place even when the clip does not move it.
    static func tracks(_ clip: Lent.Clip, loops: Bool, seats: [Part: Seat]) -> [(node: SCNNode, channels: [CAKeyframeAnimation])] {
        var made: [(node: SCNNode, channels: [CAKeyframeAnimation])] = []
        for part in Part.allCases {
            guard let seat = seats[part] else { continue }
            var channels: [CAKeyframeAnimation] = []

            // Turns: its own, after those of any part above that the model lacks.
            let turning = seat.feeds.compactMap { clip.turns[$0] }
            if let base = turning.first {
                var last: simd_quatf?
                var values: [NSValue] = []
                for index in base.times.indices {
                    var turn = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
                    for keys in turning where keys.values.count == base.values.count { turn = turn * keys.values[index] }
                    var local = simd_normalize(seat.toLocal * turn * seat.lined)
                    // A turn and its negative are the same turn, but not to whoever blends them.
                    if let last, simd_dot(last.vector, local.vector) < 0 { local = simd_quatf(vector: -local.vector) }
                    last = local
                    values.append(boxed(local))
                }
                channels.append(channel("orientation", base.times, values, clip.length))
            } else if loops, seat.moved {
                let held = boxed(simd_normalize(seat.toLocal * seat.lined))
                channels.append(channel("orientation", [0, 1], [held, held], clip.length))
            }

            // Only his root and hips are moved. Anything else would stretch him.
            if part == .root || part == .hips {
                let moving = seat.feeds.compactMap { clip.moves[$0] }
                if let base = moving.first {
                    let values = base.times.indices.map { index -> NSValue in
                        var move = simd_float3(repeating: 0)
                        for keys in moving where keys.values.count == base.values.count { move += keys.values[index] }
                        let local = seat.position + seat.toLocal.act(move) / seat.parentSize
                        return NSValue(scnVector3: SCNVector3(local))
                    }
                    channels.append(channel("position", base.times, values, clip.length))
                }
            }

            // A squash or a stretch, along whichever of the node's axes is nearest.
            let growing = (part == .hips ? seat.feeds : [part]).compactMap { clip.sizes[$0] }
            if let base = growing.first {
                let axes = (0..<3).map { nearestAxis(to: seat.lined.act(unit($0))) }
                let values = base.times.indices.map { index -> NSValue in
                    var size = simd_float3(repeating: 1)
                    for keys in growing where keys.values.count == base.values.count { size *= keys.values[index] }
                    let local = simd_float3(size[axes[0]], size[axes[1]], size[axes[2]]) * seat.scale
                    return NSValue(scnVector3: SCNVector3(local))
                }
                channels.append(channel("scale", base.times, values, clip.length))
            }

            if !channels.isEmpty { made.append((seat.node, channels)) }
        }
        return made
    }

    static func unit(_ axis: Int) -> simd_float3 {
        axis == 0 ? simd_float3(1, 0, 0) : axis == 1 ? simd_float3(0, 1, 0) : simd_float3(0, 0, 1)
    }

    /// Which of x, y and z a direction is nearest to, either way along it.
    static func nearestAxis(to direction: simd_float3) -> Int {
        let size = simd_abs(direction)
        return size.x >= size.y && size.x >= size.z ? 0 : size.y >= size.z ? 1 : 2
    }

    private static func boxed(_ turn: simd_quatf) -> NSValue {
        NSValue(scnVector4: SCNVector4(turn.imag.x, turn.imag.y, turn.imag.z, turn.real))
    }

    private static func channel(_ property: String, _ times: [Double], _ values: [NSValue], _ length: Double) -> CAKeyframeAnimation {
        let made = CAKeyframeAnimation(keyPath: property)
        made.values = values
        made.keyTimes = times.map { NSNumber(value: $0) }
        made.duration = length
        made.calculationMode = .linear
        return made
    }
}
