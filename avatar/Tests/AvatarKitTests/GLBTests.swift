import Foundation
import ImageIO
import SceneKit
import Testing
import UniformTypeIdentifiers
@testable import AvatarKit

// A GLB is what most 3D model makers on the web hand out, and SceneKit cannot open one.
// These tests build small GLB files in memory, so no file from anybody is kept here.

/// Builds a GLB: the list of what is in it, and the numbers, packed as the format asks.
private struct Pack {
    var bin = Data()
    var views: [[String: Any]] = []
    var accessors: [[String: Any]] = []

    mutating func view(_ bytes: Data) -> Int {
        while bin.count % 4 != 0 { bin.append(0) }
        views.append(["buffer": 0, "byteOffset": bin.count, "byteLength": bytes.count])
        bin.append(bytes)
        return views.count - 1
    }

    private mutating func accessor(_ bytes: Data, kind: Int, count: Int, type: String) -> Int {
        let view = view(bytes)
        accessors.append(["bufferView": view, "componentType": kind, "count": count, "type": type])
        return accessors.count - 1
    }

    private static let sizes = ["SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16]

    mutating func floats(_ values: [Float], _ type: String) -> Int {
        accessor(values.withUnsafeBufferPointer { Data(buffer: $0) }, kind: 5126, count: values.count / Self.sizes[type]!, type: type)
    }
    mutating func shorts(_ values: [UInt16], _ type: String) -> Int {
        accessor(values.withUnsafeBufferPointer { Data(buffer: $0) }, kind: 5123, count: values.count / Self.sizes[type]!, type: type)
    }
    mutating func bytes(_ values: [UInt8], _ type: String) -> Int {
        accessor(Data(values), kind: 5121, count: values.count / Self.sizes[type]!, type: type)
    }

    func glb(_ json: [String: Any]) throws -> Data {
        var all = json
        all["asset"] = ["version": "2.0"]
        all["buffers"] = [["byteLength": bin.count]]
        all["bufferViews"] = views
        all["accessors"] = accessors
        var text = try JSONSerialization.data(withJSONObject: all)
        while text.count % 4 != 0 { text.append(0x20) }
        var body = bin
        while body.count % 4 != 0 { body.append(0) }
        return Self.wrap(text: text, body: body)
    }

    static func wrap(text: Data, body: Data) -> Data {
        var out = Data()
        func put(_ number: Int) { withUnsafeBytes(of: UInt32(number).littleEndian) { out.append(contentsOf: $0) } }
        put(0x4654_6C67); put(2); put(12 + 8 + text.count + 8 + body.count)
        put(text.count); put(0x4E4F_534A); out.append(text)
        put(body.count); put(0x004E_4942); out.append(body)
        return out
    }
}

/// A ribbon two bones tall, made the way a Mixamo model often comes: its points are in
/// centimetres and off to one side, and its bones sit under an armature a hundredth the
/// size. So on screen it is 2 tall and 0.2 wide, standing on the middle.
private func ribbon(
    material: [String: Any] = ["pbrMetallicRoughness": ["baseColorFactor": [1, 0.5, 0, 1]], "doubleSided": true],
    more: (inout Pack, inout [String: Any]) -> Void = { _, _ in }
) throws -> Data {
    var pack = Pack()
    let places = pack.floats([-10, 0, 0, 10, 0, 0, -10, 100, 0, 10, 100, 0, -10, 200, 0, 10, 200, 0], "VEC3")
    let across = pack.floats([0, 1, 1, 1, 0, 0.5, 1, 0.5, 0, 0, 1, 0], "VEC2")
    let corners = pack.shorts([0, 1, 2, 1, 3, 2, 2, 3, 4, 3, 5, 4], "SCALAR")
    let bones = pack.bytes([0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0], "VEC4")
    let pulls = pack.floats([1, 0, 0, 0, 1, 0, 0, 0, 0.5, 0.5, 0, 0, 0.5, 0.5, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0], "VEC4")
    let binds = pack.floats(
        [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, -100, 0, 1,
         1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, -150, 0, 1], "MAT4")
    var json: [String: Any] = [
        "scene": 0,
        "scenes": [["nodes": [0, 3]]],
        "nodes": [
            ["name": "Armature", "children": [1], "scale": [0.01, 0.01, 0.01]],
            ["name": "mixamorig:Hips", "children": [2], "translation": [0, 100, 0]],
            ["name": "mixamorig:Spine", "translation": [0, 50, 0]],
            ["name": "Body", "mesh": 0, "skin": 0, "translation": [500, 0, 0]],
        ],
        "meshes": [[
            "name": "ribbon",
            "primitives": [[
                "attributes": ["POSITION": places, "TEXCOORD_0": across, "JOINTS_0": bones, "WEIGHTS_0": pulls],
                "indices": corners, "material": 0,
            ]],
        ]],
        "materials": [material],
        "skins": [["joints": [1, 2], "inverseBindMatrices": binds]],
    ]
    more(&pack, &json)
    return try pack.glb(json)
}

private func skinned(in scene: SCNScene) -> SCNNode? {
    var found: SCNNode?
    scene.rootNode.enumerateHierarchy { node, stop in
        if node.skinner != nil { found = node; stop.pointee = true }
    }
    return found
}

private func png(red: CGFloat, green: CGFloat, blue: CGFloat) -> Data {
    let context = CGContext(
        data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(red: red, green: green, blue: blue, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
    let out = NSMutableData()
    let to = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(to, context.makeImage()!, nil)
    CGImageDestinationFinalize(to)
    return out as Data
}

// MARK: What is read

@Test func aGLBIsReadIntoAScene() throws {
    let scene = try GLB.read(ribbon()).scene
    let hips = try #require(scene.rootNode.childNode(withName: "mixamorig:Hips", recursively: true))
    let spine = try #require(scene.rootNode.childNode(withName: "mixamorig:Spine", recursively: true))
    #expect(spine.parent === hips)
    #expect(hips.parent?.name == "Armature")

    let body = try #require(skinned(in: scene))
    let skinner = try #require(body.skinner)
    #expect(skinner.bones.map(\.name) == ["mixamorig:Hips", "mixamorig:Spine"])
    let geometry = try #require(body.geometry)
    #expect(geometry.sources(for: .vertex).first?.vectorCount == 6)
    #expect(geometry.sources(for: .texcoord).first?.vectorCount == 6)
    #expect(geometry.elements.first?.primitiveCount == 4)
    // The file gives no normals, so they are worked out from the triangles.
    #expect(geometry.sources(for: .normal).first?.vectorCount == 6)
}

@Test func aSkinnedShapeIsTheSizeItShows() throws {
    // In the file the ribbon is 200 tall and its node is far off to one side. Its bones
    // are what place it, and they make it 2 tall on the middle.
    let scene = try GLB.read(ribbon()).scene
    let body = try #require(skinned(in: scene))
    let (low, high) = body.boundingBox
    #expect(abs(Double(high.y - low.y) - 2) < 0.001)
    #expect(abs(Double(high.x - low.x) - 0.2) < 0.001)
    #expect(abs(Double(low.x + high.x)) < 0.001)
    #expect(simd_length(body.simdWorldPosition) < 0.001)

    // As it comes, every bone leaves the shape where it is.
    let skinner = try #require(body.skinner)
    let binds = try #require(skinner.boneInverseBindTransforms)
    #expect(binds.count == 2)
    for (bone, bind) in zip(skinner.bones, binds) {
        let still = bone.simdWorldTransform * simd_float4x4(bind.scnMatrix4Value)
        for column in 0..<4 {
            #expect(simd_distance(still[column], matrix_identity_float4x4[column]) < 0.001)
        }
    }
}

@Test func aShapeWithNoSkinStaysWithItsNode() throws {
    var pack = Pack()
    let places = pack.floats([0, 0, 0, 1, 0, 0, 0, 1, 0], "VEC3")
    let data = try pack.glb([
        "scenes": [["nodes": [0]]],
        "nodes": [["name": "Sign", "mesh": 0, "translation": [3, 0, 0]]],
        "meshes": [["primitives": [["attributes": ["POSITION": places]]]]],
    ])
    let scene = try GLB.read(data).scene
    let sign = try #require(scene.rootNode.childNode(withName: "Sign", recursively: true))
    var shape: SCNNode?
    sign.enumerateHierarchy { node, _ in if node.geometry != nil { shape = node } }
    let found = try #require(shape)
    #expect(abs(Double(found.simdWorldPosition.x) - 3) < 0.001)
    // With no list of corners, the points are taken three at a time.
    #expect(found.geometry?.elements.first?.primitiveCount == 1)
}

@Test func theMaterialTakesItsColourAndSides() throws {
    let scene = try GLB.read(ribbon()).scene
    let material = try #require(skinned(in: scene)?.geometry?.firstMaterial)
    #expect(material.isDoubleSided)
    let colour = try #require(material.diffuse.contents as? NSColor)
    #expect(abs(colour.redComponent - 1) < 0.01)
    #expect(abs(colour.greenComponent - 0.5) < 0.01)
    #expect(abs(colour.blueComponent) < 0.01)
}

@Test func aPictureInsideTheFileIsUsed() throws {
    let data = try ribbon(material: ["pbrMetallicRoughness": ["baseColorTexture": ["index": 0]]]) { pack, json in
        let view = pack.view(png(red: 0, green: 1, blue: 0))
        json["images"] = [["bufferView": view, "mimeType": "image/png"]]
        json["textures"] = [["source": 0]]
    }
    let material = try #require(skinned(in: GLB.read(data).scene)?.geometry?.firstMaterial)
    let contents = try #require(material.diffuse.contents)
    let picture = contents as! CGImage
    #expect(picture.width == 4 && picture.height == 4)
}

@Test func aPictureKeptInAnotherFileIsNeverOpened() throws {
    // The model does not get to say which files on this Mac are read.
    let data = try ribbon(material: ["pbrMetallicRoughness": ["baseColorTexture": ["index": 0]]]) { _, json in
        json["images"] = [["uri": "/etc/hosts"], ["uri": "file:///etc/hosts"], ["uri": "../secret.png"]]
        json["textures"] = [["source": 0], ["source": 1], ["source": 2]]
    }
    let read = try GLB.read(data)
    let material = try #require(skinned(in: read.scene)?.geometry?.firstMaterial)
    #expect(!(material.diffuse.contents is URL) && !(material.diffuse.contents is String))
    #expect(material.diffuse.contents == nil || material.diffuse.contents is NSColor)
    #expect(read.notes.contains { $0.contains("picture") })
}

// MARK: What is turned down

@Test func aFileThatIsNotGLBIsTurnedDown() {
    #expect(throws: GLB.Problem.notGLB) { try GLB.read(Data("hello there, I am not a model".utf8)) }
    #expect(throws: GLB.Problem.notGLB) { try GLB.read(Data()) }
}

@Test func aFileCutShortIsTurnedDown() throws {
    let whole = try ribbon()
    for keep in [12, 20, 200, whole.count - 40] {
        #expect(throws: GLB.Problem.self) { try GLB.read(whole.prefix(keep)) }
    }
}

@Test func numbersThatPointOutsideTheFileAreTurnedDown() throws {
    // A list of points said to be longer than the file.
    let long = try ribbon { pack, _ in pack.accessors[0]["count"] = 1_000_000 }
    #expect(throws: GLB.Problem.self) { try GLB.read(long) }
    // A place in the file that is past its end, or before its start.
    let past = try ribbon { pack, _ in pack.views[0]["byteOffset"] = 1 << 40 }
    #expect(throws: GLB.Problem.self) { try GLB.read(past) }
    let before = try ribbon { pack, _ in pack.views[0]["byteOffset"] = -8 }
    #expect(throws: GLB.Problem.self) { try GLB.read(before) }
    // A corner that is not one of the points.
    let corner = try ribbon { pack, _ in
        pack.bin.replaceSubrange(pack.views[2]["byteOffset"] as! Int..<(pack.views[2]["byteOffset"] as! Int) + 2, with: [0xFF, 0x7F])
    }
    #expect(throws: GLB.Problem.self) { try GLB.read(corner) }
}

@Test func nodesThatGoRoundInACircleDoNotHangIt() throws {
    let data = try ribbon { _, json in
        var nodes = json["nodes"] as! [[String: Any]]
        nodes[2]["children"] = [1, 2, 99, -1]
        json["nodes"] = nodes
    }
    let scene = try GLB.read(data).scene
    let spine = try #require(scene.rootNode.childNode(withName: "mixamorig:Spine", recursively: true))
    #expect(spine.childNodes.isEmpty)
}

@Test func aBoneThatIsNotThereLeavesTheShapeWithNoSkin() throws {
    let data = try ribbon { _, json in json["skins"] = [["joints": [1, 44]]] }
    let read = try GLB.read(data)
    #expect(skinned(in: read.scene) == nil)
    #expect(!read.notes.isEmpty)
}

@Test func aPackedFileSaysWhatToDo() throws {
    let data = try ribbon { _, json in json["extensionsRequired"] = ["KHR_draco_mesh_compression"] }
    #expect {
        try GLB.read(data)
    } throws: { error in
        (error as? GLB.Problem)?.errorDescription?.contains("without compression") == true
    }
}

// MARK: The whole way

@MainActor @Test func aGLBWithNoClipsBorrowsTheBuiltInOnes() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("glb-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("ribbon.glb")
    try ribbon().write(to: file)
    let blob = Bundle.module.url(forResource: "Fixtures", withExtension: nil)!.appendingPathComponent("blob.usdz")

    let model = try AvatarModel(contentsOf: file, borrowing: blob)
    #expect(model.clipNames.contains("idle"))
    #expect(model.borrowed?.bones[.hips] == "mixamorig:Hips")
    // Two tall and a fifth as wide, made one unit tall.
    #expect(abs(Double(model.extent.y) - 1) < 0.01)
    #expect(abs(Double(model.extent.x) - 0.1) < 0.01)
}

@MainActor @Test func aBrokenGLBSaysSoInPlainWords() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("glb-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("broken.glb")
    try Data("not a model".utf8).write(to: file)
    #expect {
        _ = try AvatarModel(contentsOf: file)
    } throws: { error in
        (error as? AvatarModel.Problem)?.errorDescription?.contains("could not be read") == true
    }
}
