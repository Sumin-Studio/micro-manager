import Foundation

/// A part of him that the built-in animations move. The names follow our own cat.
public enum Part: String, CaseIterable, Sendable {
    case root, hips, spine, chest, neck, head
    case eyeL, eyeR, earL, earR
    case tail1, tail2, tail3
    case upperArmL, upperArmR, pawL, pawR
    case thighL, thighR, shinL, shinR, footL, footR
}

/// Which bone of a model is which part of him, worked out from the bones' names.
///
/// A model made with our own export names its bones our way. Anyone else's names them
/// its own way ("mixamorig_LeftUpLeg", "J_Bip_L_UpperArm", "calf_l", "Arm.L.001"). This
/// reads the words in each name, and where a name could mean two things ("Leg" is the
/// shin in one rig and the thigh in another) it goes by which bone hangs off which.
///
/// It is a best guess and never fails: a part with no bone is simply left out.
public struct BoneMatch: Equatable, Sendable {
    public struct Bone: Equatable, Sendable {
        public var name: String
        /// Where its parent is in the list. Nil at the top.
        public var parent: Int?
        /// How far to his left it sits (below 0: to his right), when that is known. Used
        /// for a bone whose name does not say which side it is on.
        public var across: Double?

        public init(name: String, parent: Int? = nil, across: Double? = nil) {
            self.name = name
            self.parent = parent
            self.across = across
        }
    }

    /// For each part that was found, where its bone is in the list.
    public private(set) var found: [Part: Int] = [:]
    /// The bones named left sit on his right: he is most likely facing away.
    public private(set) var backwards = false
    private let total: Int

    public var missing: [Part] { Part.allCases.filter { found[$0] == nil } }

    // MARK: Words

    /// Parts of a name that are one word in some rigs and two in others.
    private static let joined: [String: [String]] = [
        "upperarm": ["upper", "arm"], "forearm": ["fore", "arm"], "lowerarm": ["lower", "arm"],
        "upleg": ["up", "leg"], "upperleg": ["upper", "leg"], "lowerleg": ["lower", "leg"],
        "foreleg": ["fore", "leg"], "frontleg": ["front", "leg"], "hindleg": ["hind", "leg"],
        "backleg": ["back", "leg"], "rearleg": ["rear", "leg"],
        "forepaw": ["fore", "paw"], "frontpaw": ["front", "paw"], "hindpaw": ["hind", "paw"],
        "backpaw": ["back", "paw"], "rearpaw": ["rear", "paw"],
        "frontfoot": ["front", "foot"], "hindfoot": ["hind", "foot"], "backfoot": ["back", "foot"],
        "headtop": ["head", "top"], "eyelid": ["eye", "lid"], "eyebrow": ["eye", "brow"],
        "eyelash": ["eye", "lash"], "eyeball": ["eye"], "faceeye": ["face", "eye"],
        "toebase": ["toe", "base"], "upperchest": ["upper", "chest"],
        "upperbody": ["upper", "body"], "lowerbody": ["lower", "body"],
    ]

    /// Words that can have a side stuck straight on them: "larm", "eyer".
    private static let sided: Set<String> = [
        "arm", "leg", "hand", "foot", "eye", "ear", "thigh", "shin", "calf", "knee", "elbow",
        "shoulder", "wrist", "ankle", "paw", "toe", "upperarm", "forearm", "lowerarm", "upleg",
        "upperleg", "lowerleg", "clavicle", "collar",
    ]

    /// The words in a bone's name, in small letters: "mixamorig_LeftUpLeg" is
    /// mixamorig, left, up, leg.
    static func words(in name: String) -> [String] {
        var pieces: [String] = []
        var piece: [Character] = []
        let letters = Array(name)
        func close() {
            if !piece.isEmpty { pieces.append(String(piece).lowercased()) }
            piece = []
        }
        for (index, letter) in letters.enumerated() {
            guard letter.isLetter || letter.isNumber else { close(); continue }
            if let last = piece.last {
                let next = index + 1 < letters.count ? letters[index + 1] : " "
                let turnsToNumber = last.isLetter != letter.isLetter
                let capitalAfterSmall = last.isLowercase && letter.isUppercase
                let lastOfCapitals = last.isUppercase && letter.isUppercase && next.isLowercase
                if turnsToNumber || capitalAfterSmall || lastOfCapitals { close() }
            }
            piece.append(letter)
        }
        close()
        return pieces.flatMap(apart)
    }

    private static func apart(_ word: String) -> [String] {
        if let two = joined[word] { return two }
        for side in ["left", "right"] where word.hasPrefix(side) && word.count >= side.count + 2 {
            return [side] + apart(String(word.dropFirst(side.count)))
        }
        if word.count > 2 {
            for side in ["l", "r"] {
                if word.hasPrefix(side), sided.contains(String(word.dropFirst())) {
                    return [side] + apart(String(word.dropFirst()))
                }
                if word.hasSuffix(side), sided.contains(String(word.dropLast())) {
                    return apart(String(word.dropLast())) + [side]
                }
            }
        }
        return [word]
    }

    // MARK: What a name means

    private enum Side { case left, right }

    /// How far down a limb a bone is, as far as its name says.
    private enum Level: Int {
        case collar = 0, upper, plain, lower, end, toe
    }

    private enum Kind: Equatable {
        case root, hips, body, spine, chest, neck, head, eye, ear, tail
        case arm(Level), leg(Level)
    }

    /// Bones that are there to drive other bones, or are too small to matter.
    private static let skipped: Set<String> = [
        "ik", "pole", "target", "ctrl", "control", "controller", "helper", "twist", "roll", "nub",
        "socket", "attach", "attachment", "weapon", "prop", "mch", "org", "wgt", "tweak", "end",
        "thumb", "index", "middle", "ring", "pinky", "pinkie", "little", "finger", "fingers",
        "digit", "claw", "claws", "nail",
        "lid", "brow", "lash", "pupil", "iris", "jaw", "teeth", "tooth", "tongue", "lip", "lips",
        "cheek", "nose", "mouth", "hair", "bang", "bangs", "whisker", "whiskers", "top",
        "skirt", "cloth", "cape", "wing", "wings", "bust", "breast",
    ]

    private static func side(of words: Set<String>) -> Side? {
        let left = !words.isDisjoint(with: ["l", "left", "lft", "lf"])
        let right = !words.isDisjoint(with: ["r", "right", "rgt", "rt"])
        if left == right { return nil }
        return left ? .left : .right
    }

    private static func kind(of words: Set<String>) -> Kind? {
        guard words.isDisjoint(with: skipped) else { return nil }
        func has(_ any: String...) -> Bool { !words.isDisjoint(with: any) }
        let front = has("front", "fore"), hind = has("hind", "back", "rear")
        let upper = has("upper", "up"), lower = has("lower", "low")

        if has("paw", "paws") { return hind ? .leg(.end) : .arm(.end) }
        if has("leg", "thigh", "shin", "calf", "knee", "foot", "feet", "ankle", "toe", "toes", "ball",
               "femur", "tibia", "hoof") {
            // A four-legged animal's front legs do what his arms do.
            if front, has("leg", "foot", "feet") {
                if has("foot", "feet") { return .arm(.end) }
                return .arm(upper ? .upper : lower ? .lower : .plain)
            }
            if has("toe", "toes", "ball") { return .leg(.toe) }
            if has("foot", "feet", "ankle", "hoof") { return .leg(.end) }
            if has("shin", "calf", "knee", "tibia") || lower { return .leg(.lower) }
            if has("thigh", "femur") || upper { return .leg(.upper) }
            return .leg(.plain)
        }
        if has("arm", "hand", "wrist", "palm", "elbow", "shoulder", "clavicle", "collar", "shldr",
               "bicep", "humerus") {
            if has("hand", "wrist", "palm") { return .arm(.end) }
            if has("elbow") || (has("arm") && (lower || has("fore"))) { return .arm(.lower) }
            if has("shoulder", "clavicle", "collar") { return .arm(.collar) }
            if has("bicep", "humerus", "shldr") || upper { return .arm(.upper) }
            return .arm(.plain)
        }
        if has("tail") { return .tail }
        if has("ear", "ears") { return .ear }
        if has("eye", "eyes") { return .eye }
        if has("head", "skull") { return .head }
        if has("neck") { return .neck }
        if has("chest", "ribcage", "ribs", "thorax") { return .chest }
        if has("spine", "abdomen", "belly", "stomach", "waist") { return .spine }
        if has("body") && upper { return .spine }
        if has("hips", "hip", "pelvis") { return .hips }
        if has("body", "torso", "cog", "center", "centre") { return .body }
        if has("root", "master") { return .root }
        return nil
    }

    // MARK: Matching

    public init(bones: [Bone]) {
        total = bones.count
        struct Read {
            var kind: Kind
            var side: Side?
        }
        var read: [Int: Read] = [:]
        for (index, bone) in bones.enumerated() {
            let words = Set(Self.words(in: bone.name))
            guard let kind = Self.kind(of: words) else { continue }
            var side = Self.side(of: words)
            if side == nil, let across = bone.across, abs(across) > 1e-4 { side = across > 0 ? .left : .right }
            read[index] = Read(kind: kind, side: side)
        }

        var depths: [Int: Int] = [:]
        func depth(_ index: Int) -> Int {
            if let known = depths[index] { return known }
            var steps = 0
            var at = bones[index].parent
            // A list that loops back on itself must not hang us.
            while let up = at, steps <= bones.count {
                steps += 1
                at = bones[up].parent
            }
            depths[index] = steps
            return steps
        }
        func under(_ index: Int, _ top: Int) -> Bool {
            var at = bones[index].parent
            var steps = 0
            while let up = at, steps <= bones.count {
                if up == top { return true }
                steps += 1
                at = bones[up].parent
            }
            return false
        }
        /// The bones of a kind, the one nearest the top first.
        func all(_ side: Side? = nil, where fits: (Kind) -> Bool) -> [Int] {
            read.filter { fits($0.value.kind) && (side == nil || $0.value.side == side) }
                .keys.sorted { (depth($0), $0) < (depth($1), $1) }
        }
        func first(_ kind: Kind) -> Int? { all { $0 == kind }.first }

        // His middle.
        let hips = first(.hips) ?? first(.body)
        found[.hips] = hips
        if let root = first(.root), hips.map({ under($0, root) }) ?? true { found[.root] = root }
        var spines = all { $0 == .spine }
        var chests = all { $0 == .chest }
        if let hips {
            // A spine that hangs off his hips is the one to trust, when there is one.
            let below = spines.filter { under($0, hips) }
            if !below.isEmpty { spines = below }
            let chestsBelow = chests.filter { under($0, hips) }
            if !chestsBelow.isEmpty { chests = chestsBelow }
        }
        found[.spine] = spines.first
        if let chest = chests.first {
            found[.chest] = chest
        } else if let low = spines.first, let top = spines.last(where: { under($0, low) }) {
            // With no bone called chest, the top of the spine is his chest.
            found[.chest] = top
        }
        found[.neck] = first(.neck)
        found[.head] = first(.head)

        // A long tail is shared out: its first bone, the middle one and the last.
        let tail = all { $0 == .tail }
        if let start = tail.first {
            let chain = [start] + tail.filter { under($0, start) }
            found[.tail1] = chain[0]
            if chain.count == 2 { found[.tail2] = chain[1] }
            if chain.count >= 3 {
                found[.tail2] = chain[(chain.count - 1) / 2]
                found[.tail3] = chain[chain.count - 1]
            }
        }

        for (side, eye, ear, upperArm, paw, thigh, shin, foot) in [
            (Side.left, Part.eyeL, Part.earL, Part.upperArmL, Part.pawL, Part.thighL, Part.shinL, Part.footL),
            (Side.right, Part.eyeR, Part.earR, Part.upperArmR, Part.pawR, Part.thighR, Part.shinR, Part.footR),
        ] {
            found[eye] = all(side) { $0 == .eye }.first
            found[ear] = all(side) { $0 == .ear }.first

            func arms(_ level: Level) -> [Int] { all(side) { $0 == .arm(level) } }
            func legs(_ level: Level) -> [Int] { all(side) { $0 == .leg(level) } }
            /// The first of these that hangs off `top`, or failing that the first of them.
            func next(_ list: [Int], below top: Int?) -> Int? {
                guard let top else { return list.first }
                return list.first { under($0, top) } ?? list.first { $0 != top }
            }

            let arm = arms(.upper).first ?? arms(.plain).first ?? arms(.collar).first
            found[upperArm] = arm
            if let arm {
                // The forearm if it has one, or the next bone down a plain chain, or the hand.
                found[paw] = next(arms(.lower), below: arm)
                    ?? arms(.plain).first { under($0, arm) }
                    ?? next(arms(.end), below: arm)
            } else {
                found[upperArm] = arms(.lower).first
                found[paw] = found[upperArm].flatMap { next(arms(.end), below: $0) }
            }

            let leg = legs(.upper).first ?? legs(.plain).first
            found[thigh] = leg
            if let leg {
                found[shin] = next(legs(.lower), below: leg) ?? legs(.plain).first { under($0, leg) }
            } else {
                found[thigh] = legs(.lower).first
            }
            found[foot] = next(legs(.end), below: found[shin] ?? found[thigh])
        }

        // Named left but sitting on his right: he is the other way round.
        var votes = 0
        for (left, right) in [(Part.eyeL, Part.eyeR), (.earL, .earR), (.upperArmL, .upperArmR), (.pawL, .pawR),
                              (.thighL, .thighR), (.shinL, .shinR), (.footL, .footR)] {
            guard let l = found[left], let r = found[right],
                  let lx = bones[l].across, let rx = bones[r].across, abs(lx - rx) > 1e-4,
                  // Only a side that came from the name can disagree with where the bone is.
                  Self.side(of: Set(Self.words(in: bones[l].name))) != nil,
                  Self.side(of: Set(Self.words(in: bones[r].name))) != nil else { continue }
            votes += lx > rx ? 1 : -1
        }
        backwards = votes < 0
    }

    // MARK: In words

    private static let groups: [(parts: [Part], one: String, all: String)] = [
        ([.root], "root", "root"), ([.hips], "hips", "hips"), ([.spine], "spine", "spine"),
        ([.chest], "chest", "chest"), ([.neck], "neck", "neck"), ([.head], "head", "head"),
        ([.eyeL, .eyeR], "eye", "eyes"), ([.earL, .earR], "ear", "ears"),
        ([.tail1, .tail2, .tail3], "tail", "tail"),
        ([.upperArmL, .upperArmR], "upper arm", "upper arms"), ([.pawL, .pawR], "paw", "paws"),
        ([.thighL, .thighR], "thigh", "thighs"), ([.shinL, .shinR], "shin", "shins"),
        ([.footL, .footR], "foot", "feet"),
    ]

    private func named(_ wanted: Bool) -> [String] {
        var words: [String] = []
        for group in Self.groups {
            let fits = group.parts.filter { (found[$0] != nil) == wanted }
            if group.parts.count == 2 {
                if fits.count == 2 { words.append(group.all) }
                else if let only = fits.first { words.append((only == group.parts[0] ? "left " : "right ") + group.one) }
            } else if group.parts.count == 3 {
                // A tail counts as found with any of it, and as missing with none of it.
                if wanted ? !fits.isEmpty : fits.count == 3 { words.append(group.all) }
            } else if !fits.isEmpty {
                words.append(group.all)
            }
        }
        return words
    }

    /// One or two sentences for whoever picked the model.
    public var summary: String {
        if total == 0 { return "No bones to match." }
        if found.isEmpty { return "None of the bones have a name the app knows." }
        var said = "Matched \(found.count) of \(Part.allCases.count) parts: \(named(true).joined(separator: ", "))."
        let without = named(false)
        if !without.isEmpty { said += " No match for: \(without.joined(separator: ", "))." }
        return said
    }
}
