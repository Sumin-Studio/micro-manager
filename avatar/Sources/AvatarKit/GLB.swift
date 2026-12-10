import Foundation
import ImageIO
import SceneKit

/// Reads a GLB file: the one-file kind of glTF 2.0. It is what most 3D model makers on
/// the web hand out, and SceneKit cannot open one.
///
/// What is read: the nodes and their names, shapes made of triangles, the skin (the bones,
/// and how much each one pulls each point), and the material's colours and pictures.
///
/// What is left out: animation (a model like this borrows the built-in clips, see
/// Borrow.swift), cameras, lights, shapes that morph, and anything the file keeps
/// outside itself.
///
/// The file comes from anybody, so nothing in it is trusted. Every place it points to is
/// checked to be inside the file before it is read, a bad file is turned down with a
/// reason, and it never gets to name another file to open.
public enum GLB {
    public enum Problem: Error, LocalizedError, Equatable {
        case notGLB
        case damaged(String)
        case notSupported(String)
        case tooBig(String)

        public var errorDescription: String? {
            switch self {
            case .notGLB: return "It is not a GLB file."
            case .damaged(let what): return "The file is damaged: \(what)"
            case .notSupported(let what): return what
            case .tooBig(let what): return "It is too big: \(what)"
            }
        }
    }

    public struct Read {
        public let scene: SCNScene
        /// What was left out, in plain words.
        public let notes: [String]
    }

    public static func isGLB(_ url: URL) -> Bool { url.pathExtension.lowercased() == "glb" }

    /// The most that is read. A pet is small on screen: more than this is a mistake.
    static let mostBytes = 200 << 20
    static let mostPoints = 2_000_000
    static let mostNodes = 20_000
    /// Pictures wider than this are made smaller as they are read.
    static let widestPicture = 2048

    public static func read(contentsOf url: URL) throws -> Read {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int ?? 0
        guard size <= mostBytes else { throw Problem.tooBig("the file is over \(mostBytes >> 20) MB.") }
        let data: Data
        do { data = try Data(contentsOf: url) } catch { throw Problem.damaged(error.localizedDescription) }
        return try read(data)
    }

    public static func read(_ data: Data) throws -> Read {
        guard data.count <= mostBytes else { throw Problem.tooBig("the file is over \(mostBytes >> 20) MB.") }
        let bytes = [UInt8](data)
        func word(_ at: Int) -> Int? {
            guard at >= 0, at + 4 <= bytes.count else { return nil }
            return Int(bytes[at]) | Int(bytes[at + 1]) << 8 | Int(bytes[at + 2]) << 16 | Int(bytes[at + 3]) << 24
        }
        guard word(0) == 0x4654_6C67 else { throw Problem.notGLB }
        guard let version = word(4), version == 2 else {
            throw Problem.notSupported("It is an old kind of GLB. Export it again as glTF 2.0.")
        }

        // The file is a list of what is in it, as JSON, then the numbers themselves.
        var json: Data?
        var numbers: Range<Int>?
        var at = 12
        while at < bytes.count {
            guard let length = word(at), let kind = word(at + 4) else { throw Problem.damaged("it is cut short.") }
            let start = at + 8
            guard length <= bytes.count - start else { throw Problem.damaged("it is cut short.") }
            if kind == 0x4E4F_534A, json == nil { json = Data(bytes[start..<start + length]) }
            if kind == 0x004E_4942, numbers == nil { numbers = start..<start + length }
            at = start + length
        }
        guard let json else { throw Problem.damaged("it has no list of what is in it.") }
        let file: File
        do { file = try JSONDecoder().decode(File.self, from: json) } catch {
            throw Problem.damaged("its list of what is in it cannot be read.")
        }

        for needed in file.extensionsRequired ?? [] where needed.contains("draco") || needed.contains("meshopt") {
            throw Problem.notSupported("Its shapes are packed small (\(needed)), which is not read. Export it again without compression.")
        }
        var build = Build(file: file, bytes: bytes, numbers: numbers)
        return try build.scene()
    }
}

// MARK: The list of what is in the file

private struct File: Decodable {
    struct Scene: Decodable { var nodes: [Int]? }
    struct Node: Decodable {
        var name: String?
        var children: [Int]?
        var mesh: Int?
        var skin: Int?
        var matrix: [Float]?
        var translation: [Float]?
        var rotation: [Float]?
        var scale: [Float]?
    }
    struct Mesh: Decodable {
        struct Primitive: Decodable {
            var attributes: [String: Int]
            var indices: Int?
            var material: Int?
            var mode: Int?
        }
        var name: String?
        var primitives: [Primitive]
    }
    struct Accessor: Decodable {
        struct Sparse: Decodable {}
        var bufferView: Int?
        var byteOffset: Int?
        var componentType: Int
        var normalized: Bool?
        var count: Int
        var type: String
        var sparse: Sparse?
    }
    struct View: Decodable {
        var buffer: Int
        var byteOffset: Int?
        var byteLength: Int
        var byteStride: Int?
    }
    struct Buffer: Decodable { var uri: String? }
    struct Use: Decodable { var index: Int }
    struct Material: Decodable {
        struct Surface: Decodable {
            var baseColorFactor: [Float]?
            var baseColorTexture: Use?
            var metallicFactor: Float?
            var roughnessFactor: Float?
            var metallicRoughnessTexture: Use?
        }
        var name: String?
        var pbrMetallicRoughness: Surface?
        var normalTexture: Use?
        var emissiveTexture: Use?
        var emissiveFactor: [Float]?
        var doubleSided: Bool?
    }
    struct Texture: Decodable { var source: Int?; var sampler: Int? }
    struct Picture: Decodable { var bufferView: Int?; var uri: String? }
    struct Sampler: Decodable { var wrapS: Int?; var wrapT: Int? }
    struct Skin: Decodable {
        var joints: [Int]
        var inverseBindMatrices: Int?
    }

    var extensionsRequired: [String]?
    var scene: Int?
    var scenes: [Scene]?
    var nodes: [Node]?
    var meshes: [Mesh]?
    var accessors: [Accessor]?
    var bufferViews: [View]?
    var buffers: [Buffer]?
    var materials: [Material]?
    var textures: [Texture]?
    var images: [Picture]?
    var samplers: [Sampler]?
    var skins: [Skin]?
}

// MARK: Building the scene

private struct Build {
    let file: File
    let bytes: [UInt8]
    /// Where the numbers are in the file.
    let numbers: Range<Int>?

    private var nodes: [SCNNode] = []
    private var pictures: [Int: CGImage] = [:]
    private var materials: [Int: SCNMaterial] = [:]
    private var notes: [String] = []

    init(file: File, bytes: [UInt8], numbers: Range<Int>?) {
        self.file = file
        self.bytes = bytes
        self.numbers = numbers
    }

    private mutating func note(_ words: String) {
        if !notes.contains(words) { notes.append(words) }
    }

    mutating func scene() throws -> GLB.Read {
        let listed = file.nodes ?? []
        guard listed.count <= GLB.mostNodes else { throw GLB.Problem.tooBig("it has \(listed.count) nodes.") }
        let scene = SCNScene()
        nodes = listed.map(Self.node)

        // Who is under whom. A node has one parent, and nothing is its own ancestor.
        var parent = [Int?](repeating: nil, count: listed.count)
        for (index, one) in listed.enumerated() {
            for child in one.children ?? [] {
                guard nodes.indices.contains(child), child != index, parent[child] == nil else { continue }
                var up: Int? = index
                var circle = false
                while let above = up {
                    if above == child { circle = true; break }
                    up = parent[above]
                }
                guard !circle else { continue }
                parent[child] = index
                nodes[index].addChildNode(nodes[child])
            }
        }

        // What the file shows. A bone left out of that still needs a place to stand.
        var shown = Set<Int>()
        let scenes = file.scenes ?? []
        let picked = scenes.indices.contains(file.scene ?? 0) ? scenes[file.scene ?? 0].nodes : nil
        for top in picked ?? Array(listed.indices) where nodes.indices.contains(top) && parent[top] == nil {
            if shown.insert(top).inserted { scene.rootNode.addChildNode(nodes[top]) }
        }
        for skin in file.skins ?? [] {
            for joint in skin.joints where nodes.indices.contains(joint) {
                var top = joint
                while let above = parent[top] { top = above }
                if shown.insert(top).inserted { scene.rootNode.addChildNode(nodes[top]) }
            }
        }

        // The shapes. One with a skin is placed by its bones alone, so it goes at the top.
        // One without stays with its node.
        var points = 0
        for (index, one) in listed.enumerated() {
            guard let number = one.mesh, let mesh = file.meshes.flatMap({ $0.indices.contains(number) ? $0[number] : nil }) else { continue }
            guard nodes[index].parent != nil else { continue }
            var skin: Bones?
            if let number = one.skin { skin = try bones(of: number) }
            for primitive in mesh.primitives {
                guard let shape = try shape(primitive, skin: skin, points: &points) else { continue }
                shape.name = mesh.name ?? one.name
                if shape.skinner != nil { scene.rootNode.addChildNode(shape) } else { nodes[index].addChildNode(shape) }
            }
        }
        return GLB.Read(scene: scene, notes: notes)
    }

    private static func node(_ one: File.Node) -> SCNNode {
        let node = SCNNode()
        node.name = one.name
        func usable(_ values: [Float]?, _ count: Int) -> [Float]? {
            guard let values, values.count == count, values.allSatisfy(\.isFinite) else { return nil }
            return values
        }
        if let m = usable(one.matrix, 16) {
            node.simdTransform = simd_float4x4(
                simd_float4(m[0], m[1], m[2], m[3]), simd_float4(m[4], m[5], m[6], m[7]),
                simd_float4(m[8], m[9], m[10], m[11]), simd_float4(m[12], m[13], m[14], m[15]))
            return node
        }
        if let t = usable(one.translation, 3) { node.simdPosition = simd_float3(t[0], t[1], t[2]) }
        if let r = usable(one.rotation, 4) {
            let turn = simd_quatf(ix: r[0], iy: r[1], iz: r[2], r: r[3])
            if simd_length(turn) > 0.0001 { node.simdOrientation = simd_normalize(turn) }
        }
        if let s = usable(one.scale, 3) { node.simdScale = simd_float3(s[0], s[1], s[2]) }
        return node
    }

    // MARK: Numbers

    private struct Layout {
        var start: Int
        var stride: Int
        var count: Int
        var per: Int
        var kind: Int
        var normalized: Bool
    }

    private static let perType = ["SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16]
    private static let bytesPerKind = [5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4]
    /// A list of corners can be three times the points, and a little more for shapes that share few.
    private static let mostValues = GLB.mostPoints * 6

    /// Where one list of numbers is, checked to lie inside the file from end to end.
    private func layout(_ index: Int, _ type: String) throws -> Layout {
        let bad = GLB.Problem.damaged("a list of numbers points outside the file.")
        guard let accessors = file.accessors, accessors.indices.contains(index) else { throw bad }
        let accessor = accessors[index]
        guard accessor.type == type, let per = Self.perType[type], let width = Self.bytesPerKind[accessor.componentType] else {
            throw GLB.Problem.damaged("a list of numbers is the wrong kind.")
        }
        guard accessor.sparse == nil else {
            throw GLB.Problem.notSupported("It stores its numbers sparsely, which is not read. Export it again as a plain GLB.")
        }
        guard let viewNumber = accessor.bufferView, let views = file.bufferViews, views.indices.contains(viewNumber) else { throw bad }
        let view = views[viewNumber]
        guard view.buffer == 0, let numbers, file.buffers?.first?.uri == nil else {
            throw GLB.Problem.notSupported("It keeps its shapes in another file. Export it again as one GLB file.")
        }
        let size = per * width
        let stride = (view.byteStride ?? 0) == 0 ? size : view.byteStride!
        let count = accessor.count
        guard count >= 0, count <= Self.mostValues else { throw GLB.Problem.tooBig("one of its lists has \(count) numbers.") }
        let offset = view.byteOffset ?? 0, inner = accessor.byteOffset ?? 0, length = view.byteLength
        guard stride >= size, stride <= 1024, offset >= 0, inner >= 0, length >= 0 else { throw bad }
        guard offset <= numbers.count, length <= numbers.count - offset, inner <= length else { throw bad }
        if count > 0 {
            guard (count - 1) * stride + size <= length - inner else { throw bad }
        }
        return Layout(
            start: numbers.lowerBound + offset + inner, stride: stride, count: count, per: per,
            kind: accessor.componentType, normalized: accessor.normalized ?? false)
    }

    /// A list of numbers as decimals. A number that is not one (a NaN) becomes 0.
    private func decimals(_ index: Int, _ type: String) throws -> [Float] {
        let at = try layout(index, type)
        var out = [Float]()
        out.reserveCapacity(at.count * at.per)
        bytes.withUnsafeBytes { raw in
            for item in 0..<at.count {
                let base = at.start + item * at.stride
                for part in 0..<at.per {
                    let value: Float
                    switch at.kind {
                    case 5126: value = raw.loadUnaligned(fromByteOffset: base + part * 4, as: Float.self)
                    case 5125: value = Float(raw.loadUnaligned(fromByteOffset: base + part * 4, as: UInt32.self))
                    case 5123:
                        let whole = Float(raw.loadUnaligned(fromByteOffset: base + part * 2, as: UInt16.self))
                        value = at.normalized ? whole / 65535 : whole
                    case 5122:
                        let whole = Float(raw.loadUnaligned(fromByteOffset: base + part * 2, as: Int16.self))
                        value = at.normalized ? max(whole / 32767, -1) : whole
                    case 5121:
                        let whole = Float(raw[base + part])
                        value = at.normalized ? whole / 255 : whole
                    default:
                        let whole = Float(Int8(bitPattern: raw[base + part]))
                        value = at.normalized ? max(whole / 127, -1) : whole
                    }
                    out.append(value.isFinite ? value : 0)
                }
            }
        }
        return out
    }

    /// A list of whole numbers: corners, or which bones.
    private func wholes(_ index: Int, _ type: String) throws -> [UInt32] {
        let at = try layout(index, type)
        guard [5121, 5123, 5125].contains(at.kind) else { throw GLB.Problem.damaged("a list of numbers is the wrong kind.") }
        var out = [UInt32]()
        out.reserveCapacity(at.count * at.per)
        bytes.withUnsafeBytes { raw in
            for item in 0..<at.count {
                let base = at.start + item * at.stride
                for part in 0..<at.per {
                    switch at.kind {
                    case 5125: out.append(raw.loadUnaligned(fromByteOffset: base + part * 4, as: UInt32.self))
                    case 5123: out.append(UInt32(raw.loadUnaligned(fromByteOffset: base + part * 2, as: UInt16.self)))
                    default: out.append(UInt32(raw[base + part]))
                    }
                }
            }
        }
        return out
    }

    // MARK: Shapes

    private struct Bones {
        var nodes: [SCNNode]
        /// What takes a point from where the file has it to where each bone has it now.
        var pulls: [simd_float4x4]
    }

    private mutating func bones(of number: Int) throws -> Bones? {
        guard let skins = file.skins, skins.indices.contains(number) else { return nil }
        let skin = skins[number]
        guard !skin.joints.isEmpty, skin.joints.allSatisfy({ nodes.indices.contains($0) }) else {
            note("A skin names a bone that is not in the file, so that shape does not bend.")
            return nil
        }
        let found = skin.joints.map { nodes[$0] }
        var binds = [simd_float4x4](repeating: matrix_identity_float4x4, count: found.count)
        if let list = skin.inverseBindMatrices {
            let m = try decimals(list, "MAT4")
            if m.count == found.count * 16 {
                for bone in found.indices {
                    let o = bone * 16
                    binds[bone] = simd_float4x4(
                        simd_float4(m[o], m[o + 1], m[o + 2], m[o + 3]), simd_float4(m[o + 4], m[o + 5], m[o + 6], m[o + 7]),
                        simd_float4(m[o + 8], m[o + 9], m[o + 10], m[o + 11]), simd_float4(m[o + 12], m[o + 13], m[o + 14], m[o + 15]))
                }
            }
        }
        return Bones(nodes: found, pulls: zip(found, binds).map { $0.simdWorldTransform * $1 })
    }

    private mutating func shape(_ primitive: File.Mesh.Primitive, skin: Bones?, points total: inout Int) throws -> SCNNode? {
        guard (primitive.mode ?? 4) == 4 else {
            note("A shape made of lines or dots is left out. Only triangles are read.")
            return nil
        }
        guard let placeList = primitive.attributes["POSITION"] else { return nil }
        var places = try decimals(placeList, "VEC3")
        let count = places.count / 3
        guard count > 0 else { return nil }
        total += count
        guard total <= GLB.mostPoints else { throw GLB.Problem.tooBig("it has over \(GLB.mostPoints) points.") }

        var normals = try primitive.attributes["NORMAL"].map { try decimals($0, "VEC3") } ?? []
        if normals.count != count * 3 { normals = [] }
        var across = try primitive.attributes["TEXCOORD_0"].map { try decimals($0, "VEC2") } ?? []
        if across.count != count * 2 { across = [] }

        var corners: [UInt32]
        if let list = primitive.indices {
            corners = try wholes(list, "SCALAR")
            guard corners.allSatisfy({ $0 < UInt32(count) }) else {
                throw GLB.Problem.damaged("a triangle uses a point that is not there.")
            }
        } else {
            corners = (0..<UInt32(count)).map { $0 }
        }
        corners.removeLast(corners.count % 3)
        guard !corners.isEmpty else { return nil }
        if normals.isEmpty { normals = Self.normals(places: places, corners: corners) }

        // The skin. In the file a point sits where its bones were when it was tied to them,
        // in sizes of the file's own. What shows is where the bones put it now. So the
        // points are moved to where they show, and tied to the bones as they stand: then
        // the shape's size is the size on screen, and the pose it comes in is its rest.
        var which: [UInt16] = []
        var pulls: [Float] = []
        if let skin, let boneList = primitive.attributes["JOINTS_0"], let pullList = primitive.attributes["WEIGHTS_0"] {
            let named = try wholes(boneList, "VEC4")
            let given = try decimals(pullList, "VEC4")
            if named.count == count * 4, given.count == count * 4 {
                let leans = skin.pulls.map { pull -> simd_float3x3 in
                    let turn = simd_float3x3(
                        simd_float3(pull.columns.0.x, pull.columns.0.y, pull.columns.0.z),
                        simd_float3(pull.columns.1.x, pull.columns.1.y, pull.columns.1.z),
                        simd_float3(pull.columns.2.x, pull.columns.2.y, pull.columns.2.z))
                    return abs(simd_determinant(turn)) > 1e-12 ? turn.inverse.transpose : matrix_identity_float3x3
                }
                which = [UInt16](repeating: 0, count: count * 4)
                pulls = [Float](repeating: 0, count: count * 4)
                for point in 0..<count {
                    let place = simd_float4(places[point * 3], places[point * 3 + 1], places[point * 3 + 2], 1)
                    let normal = simd_float3(normals[point * 3], normals[point * 3 + 1], normals[point * 3 + 2])
                    var sum: Float = 0
                    for slot in 0..<4 {
                        let bone = Int(named[point * 4 + slot]), pull = given[point * 4 + slot]
                        guard pull > 0, bone < skin.nodes.count else { continue }
                        which[point * 4 + slot] = UInt16(bone)
                        pulls[point * 4 + slot] = pull
                        sum += pull
                    }
                    // A point no bone pulls goes with the first one.
                    if sum <= 0 { pulls[point * 4] = 1; sum = 1 }
                    var moved = simd_float4()
                    var leaned = simd_float3()
                    for slot in 0..<4 where pulls[point * 4 + slot] > 0 {
                        pulls[point * 4 + slot] /= sum
                        let bone = Int(which[point * 4 + slot])
                        moved += pulls[point * 4 + slot] * (skin.pulls[bone] * place)
                        leaned += pulls[point * 4 + slot] * (leans[bone] * normal)
                    }
                    places[point * 3] = moved.x; places[point * 3 + 1] = moved.y; places[point * 3 + 2] = moved.z
                    let length = simd_length(leaned)
                    if length > 1e-8 {
                        leaned /= length
                        normals[point * 3] = leaned.x; normals[point * 3 + 1] = leaned.y; normals[point * 3 + 2] = leaned.z
                    }
                }
            }
        }
        for value in places.indices where !places[value].isFinite { places[value] = 0 }

        var sources = [
            Self.source(places, .vertex, per: 3, count: count),
            Self.source(normals, .normal, per: 3, count: count),
        ]
        if !across.isEmpty { sources.append(Self.source(across, .texcoord, per: 2, count: count)) }
        let element = SCNGeometryElement(
            data: corners.withUnsafeBufferPointer { Data(buffer: $0) }, primitiveType: .triangles,
            primitiveCount: corners.count / 3, bytesPerIndex: 4)
        let geometry = SCNGeometry(sources: sources, elements: [element])
        geometry.materials = [material(primitive.material)]

        let node = SCNNode(geometry: geometry)
        if let skin, !which.isEmpty {
            let skinner = SCNSkinner(
                baseGeometry: geometry, bones: skin.nodes,
                boneInverseBindTransforms: skin.nodes.map { NSValue(scnMatrix4: SCNMatrix4($0.simdWorldTransform.inverse)) },
                boneWeights: Self.source(pulls, .boneWeights, per: 4, count: count),
                boneIndices: SCNGeometrySource(
                    data: which.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .boneIndices, vectorCount: count,
                    usesFloatComponents: false, componentsPerVector: 4, bytesPerComponent: 2, dataOffset: 0, dataStride: 8))
            // The bone at the top of the skin: the one none of the others is above.
            let all = Set(skin.nodes.map(ObjectIdentifier.init))
            skinner.skeleton = skin.nodes.first { bone in
                var up = bone.parent
                while let above = up {
                    if all.contains(ObjectIdentifier(above)) { return false }
                    up = above.parent
                }
                return true
            }
            node.skinner = skinner
        }
        return node
    }

    private static func source(_ values: [Float], _ what: SCNGeometrySource.Semantic, per: Int, count: Int) -> SCNGeometrySource {
        SCNGeometrySource(
            data: values.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: what, vectorCount: count,
            usesFloatComponents: true, componentsPerVector: per, bytesPerComponent: 4, dataOffset: 0, dataStride: per * 4)
    }

    /// Which way each point faces, from the triangles that meet at it.
    private static func normals(places: [Float], corners: [UInt32]) -> [Float] {
        func place(_ point: UInt32) -> simd_float3 {
            let at = Int(point) * 3
            return simd_float3(places[at], places[at + 1], places[at + 2])
        }
        var sums = [simd_float3](repeating: simd_float3(), count: places.count / 3)
        for triangle in stride(from: 0, to: corners.count, by: 3) {
            let a = corners[triangle], b = corners[triangle + 1], c = corners[triangle + 2]
            let face = simd_cross(place(b) - place(a), place(c) - place(a))
            sums[Int(a)] += face; sums[Int(b)] += face; sums[Int(c)] += face
        }
        var out = [Float]()
        out.reserveCapacity(places.count)
        for sum in sums {
            let length = simd_length(sum)
            let facing = length > 1e-12 && length.isFinite ? sum / length : simd_float3(0, 1, 0)
            out += [facing.x, facing.y, facing.z]
        }
        return out
    }

    // MARK: Materials

    private mutating func material(_ number: Int?) -> SCNMaterial {
        if let number, let kept = materials[number] { return kept }
        let made = SCNMaterial()
        made.lightingModel = .physicallyBased
        guard let number, let listed = file.materials, listed.indices.contains(number) else {
            made.diffuse.contents = NSColor(white: 0.8, alpha: 1)
            made.roughness.contents = NSNumber(value: 0.8)
            made.metalness.contents = NSNumber(value: 0)
            return made
        }
        let one = listed[number]
        made.name = one.name
        made.isDoubleSided = one.doubleSided ?? false

        let surface = one.pbrMetallicRoughness
        let tint = surface?.baseColorFactor.flatMap { $0.count == 4 && $0.allSatisfy(\.isFinite) ? $0 : nil } ?? [1, 1, 1, 1]
        let colour = NSColor(
            srgbRed: CGFloat(tint[0]), green: CGFloat(tint[1]), blue: CGFloat(tint[2]), alpha: CGFloat(tint[3]))
        if put(surface?.baseColorTexture, on: made.diffuse) {
            if tint != [1, 1, 1, 1] { made.multiply.contents = colour }
        } else {
            made.diffuse.contents = colour
        }

        // One picture holds both: how rough in its green, how like metal in its blue.
        let metal = Self.share(surface?.metallicFactor), rough = Self.share(surface?.roughnessFactor)
        if put(surface?.metallicRoughnessTexture, on: made.roughness), put(surface?.metallicRoughnessTexture, on: made.metalness) {
            made.roughness.textureComponents = .green
            made.metalness.textureComponents = .blue
            made.roughness.intensity = rough
            made.metalness.intensity = metal
        } else {
            made.roughness.contents = NSNumber(value: Double(rough))
            made.metalness.contents = NSNumber(value: Double(metal))
        }

        _ = put(one.normalTexture, on: made.normal)
        if put(one.emissiveTexture, on: made.emission) {
            // Shown as it is.
        } else if let glow = one.emissiveFactor, glow.count == 3, glow.allSatisfy(\.isFinite), glow != [0, 0, 0] {
            made.emission.contents = NSColor(srgbRed: CGFloat(glow[0]), green: CGFloat(glow[1]), blue: CGFloat(glow[2]), alpha: 1)
        }
        materials[number] = made
        return made
    }

    /// A number from 0 to 1. With none given it is 1, as the format says.
    private static func share(_ value: Float?) -> CGFloat {
        guard let value, value.isFinite else { return 1 }
        return CGFloat(min(max(value, 0), 1))
    }

    /// Puts a picture from the file on one part of a material. False when there is none to put.
    private mutating func put(_ use: File.Use?, on property: SCNMaterialProperty) -> Bool {
        guard let use, let textures = file.textures, textures.indices.contains(use.index) else { return false }
        let texture = textures[use.index]
        guard let source = texture.source, let picture = picture(source) else { return false }
        property.contents = picture
        property.mipFilter = .linear
        let sampler = texture.sampler.flatMap { number in file.samplers.flatMap { $0.indices.contains(number) ? $0[number] : nil } }
        func wrap(_ mode: Int?) -> SCNWrapMode {
            switch mode {
            case 33071: return .clamp
            case 33648: return .mirror
            default: return .repeat
            }
        }
        property.wrapS = wrap(sampler?.wrapS)
        property.wrapT = wrap(sampler?.wrapT)
        return true
    }

    private mutating func picture(_ number: Int) -> CGImage? {
        if let kept = pictures[number] { return kept }
        guard let images = file.images, images.indices.contains(number) else { return nil }
        let one = images[number]
        var data: Data?
        if let viewNumber = one.bufferView, let views = file.bufferViews, views.indices.contains(viewNumber), let numbers {
            let view = views[viewNumber]
            let offset = view.byteOffset ?? 0
            if view.buffer == 0, offset >= 0, view.byteLength > 0, offset <= numbers.count, view.byteLength <= numbers.count - offset {
                data = Data(bytes[(numbers.lowerBound + offset)..<(numbers.lowerBound + offset + view.byteLength)])
            }
        } else if let uri = one.uri, uri.hasPrefix("data:"), let comma = uri.firstIndex(of: ","), uri[..<comma].hasSuffix(";base64") {
            data = Data(base64Encoded: String(uri[uri.index(after: comma)...]))
        } else if one.uri != nil {
            // The model does not get to say which files on this Mac are opened.
            note("A picture the model keeps in another file is left out. Export it as one GLB file with its pictures inside.")
        }
        guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            if one.uri == nil { note("One of the model's pictures could not be read, so that part is plain.") }
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: GLB.widestPicture,
        ]
        guard let read = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            note("One of the model's pictures could not be read, so that part is plain.")
            return nil
        }
        pictures[number] = read
        return read
    }
}
