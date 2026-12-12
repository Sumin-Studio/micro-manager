import Foundation
import QuartzCore
import SceneKit

/// A 3D character read from a file, with its one long animation cut into named clips.
///
/// The file is a USDZ made by `avatar/blender/export_avatar.py`, with its clip list
/// (`.clips.json`) next to it. See notch-pet/docs/AVATAR.md.
@MainActor
public final class AvatarModel {
    public enum Problem: Error, LocalizedError {
        case cannotRead(String)
        case empty

        public var errorDescription: String? {
            switch self {
            case .cannotRead(let why): return "The model could not be read. \(why)"
            case .empty: return "There is nothing in the model to show."
            }
        }
    }

    /// Add this to a scene. The model is inside it, one unit across its longest side and centred.
    public let node = SCNNode()
    public let url: URL
    public private(set) var sheet: ClipSheet?
    /// Things worth telling whoever made the model, in plain words.
    public private(set) var notes: [String] = []
    /// The loop that is playing now.
    public private(set) var playing: String?

    /// The numbers set by eye: how fast each clip plays, how long a fade takes, and what
    /// the app needs to place him. Read from the file next to the model.
    public private(set) var tuning = Tuning()

    private let holder = SCNNode()
    /// Turns the whole model so that he faces the front (the rig's `faces`).
    private let facing = SCNNode()
    private let exact: Bool
    private var clips: [String: [Player]] = [:]
    /// Each clip as it was cut from the long animation, kept so that it can be lent.
    private var cuts: [String: [(carrier: SCNNode, channels: [CAKeyframeAnimation])]] = [:]
    /// How long each clip is as it was animated, in seconds.
    private var lengths: [String: Double] = [:]
    /// Where things land in each clip.
    private var landings: [String: [ClipSheet.Mark]] = [:]

    /// Called when something lands in a clip that is playing: the clip's name and the
    /// kind of mark ("hit", "tap"). The app freezes him, shakes him and bursts on it.
    /// Not called for an exact model: a picture must not depend on what came before it.
    public var onMark: ((_ clip: String, _ kind: String) -> Void)?
    private var eyes: [Eye] = []

    /// One clip's animation for one node. It is only on the node while it plays: a
    /// stopped animation left on a node goes on holding its last pose.
    private struct Player {
        let node: SCNNode
        let key: String
        let clip: String
        let once: Bool
        let animation: SCNAnimation
    }

    private struct Eye {
        let node: SCNNode
        /// How the eye sits when he looks straight ahead.
        let rest: simd_quatf
        /// Which way the eye's parent faces, in the model's own space.
        let parent: simd_quatf
    }

    /// A turn for one bone that goes on top of whatever clip is playing. SceneKit asks for
    /// it once a frame on its own thread, after the clips have been applied, so it is
    /// kept behind a lock.
    private final class Follow: @unchecked Sendable {
        private let lock = NSLock()
        private var turn = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        func set(_ new: simd_quatf) { lock.lock(); turn = new; lock.unlock() }
        func get() -> simd_quatf { lock.lock(); defer { lock.unlock() }; return turn }
    }

    private var head: SCNNode?
    private var smoke: Smoke?
    private let headFollow = Follow()
    private var headConstraint: SCNConstraint?

    /// How big he is once fitted: his longer side, across or up, is one unit, and his
    /// middle is at the middle of `node`. So his feet are at minus half of `extent.y`.
    public private(set) var extent = SCNVector3(1, 1, 1)

    public var clipNames: Set<String> { Set(clips.keys) }
    /// What the model has for each of the app's clips. A clip of the model's that the rig
    /// hands to one of the app's is not pointed out as a name the app does not know.
    public var coverage: Coverage {
        let handed = Set(tuning.rig.uses.values).subtracting(ClipList.names)
        return Coverage(available: clipNames.subtracting(handed))
    }
    public var hasEyes: Bool { !eyes.isEmpty }
    /// The names of the bones the app found: his eyes, and his head if he has one.
    public private(set) var eyeNames: [String] = []
    public var headName: String? { head?.name }
    /// The clips as the model itself names them, before the rig hands any to the app's names.
    public private(set) var ownClips: [String] = []

    /// Set for a model that plays another model's clips, because it has no clip list of
    /// its own: where the clips came from, and which of its bones took which part.
    public struct Borrowed: Equatable, Sendable {
        /// The file the clips came from.
        public var from: String
        public var match: BoneMatch
        /// It has no bones the app knows as his hips, so the whole of him moves in one piece.
        public var inOnePiece: Bool
        /// It has no bones at all.
        public var noBones: Bool
        /// The bone each part was given to, by the names the model uses.
        public var bones: [Part: String]
    }
    public private(set) var borrowed: Borrowed?
    /// How far to turn him so that he faces the front, when his bones say he faces away
    /// and the rig has not turned him yet. Nil when there is nothing to suggest.
    public private(set) var suggestedFacing: Double?

    /// Every bone in the model, by the name it has in Blender.
    public var boneNames: [String] {
        var names = Set<String>()
        holder.enumerateHierarchy { candidate, _ in
            for bone in candidate.skinner?.bones ?? [] { if let name = bone.name { names.insert(name) } }
        }
        return names.sorted()
    }

    /// `exact` is for pictures and tests, where a clip has to be at an exact moment: the
    /// clips follow the scene's clock, not the wall clock, and do not fade in and out.
    ///
    /// The tuning is read from the file next to the model unless one is handed in.
    ///
    /// `borrowing` is the built-in model. A model with no clip list of its own plays that
    /// one's clips, each on whichever of its bones is that part of him (see Borrow.swift).
    /// `lenderTuning` is the built-in model's own tuning: which way it faces counts.
    public init(
        contentsOf url: URL, exact: Bool = false, tuning given: Tuning? = nil,
        borrowing lender: URL? = nil, lenderTuning: Tuning? = nil
    ) throws {
        self.url = url
        self.exact = exact
        let scene: SCNScene
        do {
            if GLB.isGLB(url) {
                // SceneKit cannot open a GLB, so it is read here (see GLB.swift).
                let read = try GLB.read(contentsOf: url)
                scene = read.scene
                notes += read.notes
            } else {
                scene = try SCNScene(url: url, options: [.checkConsistency: false])
            }
        } catch {
            throw Problem.cannotRead(error.localizedDescription)
        }
        guard !scene.rootNode.childNodes.isEmpty else { throw Problem.empty }
        for child in scene.rootNode.childNodes { holder.addChildNode(child) }
        node.name = "avatar"
        node.addChildNode(facing)
        facing.addChildNode(holder)
        try fit()
        let borrows = lender != nil && lender?.standardizedFileURL != url.standardizedFileURL
            && !FileManager.default.fileExists(atPath: ClipSheet.url(beside: url).path)
        if !borrows { readSheet() }
        tuning = (given ?? Tuning.read(beside: url)).safe
        facing.eulerAngles = SCNVector3(0, tuning.rig.faces * .pi / 180, 0)
        if borrows, let lender {
            borrow(from: lender, tuning: lenderTuning)
        } else {
            cutClips(exact: exact)
        }
        findEyes()
        findHead()
        makeSmoke()
        Toon.apply(tuning, under: holder)
    }

    // MARK: Size

    private func fit() throws {
        let (low, high) = holder.boundingBox
        let width = Double(high.x - low.x), height = Double(high.y - low.y)
        let longest = max(width, height)
        guard longest > 0 else { throw Problem.empty }
        let scale = 1 / longest
        holder.scale = SCNVector3(scale, scale, scale)
        extent = SCNVector3(width * scale, height * scale, Double(high.z - low.z) * scale)
        holder.position = SCNVector3(
            -Double(low.x + high.x) / 2 * scale,
            -Double(low.y + high.y) / 2 * scale,
            -Double(low.z + high.z) / 2 * scale
        )
    }

    // MARK: Clips

    private func readSheet() {
        let beside = ClipSheet.url(beside: url)
        guard let data = try? Data(contentsOf: beside) else {
            notes.append("There is no clip list next to the model (\(beside.lastPathComponent)). Export with export_avatar.py to get one. Until then the whole animation plays as idle.")
            return
        }
        do {
            let read = try ClipSheet(data: data)
            sheet = read
            notes += read.problems
        } catch {
            notes.append("The clip list (\(beside.lastPathComponent)) could not be read, so the whole animation plays as idle.")
        }
    }

    private struct Channel {
        let animation: CAKeyframeAnimation
        /// When its parent group starts, in seconds.
        let offset: Double
    }

    private static func channels(in animation: CAAnimation, offset: Double = 0) -> [Channel] {
        if let group = animation as? CAAnimationGroup {
            return (group.animations ?? []).flatMap { channels(in: $0, offset: offset + group.beginTime) }
        }
        if let keys = animation as? CAKeyframeAnimation { return [Channel(animation: keys, offset: offset)] }
        return []
    }

    private func cutClips(exact: Bool) {
        // Take the long animation off every node that carries one.
        var timelines: [(carrier: SCNNode, channels: [Channel])] = []
        var end = 0.0
        holder.enumerateHierarchy { carrier, _ in
            var found: [Channel] = []
            for key in carrier.animationKeys {
                guard let player = carrier.animationPlayer(forKey: key) else { continue }
                found += Self.channels(in: CAAnimation(scnAnimation: player.animation))
                carrier.removeAnimation(forKey: key)
            }
            for channel in found {
                end = max(end, channel.offset + channel.animation.beginTime + channel.animation.duration)
            }
            if !found.isEmpty { timelines.append((carrier, found)) }
        }
        guard !timelines.isEmpty, end > 0 else {
            notes.append("There is no animation in the model.")
            return
        }

        var spans: [(name: String, from: Double, to: Double, marks: [ClipSheet.Mark])] = []
        if let sheet {
            for name in sheet.clips.keys.sorted() {
                guard let range = sheet.seconds(of: name) else { continue }
                if range.upperBound > end + 0.01 {
                    notes.append("“\(name)” runs past the end of the animation in the model. Export both files again together.")
                    continue
                }
                spans.append((name, range.lowerBound, range.upperBound, sheet.marks(of: name)))
            }
        } else {
            spans = [("idle", 0, end, [])]
        }
        ownClips = spans.map(\.name)

        // The rig can say that one of the app's clips is one of the model's under another
        // name. That clip is then cut a second time, under the app's name.
        for (wanted, own) in tuning.rig.uses.sorted(by: { $0.key < $1.key }) {
            guard let source = spans.first(where: { $0.name == own }) else {
                notes.append("The rig says “\(wanted)” is the model's “\(own)”, and the model has no clip of that name.")
                continue
            }
            spans.removeAll { $0.name == wanted }
            spans.append((wanted, source.from, source.to, source.marks))
        }

        for span in spans {
            let once = ClipList.oneShots.contains(span.name)
            var tracks: [(carrier: SCNNode, channels: [CAKeyframeAnimation])] = []
            for (carrier, channels) in timelines {
                let cut = channels.compactMap {
                    Self.cut($0, from: span.from, to: span.to, on: carrier, onlyWhatMoves: once)
                }
                if !cut.isEmpty { tracks.append((carrier, cut)) }
            }
            cuts[span.name] = tracks
            keep(span.name, length: span.to - span.from, marks: span.marks, tracks: tracks)
        }
    }

    /// Makes one clip ready to play: an animation for every node it moves.
    private func keep(
        _ name: String, length: Double, marks: [ClipSheet.Mark],
        tracks: [(carrier: SCNNode, channels: [CAKeyframeAnimation])]
    ) {
        let once = ClipList.oneShots.contains(name)
        var players: [Player] = []
        for (carrier, channels) in tracks {
            let group = CAAnimationGroup()
            group.animations = channels
            group.duration = length
            let animation = SCNAnimation(caAnimation: group)
            animation.repeatCount = once ? 1 : .greatestFiniteMagnitude
            animation.isRemovedOnCompletion = once
            animation.usesSceneTimeBase = exact
            // The marks ride on one of the clip's animations, so each is told once.
            if players.isEmpty, !exact {
                animation.animationEvents = marks.enumerated().map { tell(of: $1, number: $0, in: name) }
            }
            players.append(Player(node: carrier, key: "clip." + name, clip: name, once: once, animation: animation))
        }
        clips[name] = players
        lengths[name] = length
        landings[name] = marks
    }

    // MARK: Borrowing

    /// What was last lent by each model, so the built-in one is not read again for every
    /// copy of him. Kept by the model's path, its rig and when its two files last changed.
    private static var lentBefore: [String: (stamp: [Date?], lent: Lent)] = [:]

    private static func lent(by lender: URL, tuning: Tuning?) throws -> Lent {
        let rig = (tuning ?? Tuning.read(beside: lender)).safe.rig
        let key = lender.standardizedFileURL.path + "|" + String(describing: rig)
        let stamp = [lender, ClipSheet.url(beside: lender)].map {
            (try? FileManager.default.attributesOfItem(atPath: $0.path))?[.modificationDate] as? Date
        }
        if let kept = lentBefore[key], kept.stamp == stamp { return kept.lent }
        let lent = try AvatarModel(contentsOf: lender, exact: true, tuning: tuning).lend()
        lentBefore[key] = (stamp, lent)
        return lent
    }

    /// The model's clips as what each part of him does in his own space.
    func lend() -> Lent {
        let skeleton = Skeleton(under: holder, in: node)
        var lent = Lent(from: url.lastPathComponent)
        for part in Part.allCases { lent.directions[part] = skeleton.direction(of: part) }
        for name in cuts.keys.sorted() {
            var clip = Lent.Clip(name: name, length: lengths[name] ?? 0, marks: landings[name] ?? [])
            for (carrier, channels) in cuts[name] ?? [] {
                for channel in channels {
                    guard let (bone, property) = Self.target(of: channel.keyPath, on: carrier),
                          let part = skeleton.part(of: bone),
                          let boxed = channel.values, let times = channel.keyTimes else { continue }
                    let numbers = boxed.compactMap(Self.numbers)
                    guard numbers.count == boxed.count, numbers.count == times.count else { continue }
                    let rest = skeleton.rest(of: bone)
                    let moments = times.map(\.doubleValue)
                    switch property {
                    case "orientation":
                        guard numbers.allSatisfy({ $0.count == 4 }) else { continue }
                        let atRest = bone.simdOrientation.inverse
                        clip.turns[part] = .init(times: moments, values: numbers.map {
                            let turn = simd_quatf(ix: Float($0[0]), iy: Float($0[1]), iz: Float($0[2]), r: Float($0[3]))
                            return simd_normalize(rest.parentTurn * turn * atRest * rest.parentTurn.inverse)
                        })
                    case "position":
                        guard numbers.allSatisfy({ $0.count >= 3 }) else { continue }
                        let from = bone.simdPosition
                        clip.moves[part] = .init(times: moments, values: numbers.map {
                            let moved = simd_float3(Float($0[0]), Float($0[1]), Float($0[2])) - from
                            return rest.parentTurn.act(moved) * rest.parentSize
                        })
                    case "scale":
                        guard numbers.allSatisfy({ $0.count >= 3 }) else { continue }
                        let from = bone.simdScale
                        let axes = (0..<3).map { Borrow.nearestAxis(to: rest.turn.act(Borrow.unit($0))) }
                        clip.sizes[part] = .init(times: moments, values: numbers.map {
                            let grown = simd_float3(Float($0[0]), Float($0[1]), Float($0[2])) / from
                            var along = simd_float3(repeating: 1)
                            for axis in 0..<3 { along[axes[axis]] = grown[axis] }
                            return along
                        })
                    default:
                        continue
                    }
                }
            }
            lent.clips.append(clip)
        }
        return lent
    }

    /// Plays another model's clips on this one's bones.
    private func borrow(from lender: URL, tuning lenderTuning: Tuning?) {
        let lent: Lent
        do {
            lent = try Self.lent(by: lender, tuning: lenderTuning)
        } catch {
            notes.append("The built-in animations could not be read, so he has none to borrow. \(error.localizedDescription)")
            readSheet()
            cutClips(exact: exact)
            return
        }
        // Whatever animation the file came with has no clip list, so nobody knows what it is.
        var hadItsOwn = false
        holder.enumerateHierarchy { carrier, _ in
            if !carrier.animationKeys.isEmpty { hadItsOwn = true }
            carrier.removeAllAnimations()
        }
        if hadItsOwn {
            notes.append("The animation that came in the file is not used: with no clip list next to it, the app cannot tell what it is.")
        }

        var skeleton = Skeleton(under: holder, in: node)
        let inOnePiece = skeleton.parts[.hips] == nil
        if inOnePiece { skeleton.stand(wrap(), in: .hips) }
        let seats = Borrow.seats(for: skeleton, under: holder, directions: lent.directions)
        for clip in lent.clips {
            let once = ClipList.oneShots.contains(clip.name)
            let tracks = Borrow.tracks(clip, loops: !once, seats: seats).map { (carrier: $0.node, channels: $0.channels) }
            // A clip that moves nothing he has is left out, so the app's own motion plays.
            if !tracks.isEmpty { keep(clip.name, length: clip.length, marks: clip.marks, tracks: tracks) }
        }

        var bones: [Part: String] = [:]
        for (part, index) in skeleton.match.found { bones[part] = skeleton.bones[index].name ?? "" }
        borrowed = Borrowed(from: lent.from, match: skeleton.match, inOnePiece: inOnePiece,
                            noBones: skeleton.bones.isEmpty, bones: bones)
        if skeleton.match.backwards, tuning.rig.faces == 0 {
            suggestedFacing = 180
            notes.append("His left and right bones are on the wrong sides, so he is most likely facing away. Turn him round on the Studio page.")
        }
    }

    /// Puts everything in the model inside one node that turns about the middle of his
    /// feet, for a model that has to be moved in one piece.
    private func wrap() -> SCNNode {
        let (low, high) = holder.boundingBox
        let feet = SCNVector3((low.x + high.x) / 2, low.y, (low.z + high.z) / 2)
        let whole = SCNNode()
        whole.name = "whole"
        whole.position = feet
        let inside = SCNNode()
        inside.position = SCNVector3(-feet.x, -feet.y, -feet.z)
        for child in holder.childNodes { inside.addChildNode(child) }
        whole.addChildNode(inside)
        holder.addChildNode(whole)
        return whole
    }

    /// SceneKit calls this on its own thread as the clip passes the mark, so it only hands
    /// the news to the main thread.
    private func tell(of mark: ClipSheet.Mark, number: Int, in clip: String) -> SCNAnimationEvent {
        let kind = mark.kind
        return SCNAnimationEvent(keyTime: CGFloat(min(max(mark.share, 0.001), 0.999))) { @Sendable [weak self] _, _, backward in
            guard !backward else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.passed(clip, kind, number) }
            }
        }
    }

    /// When each mark was last said by SceneKit, the last one passed on, and when a
    /// freeze was last let go.
    private var told: [String: Double] = [:]
    private var lastSaid = ""
    private var released = 0.0

    /// A clip that is frozen on its mark is still on it, and SceneKit may say so again:
    /// on every frame while it is frozen, or once more as it is let go. Only the first
    /// time counts. Otherwise a freeze that answers a hit would be asked for again and
    /// again, and he would never move on.
    private func passed(_ clip: String, _ kind: String, _ number: Int) {
        let now = CACurrentMediaTime()
        let key = clip + "#" + String(number)
        let last = told[key]
        told[key] = now
        if held { return }
        if let last, now - last < 0.2 { return }
        if key == lastSaid, now - released < 0.2 { return }
        lastSaid = key
        smoke?.mark(kind)
        onMark?(clip, kind)
    }

    /// Where things land in a clip, in seconds from its start as it was animated.
    public func marks(of name: String) -> [ClipSheet.Mark] {
        clips[name] == nil ? [] : (landings[name] ?? [])
    }

    /// The part of one channel between two moments, as a channel of its own.
    ///
    /// Left out, because it would do nothing but get in the way: a channel that holds the
    /// node at the value it has anyway. That leaves the eye bones free to follow the pointer.
    /// A one-shot keeps only what moves, so it can play on top of the loop.
    private static func cut(
        _ channel: Channel, from: Double, to: Double, on carrier: SCNNode, onlyWhatMoves: Bool
    ) -> CAKeyframeAnimation? {
        let source = channel.animation
        guard let values = source.values, let times = source.keyTimes,
              values.count == times.count, to > from else { return nil }
        let slack = 1e-4
        var picked: [(time: Double, value: Any)] = []
        for (time, value) in zip(times, values) {
            let moment = channel.offset + source.beginTime + time.doubleValue * source.duration
            if moment >= from - slack && moment <= to + slack { picked.append((moment, value)) }
        }
        guard picked.count >= 2 else { return nil }

        let numbers = picked.map { Self.numbers($0.value) }
        let turning = (source.keyPath ?? "").hasSuffix("orientation")
        if let first = numbers[0], numbers.allSatisfy({ $0.map { same($0, first, turning: turning) } ?? false }) {
            if onlyWhatMoves { return nil }
            if let rest = restValue(of: source.keyPath, on: carrier), same(first, rest, turning: turning) { return nil }
        }

        let made = CAKeyframeAnimation(keyPath: source.keyPath)
        made.values = picked.map(\.value)
        made.keyTimes = picked.map { NSNumber(value: min(max(($0.time - from) / (to - from), 0), 1)) }
        made.duration = to - from
        made.calculationMode = .linear
        return made
    }

    /// The numbers in one key of a channel. SceneKit hands a position, a scale and a
    /// rotation back as four numbers boxed up as a rectangle, of all things.
    private static func numbers(_ value: Any) -> [Double]? {
        guard let boxed = value as? NSValue else { return nil }
        let kind = String(cString: boxed.objCType)
        if kind.contains("CGRect") {
            let r = boxed.rectValue
            return [Double(r.origin.x), Double(r.origin.y), Double(r.size.width), Double(r.size.height)]
        }
        if kind.contains("SCNVector3") {
            let v = boxed.scnVector3Value
            return [Double(v.x), Double(v.y), Double(v.z)]
        }
        if kind.contains("SCNVector4") {
            let v = boxed.scnVector4Value
            return [Double(v.x), Double(v.y), Double(v.z), Double(v.w)]
        }
        if let number = boxed as? NSNumber { return [number.doubleValue] }
        return nil
    }

    private static func same(_ a: [Double], _ b: [Double], turning: Bool) -> Bool {
        // Not exact on purpose. Blender's USD export leaves out a change of less than about
        // half a percent, so a bone can come back a hair off where it started (seen: a scale
        // of 1.0049 where Blender itself says 1). Nobody can see that much, and it must not
        // count as moving.
        if turning {
            // A rotation and its negative are the same rotation.
            guard a.count == 4, b.count == 4 else { return false }
            let dot = zip(a, b).reduce(0) { $0 + $1.0 * $1.1 }
            return abs(dot) > 0.9999
        }
        // A position has three numbers that count, however many it was boxed with.
        guard !a.isEmpty, !b.isEmpty else { return false }
        return zip(a, b).allSatisfy { abs($0 - $1) < 0.01 }
    }

    /// The node a channel like "/head.position" moves, and which of its values.
    private static func target(of keyPath: String?, on carrier: SCNNode) -> (node: SCNNode, property: String)? {
        guard let keyPath else { return nil }
        guard keyPath.hasPrefix("/") else { return (carrier, keyPath) }
        guard let dot = keyPath.lastIndex(of: ".") else { return nil }
        let path = keyPath[keyPath.index(after: keyPath.startIndex)..<dot]
        guard let name = path.split(separator: "/").last,
              let found = carrier.childNode(withName: String(name), recursively: true) else { return nil }
        return (found, String(keyPath[keyPath.index(after: dot)...]))
    }

    /// The value the node has with no animation at all, for a channel like "/head.position".
    private static func restValue(of keyPath: String?, on carrier: SCNNode) -> [Double]? {
        guard let (target, property) = target(of: keyPath, on: carrier) else { return nil }
        switch property {
        case "position":
            return [Double(target.position.x), Double(target.position.y), Double(target.position.z)]
        case "scale":
            return [Double(target.scale.x), Double(target.scale.y), Double(target.scale.z)]
        case "eulerAngles":
            return [Double(target.eulerAngles.x), Double(target.eulerAngles.y), Double(target.eulerAngles.z)]
        case "orientation":
            let q = target.orientation
            return [Double(q.x), Double(q.y), Double(q.z), Double(q.w)]
        default:
            if property.hasPrefix("morpher.weights["), let index = Int(property.dropFirst(16).dropLast()) {
                return [Double(target.morpher?.weight(forTargetAt: index) ?? 0)]
            }
            return nil
        }
    }

    // MARK: Playing

    /// Starts a loop, or the clip that stands in for it. Returns the one that plays, or nil
    /// when the model has nothing for it (then he holds still).
    @discardableResult
    public func play(_ name: String) -> String? {
        let next = ClipList.resolve(name, in: clipNames)
        guard next != playing else { return next }
        if let old = playing {
            for player in clips[old] ?? [] {
                player.node.removeAnimation(forKey: player.key, blendOutDuration: exact ? 0 : tuning.fade)
            }
        }
        if let next { start(clips[next] ?? []) }
        playing = next
        smoke?.playing(next)
        return next
    }

    private func start(_ players: [Player]) {
        for player in players {
            // A loop fades into the next one. A one-shot is too short to fade: a blink
            // would hardly close. It starts and ends on the loop's own pose, so it need not.
            let fade = (player.once || exact) ? 0 : tuning.fade
            player.animation.blendInDuration = fade
            player.animation.blendOutDuration = fade
            let running = SCNAnimationPlayer(animation: player.animation)
            running.speed = tuning.speed(of: player.clip)
            player.node.addAnimationPlayer(running, forKey: player.key)
            running.play()
        }
    }

    /// New numbers, taken up at once: a clip that is playing changes speed where it is.
    ///
    /// Not the rig: which bones are his eyes and which clip is which are read once, as
    /// the model is. A change there needs the model read again.
    public func apply(_ new: Tuning) {
        let rig = tuning.rig
        tuning = new.safe
        tuning.rig = rig
        for players in clips.values {
            for player in players {
                player.node.animationPlayer(forKey: player.key)?.speed = tuning.speed(of: player.clip)
            }
        }
        followWithHead()
        if smoke == nil { makeSmoke() } else if !tuning.smoke { stopSmoke() } else { smoke?.apply(tuning) }
        Toon.apply(tuning, under: holder)
    }

    /// How long a clip is as it was animated, in seconds. Nil when the model has no such clip.
    public func length(of name: String) -> Double? {
        clips[name] == nil ? nil : lengths[name]
    }

    /// Plays a clip once, on top of the loop. False when the model has no such clip.
    @discardableResult
    public func playOnce(_ name: String) -> Bool {
        guard let players = clips[name], name != playing else { return false }
        // Asked for again before it has finished: it starts over.
        for player in players { player.node.removeAnimation(forKey: player.key) }
        start(players)
        return true
    }

    /// Takes a one-shot off before it has finished. With an exact model a one-shot stays
    /// on until this is called, so that its time can be moved back and forth.
    public func stopOnce(_ name: String) {
        guard name != playing else { return }
        for player in clips[name] ?? [] { player.node.removeAnimation(forKey: player.key) }
    }

    // MARK: When something lands

    private var freezes = 0
    private var held = false

    /// Holds every clip where it is for a moment, then lets it go on: the hit-stop of a
    /// fighting game. Asked for again before it is over, it holds for the new time.
    public func freeze(for seconds: Double) {
        guard seconds > 0, !exact else { return }
        freezes += 1
        let mine = freezes
        hold(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.freezes == mine else { return }
                self.hold(false)
            }
        }
    }

    private func hold(_ still: Bool) {
        held = still
        if !still { released = CACurrentMediaTime() }
        for players in clips.values {
            for player in players {
                player.node.animationPlayer(forKey: player.key)?.paused = still
            }
        }
    }

    private var flashes = 0
    private var lit: [(material: SCNMaterial, contents: Any?, intensity: CGFloat)] = []

    /// Turns the whole of him white for a moment, eyes and all. `strength` is 0 to 1.
    public func flash(_ strength: Double, for seconds: Double) {
        guard strength > 0, seconds > 0 else { return }
        flashes += 1
        let mine = flashes
        if lit.isEmpty {
            var seen: [SCNMaterial] = []
            holder.enumerateHierarchy { candidate, _ in
                for material in candidate.geometry?.materials ?? [] where !seen.contains(where: { $0 === material }) {
                    seen.append(material)
                }
            }
            lit = seen.map { ($0, $0.emission.contents, $0.emission.intensity) }
        }
        for entry in lit {
            entry.material.emission.contents = CGColor(gray: 1, alpha: 1)
            entry.material.emission.intensity = CGFloat(strength)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.flashes == mine else { return }
                self.unflash()
            }
        }
    }

    private func unflash() {
        for entry in lit {
            entry.material.emission.contents = entry.contents
            entry.material.emission.intensity = entry.intensity
        }
        lit = []
    }

    /// One of the model's bones, by the name it has in Blender.
    public func bone(_ name: String) -> SCNNode? {
        var found: SCNNode?
        holder.enumerateHierarchy { candidate, stop in
            if let bone = candidate.skinner?.bones.first(where: { $0.name == name }) {
                found = bone
                stop.pointee = true
            }
        }
        return found
    }

    /// The meshes that have shape keys.
    public var morphers: [SCNNode] {
        holder.childNodes(passingTest: { candidate, _ in candidate.morpher != nil })
    }

    // MARK: Eyes

    private static func plain(_ name: String?) -> String {
        (name ?? "").lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// The node for a part of him: the one the rig names, or else the one whose name,
    /// without its dots and capitals, is `plain`. A bone wins over a mesh of the same name.
    private func part(named: String?, plain: String) -> SCNNode? {
        var found: SCNNode?
        holder.enumerateHierarchy { candidate, _ in
            let fits = named.map { candidate.name == $0 } ?? (Self.plain(candidate.name) == plain)
            guard fits else { return }
            if found == nil || (found?.geometry != nil && candidate.geometry == nil) { found = candidate }
        }
        return found
    }

    /// The bone a borrowing model gave to a part, for a model whose names are not ours.
    private func matchedBone(_ part: Part) -> SCNNode? {
        borrowed?.bones[part].flatMap { bone($0) }
    }

    private func findEyes() {
        let rig = tuning.rig
        for (named, plain, matched) in [(rig.eyeL, "eyel", Part.eyeL), (rig.eyeR, "eyer", Part.eyeR)] {
            guard let eye = part(named: named, plain: plain) ?? (named == nil ? matchedBone(matched) : nil) else {
                if let named { notes.append("The rig says an eye is the bone “\(named)”, and the model has no bone of that name.") }
                continue
            }
            let parent = eye.parent ?? holder
            let inModel = parent.simdConvertTransform(matrix_identity_float4x4, to: node)
            eyes.append(Eye(node: eye, rest: eye.simdOrientation, parent: Self.turn(of: inModel)))
            eyeNames.append(eye.name ?? "")
        }
        if eyes.isEmpty {
            notes.append("No bones called eyeL and eyeR, so his eyes will not follow the pointer. Say which bones are his eyes on the Studio page.")
        }
    }

    private func findHead() {
        head = part(named: tuning.rig.head, plain: "head") ?? (tuning.rig.head == nil ? matchedBone(.head) : nil)
        if head == nil, let named = tuning.rig.head {
            notes.append("The rig says his head is the bone “\(named)”, and the model has no bone of that name.")
        }
        followWithHead()
    }

    // MARK: Smoke

    /// True when the model has real smoke and it is rising now.
    public var smokes: Bool { smoke?.isRising ?? false }
    /// True when the tuning turns smoke on and the model has a lit end for it.
    public var hasSmoke: Bool { smoke != nil }

    /// Makes the smoke when the tuning turns it on and the model has a lit end for it.
    private func makeSmoke() {
        guard tuning.smoke else { return }
        let rig = tuning.rig
        let tip = part(named: rig.smokeFrom ?? "cig_tip", plain: "")
        if tip == nil, let named = rig.smokeFrom {
            let note = "The rig says smoke comes from the bone “\(named)”, and the model has no bone of that name."
            if !notes.contains(note) { notes.append(note) }
        }
        smoke = Smoke(tip: tip, mouth: part(named: rig.breathFrom ?? "smoke_mouth", plain: ""), under: node, tuning: tuning)
        smoke?.playing(playing)
    }

    /// Tells the smoke of a mark, as the clip would: "drag" holds the stream while the
    /// cigarette is at his mouth, "puff" breathes out and lets it rise again. For pictures,
    /// where an exact model is not told of marks.
    public func smokeMark(_ kind: String) { smoke?.mark(kind) }

    private func stopSmoke() {
        smoke?.remove()
        smoke = nil
    }

    /// Puts the follower on his head when the tuning asks for it, and takes it off when
    /// it does not: with nothing asked for, the bone is left exactly as the clips have it.
    private func followWithHead() {
        guard let head else { return }
        if tuning.headFollows, headConstraint == nil {
            let parent = head.parent ?? holder
            let inModel = Self.turn(of: parent.simdConvertTransform(matrix_identity_float4x4, to: node))
            let follow = headFollow
            let made = SCNTransformConstraint.orientationConstraint(inWorldSpace: false) { @Sendable _, now in
                let animated = simd_quatf(ix: Float(now.x), iy: Float(now.y), iz: Float(now.z), r: Float(now.w))
                let turned = inModel.inverse * follow.get() * inModel * animated
                return SCNQuaternion(turned.imag.x, turned.imag.y, turned.imag.z, turned.real)
            }
            headConstraint = made
            head.constraints = (head.constraints ?? []) + [made]
        } else if !tuning.headFollows, let made = headConstraint {
            head.constraints = (head.constraints ?? []).filter { $0 !== made }
            headConstraint = nil
        }
    }

    /// The rotation in a transform, without its scale.
    private static func turn(of matrix: simd_float4x4) -> simd_quatf {
        let x = simd_normalize(simd_make_float3(matrix.columns.0))
        let y = simd_normalize(simd_make_float3(matrix.columns.1))
        let z = simd_normalize(simd_make_float3(matrix.columns.2))
        return simd_quatf(simd_float3x3(x, y, z))
    }

    /// Turns the eyes. `yaw` is to his left and right, `pitch` up and down, in radians.
    /// A clip that keys the eye bones itself wins while it plays.
    public func look(yaw: Float, pitch: Float) {
        let turn = simd_quatf(angle: yaw, axis: simd_float3(0, 1, 0)) * simd_quatf(angle: pitch, axis: simd_float3(1, 0, 0))
        for eye in eyes {
            eye.node.simdOrientation = eye.parent.inverse * turn * eye.parent * eye.rest
        }
    }

    /// Turns his head, the same way round as `look`, on top of the clip that is playing.
    /// Nothing happens unless the tuning asks for his head to follow.
    public func turnHead(yaw: Float, pitch: Float) {
        headFollow.set(simd_quatf(angle: yaw, axis: simd_float3(0, 1, 0)) * simd_quatf(angle: pitch, axis: simd_float3(1, 0, 0)))
    }
}
