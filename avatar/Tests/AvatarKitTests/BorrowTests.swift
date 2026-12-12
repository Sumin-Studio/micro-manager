import Foundation
import QuartzCore
import SceneKit
import Testing
@testable import AvatarKit

// A model somebody else made has no clip list, so it plays the built-in model's clips on
// its own bones. Here the blob stands in for the built-in model, and the stranger for the
// other one: a small person with Mixamo's bone names, arms straight out, some bones
// rolled, no animation. It is built by blender/make_test_stranger.py.

private func fixture(_ name: String) -> URL {
    Bundle.module.url(forResource: "Fixtures", withExtension: nil)!.appendingPathComponent(name)
}

/// A model with its clips at exact moments, and a way to move its clock.
@MainActor
private struct Shown {
    let model: AvatarModel
    let stage = Stage()
    let renderer = SCNRenderer(device: nil, options: nil)

    init(_ file: URL, borrowing lender: URL? = nil) throws {
        model = try AvatarModel(contentsOf: file, exact: true, borrowing: lender)
        stage.scene.rootNode.addChildNode(model.node)
        renderer.scene = stage.scene
        renderer.pointOfView = stage.camera
    }

    func at(_ seconds: Double) {
        SCNTransaction.flush()
        renderer.sceneTime = seconds
        _ = renderer.snapshot(atTime: 0, with: CGSize(width: 32, height: 32), antialiasingMode: .none)
    }

    func bone(_ name: String) throws -> SCNNode { try #require(model.bone(name)).presentation }
    /// Which way a bone faces in the scene, without its size.
    func turn(_ name: String) throws -> simd_quatf { turnOnly(try bone(name).simdWorldTransform) }
    func place(_ name: String) throws -> simd_float3 { try bone(name).simdWorldPosition }
}

private func near(_ a: simd_quatf, _ b: simd_quatf, within: Float = 0.999) -> Bool {
    abs(simd_dot(a.vector, b.vector)) > within
}

private func quat(_ value: Any?) throws -> simd_quatf {
    let boxed = try #require(value as? NSValue).scnVector4Value
    return simd_quatf(ix: Float(boxed.x), iy: Float(boxed.y), iz: Float(boxed.z), r: Float(boxed.w))
}

// MARK: The whole way, on real files

@MainActor @Test func aStrangerBorrowsTheBuiltInClips() throws {
    let model = try AvatarModel(contentsOf: fixture("stranger.usdz"), borrowing: fixture("blob.usdz"))
    #expect(model.clipNames == ["blink", "celebrate", "idle", "scold", "walk"])
    let borrowed = try #require(model.borrowed)
    #expect(borrowed.from == "blob.usdz")
    #expect(!borrowed.inOnePiece && !borrowed.noBones)
    #expect(borrowed.bones[.hips] == "mixamorig_Hips")
    #expect(borrowed.bones[.head] == "mixamorig_Head")
    #expect(borrowed.bones[.upperArmL] == "mixamorig_LeftArm")
    #expect(borrowed.bones[.shinR] == "mixamorig_RightLeg")
    // His eyes and head are found by the match, though they are not called eyeL, eyeR and head.
    #expect(model.hasEyes)
    #expect(Set(model.eyeNames) == ["mixamorig_LeftEye", "mixamorig_RightEye"])
    #expect(model.headName == "mixamorig_Head")
    // Having no clip list is not a fault in a model that borrows.
    #expect(model.notes.isEmpty)
    #expect(model.suggestedFacing == nil)
    #expect(model.play("scold") == "scold")
    #expect(model.playOnce("blink"))
    // The marks and lengths come over with the clips.
    #expect(model.length(of: "walk") == (try AvatarModel(contentsOf: fixture("blob.usdz")).length(of: "walk")))
}

@MainActor @Test func aModelWithItsOwnClipListDoesNotBorrow() throws {
    let model = try AvatarModel(contentsOf: fixture("blob.usdz"), borrowing: fixture("stranger.usdz"))
    #expect(model.borrowed == nil)
    #expect(model.clipNames == ["blink", "celebrate", "idle", "scold", "walk"])
    #expect(model.sheet?.source == "blob.blend")
    // Nor does the built-in model borrow from itself.
    #expect(try AvatarModel(contentsOf: fixture("stranger.usdz"), borrowing: fixture("stranger.usdz")).borrowed == nil)
}

@MainActor @Test func aBorrowedTurnIsTheSameTurnInHisSpace() throws {
    let ours = try Shown(fixture("blob.usdz"))
    let theirs = try Shown(fixture("stranger.usdz"), borrowing: fixture("blob.usdz"))
    ours.at(0)
    theirs.at(0)
    let ourRest = try ours.turn("head"), theirRest = try theirs.turn("mixamorig_Head")
    let ourArm = try ours.turn("armL"), theirArm = try theirs.turn("mixamorig_LeftArm")

    ours.model.play("scold")
    theirs.model.play("scold")
    ours.at(4.0 / 24)
    theirs.at(4.0 / 24)
    // Scold: head turned to one side, arms up. Each bone has turned as far, and the same
    // way, as ours, though the stranger's bones sit and are rolled differently.
    let ourTurn = try ours.turn("head") * ourRest.inverse
    let theirTurn = try theirs.turn("mixamorig_Head") * theirRest.inverse
    #expect(ourTurn.angle > 0.3)
    #expect(near(ourTurn, theirTurn))
    let ourLift = try ours.turn("armL") * ourArm.inverse
    let theirLift = try theirs.turn("mixamorig_LeftArm") * theirArm.inverse
    #expect(ourLift.angle > 0.8)
    #expect(near(ourLift, theirLift))
    // What the clip does not key stays as it was.
    #expect(near(try theirs.turn("mixamorig_LeftUpLeg"), turnOnly(try #require(theirs.model.bone("mixamorig_LeftUpLeg")).simdWorldTransform)))
}

@MainActor @Test func aHopLiftsHimByTheSameShareOfHisSize() throws {
    let ours = try Shown(fixture("blob.usdz"))
    let theirs = try Shown(fixture("stranger.usdz"), borrowing: fixture("blob.usdz"))
    ours.at(0)
    theirs.at(0)
    let ourFloor = try ours.place("root").y, theirFloor = try theirs.place("mixamorig_Hips").y

    ours.model.play("celebrate")
    theirs.model.play("celebrate")
    ours.at(0.5)
    theirs.at(0.5)
    // The top of the hop. Each model is one unit across its longest side, so the same
    // height in the scene is the same share of him.
    let ourHop = try ours.place("root").y - ourFloor
    let theirHop = try theirs.place("mixamorig_Hips").y - theirFloor
    #expect(ourHop > 0.1)
    #expect(abs(ourHop - theirHop) < 0.005)
    // The blob's body is stretched upward there by a tenth, and so are the stranger's hips,
    // along whichever of their own axes points up.
    let grown = try theirs.bone("mixamorig_Hips").simdScale
    #expect(abs(simd_reduce_max(grown) - 1.1) < 0.01)
    #expect(abs(simd_reduce_min(grown) - 0.94) < 0.01)
    let up = Borrow.nearestAxis(to: try theirs.turn("mixamorig_Hips").inverse.act(simd_float3(0, 1, 0)))
    #expect(abs(grown[up] - 1.1) < 0.01)

    theirs.at(1.0)
    #expect(abs(try theirs.place("mixamorig_Hips").y - theirFloor) < 0.005)
}

@MainActor @Test func aModelWithNoBonesMovesInOnePiece() throws {
    // A plain box, saved the way any model is.
    let scene = SCNScene()
    let box = SCNNode(geometry: SCNBox(width: 1, height: 2, length: 1, chamferRadius: 0))
    box.name = "Cube"
    scene.rootNode.addChildNode(box)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("borrow-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("box.scn")
    #expect(scene.write(to: file, options: nil, delegate: nil, progressHandler: nil))

    let shown = try Shown(file, borrowing: fixture("blob.usdz"))
    let borrowed = try #require(shown.model.borrowed)
    #expect(borrowed.inOnePiece && borrowed.noBones)
    #expect(borrowed.match.summary == "No bones to match.")
    // Only the clips that move the whole of him are kept. For the rest the app's own motion plays.
    #expect(shown.model.clipNames == ["celebrate", "idle", "walk"])
    #expect(!shown.model.hasEyes)

    let cube = try #require(shown.model.node.childNode(withName: "Cube", recursively: true))
    shown.at(0)
    let floor = cube.presentation.simdWorldPosition.y
    shown.model.play("celebrate")
    shown.at(0.5)
    #expect(cube.presentation.simdWorldPosition.y - floor > 0.1)
    shown.at(1.0)
    #expect(abs(cube.presentation.simdWorldPosition.y - floor) < 0.005)
}

// MARK: The sums, on skeletons made here

/// A skinned scrap of mesh, so that the nodes count as bones.
@MainActor
private func skinned(_ bones: [SCNNode], under top: SCNNode) {
    let corners = [SCNVector3(0, 0, 0), SCNVector3(1, 0, 0), SCNVector3(0, 1, 0)]
    let mesh = SCNGeometry(sources: [SCNGeometrySource(vertices: corners)],
                           elements: [SCNGeometryElement(indices: [UInt8(0), 1, 2], primitiveType: .triangles)])
    let weights = SCNGeometrySource(
        data: Data(bytes: [Float](repeating: 1, count: 3), count: 12), semantic: .boneWeights,
        vectorCount: 3, usesFloatComponents: true, componentsPerVector: 1, bytesPerComponent: 4,
        dataOffset: 0, dataStride: 4)
    let indices = SCNGeometrySource(
        data: Data([UInt8(0), 0, 0]), semantic: .boneIndices,
        vectorCount: 3, usesFloatComponents: false, componentsPerVector: 1, bytesPerComponent: 1,
        dataOffset: 0, dataStride: 1)
    let holder = SCNNode(geometry: mesh)
    holder.name = "Mesh"
    holder.skinner = SCNSkinner(
        baseGeometry: mesh, bones: bones,
        boneInverseBindTransforms: bones.map { _ in NSValue(scnMatrix4: SCNMatrix4Identity) },
        boneWeights: weights, boneIndices: indices)
    top.addChildNode(holder)
}

@MainActor
private func bone(_ name: String, at place: simd_float3, under parent: SCNNode, turned: simd_quatf? = nil) -> SCNNode {
    let made = SCNNode()
    made.name = name
    made.simdPosition = place
    if let turned { made.simdOrientation = turned }
    parent.addChildNode(made)
    return made
}

private let still = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)

@MainActor @Test func anArmHeldStraightOutIsLinedUpWithOurs() throws {
    // Hips, and a left arm of two bones that sticks straight out to his left, with its
    // own axes turned about for good measure.
    let top = SCNNode()
    let hips = bone("Hips", at: simd_float3(0, 1, 0), under: top)
    let rolled = simd_quatf(angle: 1.1, axis: simd_normalize(simd_float3(0.3, 1, 0.2)))
    let arm = bone("Arm.L", at: simd_float3(0.2, 0.4, 0), under: hips, turned: rolled)
    let fore = bone("Arm.L.001", at: rolled.inverse.act(simd_float3(0.3, 0, 0)), under: arm)
    skinned([hips, arm, fore], under: top)

    let skeleton = Skeleton(under: top, in: top)
    #expect(skeleton.part(of: arm) == .upperArmL)
    #expect(skeleton.part(of: fore) == .pawL)
    let out = try #require(skeleton.direction(of: .upperArmL))
    #expect(simd_distance(out, simd_float3(1, 0, 0)) < 1e-4)
    // The forearm has nothing below it, so it has no direction of its own.
    #expect(skeleton.direction(of: .pawL) == nil)

    // Ours hangs straight down.
    let seats = Borrow.seats(for: skeleton, under: top, directions: [.upperArmL: simd_float3(0, -1, 0)])
    let seat = try #require(seats[.upperArmL])
    #expect(seat.moved)
    #expect(try #require(seats[.pawL]).moved == false)
    #expect(try #require(seats[.hips]).moved == false)

    // A loop that does not key the arm still holds it down. A one-shot leaves it to the loop.
    let idle = Lent.Clip(name: "idle", length: 2)
    let tracks = Borrow.tracks(idle, loops: true, seats: seats)
    #expect(tracks.count == 1)
    let held = try #require(tracks.first { $0.node === arm }?.channels.first)
    #expect(held.keyPath == "orientation")
    arm.simdOrientation = try quat(held.values?.first)
    let now = fore.simdConvertPosition(simd_float3(repeating: 0), to: top) - arm.simdConvertPosition(simd_float3(repeating: 0), to: top)
    #expect(simd_distance(simd_normalize(now), simd_float3(0, -1, 0)) < 1e-4)
    #expect(Borrow.tracks(idle, loops: false, seats: seats).isEmpty)

    // Lifted a quarter turn forward from there by a clip, it points to his front.
    arm.simdOrientation = rolled
    var point = Lent.Clip(name: "point", length: 1)
    let lift = simd_quatf(angle: -.pi / 2, axis: simd_float3(1, 0, 0))
    point.turns[.upperArmL] = .init(times: [0, 1], values: [still, lift])
    let pointing = try #require(Borrow.tracks(point, loops: false, seats: seats).first { $0.node === arm }?.channels.first)
    arm.simdOrientation = try quat(pointing.values?.last)
    let ahead = fore.simdConvertPosition(simd_float3(repeating: 0), to: top) - arm.simdConvertPosition(simd_float3(repeating: 0), to: top)
    #expect(simd_distance(simd_normalize(ahead), simd_float3(0, 0, 1)) < 1e-4)
}

@MainActor @Test func aMissingPartHandsItsTurnToTheNextOneDown() throws {
    // Hips and a head, with no spine, chest or neck between them, and no root.
    let top = SCNNode()
    let hips = bone("Hips", at: simd_float3(0, 1, 0), under: top, turned: simd_quatf(angle: 0.7, axis: simd_float3(0, 0, 1)))
    let head = bone("Head", at: simd_float3(0, 0.5, 0), under: hips, turned: simd_quatf(angle: -0.4, axis: simd_float3(1, 0, 0)))
    skinned([hips, head], under: top)
    let skeleton = Skeleton(under: top, in: top)
    let seats = Borrow.seats(for: skeleton, under: top, directions: [:])
    #expect(try #require(seats[.head]).feeds == [.spine, .chest, .neck, .head])
    #expect(try #require(seats[.hips]).feeds == [.root, .hips])

    let rest = turnOnly(head.simdConvertTransform(matrix_identity_float4x4, to: top))
    var nod = Lent.Clip(name: "nod", length: 1)
    let neck = simd_quatf(angle: 0.2, axis: simd_float3(1, 0, 0))
    let own = simd_quatf(angle: 0.1, axis: simd_float3(0, 1, 0))
    nod.turns[.neck] = .init(times: [0, 1], values: [still, neck])
    nod.turns[.head] = .init(times: [0, 1], values: [still, own])
    // His root's move goes to his hips, on top of their own.
    nod.moves[.root] = .init(times: [0, 1], values: [simd_float3(repeating: 0), simd_float3(0, 0.25, 0)])
    nod.moves[.hips] = .init(times: [0, 1], values: [simd_float3(repeating: 0), simd_float3(0.5, 0, 0)])
    // Moving any other part would stretch him, so it is left out.
    nod.moves[.head] = .init(times: [0, 1], values: [simd_float3(repeating: 0), simd_float3(0, 1, 0)])

    let tracks = Borrow.tracks(nod, loops: false, seats: seats)
    let turning = try #require(tracks.first { $0.node === head }?.channels)
    #expect(turning.map(\.keyPath) == ["orientation"])
    head.simdOrientation = try quat(turning[0].values?.last)
    let turned = turnOnly(head.simdConvertTransform(matrix_identity_float4x4, to: top)) * rest.inverse
    #expect(near(turned, neck * own, within: 0.99999))

    let moving = try #require(tracks.first { $0.node === hips }?.channels.first { $0.keyPath == "position" })
    let before = hips.simdConvertPosition(simd_float3(repeating: 0), to: top)
    hips.simdPosition = simd_float3(try #require(moving.values?.last as? NSValue).scnVector3Value)
    let moved = hips.simdConvertPosition(simd_float3(repeating: 0), to: top) - before
    #expect(simd_distance(moved, simd_float3(0.5, 0.25, 0)) < 1e-4)
}

@MainActor @Test func theBlobLendsWhatEachPartDoesInHisSpace() throws {
    let lent = try AvatarModel(contentsOf: fixture("blob.usdz"), exact: true).lend()
    #expect(lent.from == "blob.usdz")
    #expect(lent.clips.map(\.name) == ["blink", "celebrate", "idle", "scold", "walk"])
    // The blob's arms are one bone each, so they point at nothing.
    #expect(lent.directions.isEmpty)
    let scold = try #require(lent.clips.first { $0.name == "scold" })
    #expect(Set(scold.turns.keys) == [.head, .upperArmL, .upperArmR])
    // He shakes his head: a turn about his up axis, one way and then the other.
    let shake = try #require(scold.turns[.head])
    let widest = try #require(shake.values.max { $0.angle < $1.angle })
    #expect(abs(widest.angle - 0.5) < 0.02)
    #expect(abs(abs(widest.axis.y) - 1) < 0.01)
    // A hop is straight up, and a share of his size: the blob is 1.0 tall and hops 0.3.
    let hop = try #require(lent.clips.first { $0.name == "celebrate" }?.moves[.root])
    let top = try #require(hop.values.max { $0.y < $1.y })
    #expect(abs(top.x) < 0.001 && abs(top.z) < 0.001)
    #expect(top.y > 0.2 && top.y < 0.35)
    // A blink squashes his eyes from top to bottom, whichever way the eye bones point.
    let shut = try #require(lent.clips.first { $0.name == "blink" }?.sizes[.eyeL]?.values.min { $0.y < $1.y })
    #expect(shut.y < 0.15 && abs(shut.x - 1) < 0.02 && abs(shut.z - 1) < 0.02)
}
