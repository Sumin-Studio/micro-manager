import Foundation
import SceneKit
import Testing
@testable import AvatarKit

// The fixture is the throwaway blob: built by blender/make_test_blob.py, exported by
// blender/export_avatar.py. It has idle, walk, scold, celebrate and blink.

private func fixture(_ name: String) -> URL {
    Bundle.module.url(forResource: "Fixtures", withExtension: nil)!.appendingPathComponent(name)
}

// MARK: The list

@Test func theListHasEveryClipOnce() {
    #expect(ClipList.names.count == 30)
    #expect(Set(ClipList.names).count == 30)
    #expect(ClipList.oneShots == ["gulp", "blink", "greet", "happy", "surprised", "annoyed", "listening", "box", "notice",
                                  "emerge", "retreat", "point", "present"])
    // Every stand-in is itself on the list, and is a loop.
    for entry in ClipList.all {
        if let other = entry.standIn { #expect(ClipList.entry(other)?.loops == true) }
    }
}

@Test func aMissingClipFallsBackStepByStep() {
    #expect(ClipList.resolve("carry", in: ["carry", "walk", "idle"]) == "carry")
    #expect(ClipList.resolve("carry", in: ["walk", "idle"]) == "walk")
    #expect(ClipList.resolve("carry", in: ["work", "idle"]) == "work")
    #expect(ClipList.resolve("carry", in: ["idle"]) == "idle")
    #expect(ClipList.resolve("carry", in: []) == nil)
    #expect(ClipList.resolve("suspicious", in: ["watch", "idle"]) == "watch")
    #expect(ClipList.resolve("close", in: ["alert", "idle"]) == "alert")
    #expect(ClipList.resolve("stroll", in: ["walk", "idle"]) == "walk")
    #expect(ClipList.resolve("wait", in: ["watch", "idle"]) == "watch")
    // A one-shot has no stand-in: it is skipped.
    #expect(ClipList.resolve("gulp", in: ["idle", "blink"]) == nil)
    #expect(ClipList.resolve("not on the list", in: ["idle"]) == nil)
}

@Test func coverageSaysWhatIsThereAndWhatStandsIn() {
    let coverage = Coverage(available: ["idle", "walk", "blink", "wobble"])
    #expect(coverage.found == 3)
    #expect(coverage.wanted == 30)
    #expect(coverage.unknown == ["wobble"])
    func status(_ name: String) -> Coverage.Status? { coverage.rows.first { $0.name == name }?.status }
    #expect(status("idle") == .found)
    #expect(status("march") == .standIn("walk"))
    #expect(status("scold") == .standIn("idle"))
    #expect(status("gulp") == .missing)
    #expect(coverage.summary.hasPrefix("3 of 30 clips."))
    #expect(coverage.summary.contains("Not on the list: wobble."))
    #expect(Coverage(available: []).rows.allSatisfy { $0.status == .missing })
}

// MARK: The clip list from Blender

@Test func theClipListSaysWhereEachClipIs() throws {
    let sheet = try ClipSheet(data: Data(contentsOf: fixture("blob.clips.json")))
    #expect(sheet.fps == 24)
    #expect(Set(sheet.clips.keys) == ["blink", "celebrate", "idle", "scold", "walk"])
    #expect(sheet.problems.isEmpty)
    let idle = try #require(sheet.seconds(of: "idle"))
    #expect(abs(idle.lowerBound - 37.0 / 24) < 1e-9)
    #expect(abs(idle.upperBound - 85.0 / 24) < 1e-9)
    #expect(sheet.seconds(of: "nope") == nil)
    #expect(ClipSheet.url(beside: URL(fileURLWithPath: "/a/octopus.usdz")).path == "/a/octopus.clips.json")
}

@Test func aBrokenClipListSaysWhatIsWrong() {
    var sheet = ClipSheet(fps: 24, first: 0, last: 50, clips: [
        "idle": .init(start: 1, end: 20),
        "walk": .init(start: 18, end: 30),
        "scold": .init(start: 40, end: 60),
        "blink": .init(start: 35, end: 35),
    ])
    let problems = sheet.problems.joined(separator: " ")
    #expect(problems.contains("“idle” and “walk” overlap"))
    #expect(problems.contains("“scold”") && problems.contains("outside the timeline"))
    #expect(problems.contains("“blink” ends before it starts"))
    sheet.fps = 0
    #expect(sheet.problems.contains { $0.contains("frame rate") })
    #expect(sheet.seconds(of: "idle") == nil)
}

// MARK: The model

/// The blob, with its clips at exact moments, and a way to move its clock.
@MainActor
private struct Shown {
    let model: AvatarModel
    let stage = Stage()
    let renderer = SCNRenderer(device: nil, options: nil)

    init(_ file: URL = fixture("blob.usdz"), tuning: Tuning? = nil) throws {
        model = try AvatarModel(contentsOf: file, exact: true, tuning: tuning)
        stage.scene.rootNode.addChildNode(model.node)
        renderer.scene = stage.scene
        renderer.pointOfView = stage.camera
    }

    /// Draws one frame at `seconds`, so every bone is where it is at that moment.
    func at(_ seconds: Double) {
        SCNTransaction.flush()
        renderer.sceneTime = seconds
        _ = renderer.snapshot(atTime: 0, with: CGSize(width: 32, height: 32), antialiasingMode: .none)
    }

    func bone(_ name: String) throws -> SCNNode { try #require(model.bone(name)).presentation }
    var puff: CGFloat { model.morphers.first?.presentation.morpher?.weight(forTargetAt: 0) ?? -1 }
}

private func turned(_ a: SCNQuaternion, from b: SCNQuaternion) -> Bool {
    abs(a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w) < 0.999
}

@MainActor @Test func theBlobLoadsWithItsFiveClips() throws {
    let model = try AvatarModel(contentsOf: fixture("blob.usdz"))
    #expect(model.clipNames == ["blink", "celebrate", "idle", "scold", "walk"])
    #expect(model.hasEyes)
    #expect(model.notes.isEmpty)
    #expect(model.coverage.found == 5)
    #expect(model.sheet?.source == "blob.blend")
    for name in ["root", "body", "head", "armL", "armR", "eyeL", "eyeR"] { #expect(model.bone(name) != nil) }
    // One unit across its longest side, and centred.
    let (low, high) = model.node.boundingBox
    #expect(abs(max(high.x - low.x, high.y - low.y) - 1) < 0.01)
    #expect(abs(low.x + high.x) < 0.01 && abs(low.y + high.y) < 0.01)
}

@MainActor @Test func playingAsksForTheClipOrItsStandIn() throws {
    let model = try AvatarModel(contentsOf: fixture("blob.usdz"))
    #expect(model.play("walk") == "walk")
    #expect(model.playing == "walk")
    #expect(model.play("march") == "walk")
    #expect(model.play("carry") == "walk")
    #expect(model.play("sleep") == "idle")
    #expect(model.play("close") == "idle")
    #expect(model.playing == "idle")
    #expect(model.playOnce("blink"))
    #expect(!model.playOnce("gulp"))
    #expect(model.playing == "idle")
}

@MainActor @Test func celebrateHopsAndPuffsAtItsMiddle() throws {
    let shown = try Shown()
    shown.at(0)
    let rest = try shown.bone("root").position
    #expect(shown.puff == 0)

    shown.model.play("celebrate")
    shown.at(0.5)   // frame 13 of 25: the top of the hop
    #expect(abs(try shown.bone("root").position.z - rest.z - 0.3) < 0.01)
    #expect(abs(shown.puff - 1) < 0.02)
    #expect(abs(try shown.bone("body").scale.y - 1.1) < 0.01)

    shown.at(1.0)   // and back down, where it started
    #expect(abs(try shown.bone("root").position.z - rest.z) < 0.01)
    #expect(shown.puff < 0.02)
}

@MainActor @Test func aClipLeavesAloneWhatItDoesNotKey() throws {
    let shown = try Shown()
    shown.at(0)
    let armAtRest = try shown.bone("armL").orientation
    let headAtRest = try shown.bone("head").orientation

    // Scold: arms up the whole time, head turning.
    shown.model.play("scold")
    shown.at(4.0 / 24)
    #expect(turned(try shown.bone("armL").orientation, from: armAtRest))
    #expect(turned(try shown.bone("head").orientation, from: headAtRest))

    // Idle does not key the arms: they are at rest, though scold played just before.
    shown.model.play("idle")
    shown.at(12.0 / 24)
    #expect(!turned(try shown.bone("armL").orientation, from: armAtRest))
    #expect(abs(try shown.bone("root").position.z) < 0.01)
}

/// The way the app runs it: on the real clock, one loop fading into the next.
@MainActor @Test func inTheAppOneLoopGivesWayToTheNext() throws {
    let model = try AvatarModel(contentsOf: fixture("blob.usdz"))
    let stage = Stage()
    stage.scene.rootNode.addChildNode(model.node)
    let renderer = SCNRenderer(device: nil, options: nil)
    renderer.scene = stage.scene
    renderer.pointOfView = stage.camera
    /// Draw for this long, as a view on screen would.
    func run(_ seconds: Double) {
        let end = CACurrentMediaTime() + seconds
        repeat {
            SCNTransaction.flush()
            _ = renderer.snapshot(atTime: CACurrentMediaTime(), with: CGSize(width: 32, height: 32), antialiasingMode: .none)
            Thread.sleep(forTimeInterval: 0.01)
        } while CACurrentMediaTime() < end
    }
    let arm = try #require(model.bone("armL"))
    let eye = try #require(model.bone("eyeL"))
    run(0.05)
    let armAtRest = arm.presentation.orientation

    model.play("scold")
    run(0.4)
    #expect(turned(arm.presentation.orientation, from: armAtRest))

    // Idle does not key the arms: once scold has faded out they are at rest.
    model.play("idle")
    run(0.5)
    #expect(!turned(arm.presentation.orientation, from: armAtRest))

    // A one-shot plays, ends, and can be played again.
    for _ in 0..<2 {
        #expect(model.playOnce("blink"))
        run(3.0 / 24)
        #expect(eye.presentation.scale.z < 0.5)
        run(0.4)
        #expect(abs(eye.presentation.scale.z - 1) < 0.01)
    }
}

@MainActor @Test func aBlinkPlaysOnTopOfTheLoop() throws {
    let shown = try Shown()
    shown.model.play("idle")
    shown.at(0)
    #expect(abs(try shown.bone("eyeL").scale.z - 1) < 0.01)

    #expect(shown.model.playOnce("blink"))
    shown.at(3.0 / 24)   // frame 4 of 7: shut
    #expect(abs(try shown.bone("eyeL").scale.z - 0.08) < 0.01)
    #expect(abs(try shown.bone("eyeR").scale.z - 0.08) < 0.01)
    // The loop underneath is still going: a blink only moves the eyes.
    #expect(abs(try shown.bone("body").scale.y - 1) > 0.001)
}

@MainActor @Test func theEyesFollowEvenWhileALoopPlays() throws {
    let shown = try Shown()
    shown.model.play("idle")
    shown.at(0.5)
    let ahead = try shown.bone("eyeL").orientation

    shown.model.look(yaw: 0.45, pitch: 0)
    shown.at(0.5)
    #expect(turned(try shown.bone("eyeL").orientation, from: ahead))
    #expect(turned(try shown.bone("eyeR").orientation, from: ahead))

    shown.model.look(yaw: 0, pitch: 0)
    shown.at(0.5)
    #expect(!turned(try shown.bone("eyeL").orientation, from: ahead))
}

/// The first thing out of Blender: the mesh alone, before any bones or animation.
@MainActor @Test func aModelWithNoAnimationShowsAndHoldsStill() throws {
    let model = try AvatarModel(contentsOf: fixture("still.usdz"))
    #expect(model.clipNames.isEmpty)
    #expect(model.coverage.found == 0)
    #expect(model.play("idle") == nil)
    #expect(model.play("scold") == nil)
    #expect(!model.playOnce("blink"))
    #expect(!model.hasEyes)
    #expect(model.notes.contains { $0.contains("no animation") })
    // Still one unit across and centred, like any other model.
    let (low, high) = model.node.boundingBox
    #expect(abs(max(high.x - low.x, high.y - low.y) - 1) < 0.01)
    model.look(yaw: 0.4, pitch: 0)   // nothing to turn, and nothing goes wrong
}

@MainActor @Test func aModelWithNoClipListPlaysAsOneIdle() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("avatar-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let alone = folder.appendingPathComponent("alone.usdz")
    try FileManager.default.copyItem(at: fixture("blob.usdz"), to: alone)

    let model = try AvatarModel(contentsOf: alone)
    #expect(model.clipNames == ["idle"])
    #expect(model.sheet == nil)
    #expect(model.notes.contains { $0.contains("no clip list") })
    #expect(model.play("scold") == "idle")
}

@MainActor @Test func aClipListFromAnotherExportIsCaught() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("avatar-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let model = folder.appendingPathComponent("stale.usdz")
    try FileManager.default.copyItem(at: fixture("blob.usdz"), to: model)
    // A list that says there is a clip after the model's animation has ended.
    var sheet = try ClipSheet(data: Data(contentsOf: fixture("blob.clips.json")))
    sheet.last = 400
    sheet.clips["watch"] = .init(start: 300, end: 340)
    try JSONEncoder().encode(sheet).write(to: ClipSheet.url(beside: model))

    let loaded = try AvatarModel(contentsOf: model)
    #expect(!loaded.clipNames.contains("watch"))
    #expect(loaded.clipNames.contains("idle"))
    #expect(loaded.notes.contains { $0.contains("“watch” runs past the end") })
}

@MainActor @Test func aFileThatIsNotAModelSaysSo() {
    #expect(throws: AvatarModel.Problem.self) {
        _ = try AvatarModel(contentsOf: fixture("blob.clips.json"))
    }
}

// MARK: Tuning

@Test func tuningWithNoFileIsThePlainNumbers() throws {
    let nowhere = URL(fileURLWithPath: "/nowhere/at/all/octopus.usdz")
    #expect(Tuning.url(beside: nowhere).lastPathComponent == "octopus.tuning.json")
    #expect(Tuning.read(beside: nowhere) == Tuning())
    #expect(Tuning().speed(of: "walk") == 1)
}

@Test func tuningComesBackFromItsFileAsItWent() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("avatar-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let model = folder.appendingPathComponent("octopus.usdz")

    var tuning = Tuning()
    tuning.setSpeed(1.5, of: "walk")
    tuning.setSpeed(1, of: "idle")      // 1 is the plain speed: not worth a line in the file
    tuning.fade = 0.35
    tuning.turn = 40
    try tuning.write(beside: model)

    let back = Tuning.read(beside: model)
    #expect(back == tuning)
    #expect(back.speeds == ["walk": 1.5])
    #expect(back.speed(of: "walk") == 1.5)
}

@Test func aHandEditedTuningIsHeldInsideItsLimitsAndMayLeaveNumbersOut() throws {
    let text = #"{"speeds":{"walk":99,"idle":0},"size":7,"lift":-3}"#
    let read = try JSONDecoder().decode(Tuning.self, from: Data(text.utf8))
    #expect(read.speed(of: "walk") == 4)
    #expect(read.speed(of: "idle") == 0.1)
    #expect(read.size == 1)
    #expect(read.lift == -0.5)
    // Left out of the file: the plain numbers.
    #expect(read.fade == Tuning().fade)
    #expect(read.turn == Tuning().turn)
}

@MainActor @Test func aModelPlaysAtTheSpeedItsTuningSays() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("avatar-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let copy = folder.appendingPathComponent("blob.usdz")
    try FileManager.default.copyItem(at: fixture("blob.usdz"), to: copy)
    try FileManager.default.copyItem(at: fixture("blob.clips.json"), to: folder.appendingPathComponent("blob.clips.json"))
    var tuning = Tuning()
    tuning.setSpeed(2, of: "celebrate")
    try tuning.write(beside: copy)

    // At twice the speed, the top of the hop comes at a quarter of a second, not a half.
    let shown = try Shown(copy)
    #expect(shown.model.tuning.speed(of: "celebrate") == 2)
    #expect(abs((shown.model.length(of: "celebrate") ?? 0) - 1) < 0.001)
    shown.at(0)
    let rest = try shown.bone("root").position
    shown.model.play("celebrate")
    shown.at(0.25)
    #expect(abs(try shown.bone("root").position.z - rest.z - 0.3) < 0.02)

    // And back to the plain speed while it plays.
    shown.model.apply(Tuning())
    shown.at(0.5)
    #expect(abs(try shown.bone("root").position.z - rest.z - 0.3) < 0.02)
}

/// What the Studio's scrubber relies on: with an exact model, a clip is wherever the
/// scene's clock says, however long ago it was started.
@MainActor @Test func anExactClipFollowsTheSceneClock() throws {
    let shown = try Shown()
    shown.model.play("walk")
    shown.at(0.25)
    let early = try shown.bone("armL").orientation
    shown.at(0.6)
    #expect(turned(try shown.bone("armL").orientation, from: early))
    // Five whole loops later it is in the same place, and going back in time works too.
    shown.at(5.25)
    #expect(!turned(try shown.bone("armL").orientation, from: early))
    shown.at(0.25)
    #expect(!turned(try shown.bone("armL").orientation, from: early))
}

// MARK: The rest of the tuning, and the rig

@Test func theNewNumbersAndTheRigComeBackFromTheFile() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("avatar-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let model = folder.appendingPathComponent("octopus.usdz")

    var tuning = Tuning()
    tuning.headAcross = 12
    tuning.leanUp = 4
    tuning.blinks = false
    tuning.blinkEvery = 9
    tuning.sweep = 0.8
    tuning.light = 1200
    tuning.lightAcross = -40
    tuning.rig.eyeL = "Eye.L"
    tuning.rig.head = "Skull"
    tuning.rig.faces = 90
    tuning.rig.uses = ["scold": "Angry_Loop", "idle": "idle"]
    try tuning.write(beside: model)

    let back = Tuning.read(beside: model)
    #expect(back.headAcross == 12 && back.leanUp == 4 && !back.blinks && back.blinkEvery == 9)
    #expect(back.sweep == 0.8 && back.light == 1200 && back.lightAcross == -40)
    #expect(back.rig.eyeL == "Eye.L" && back.rig.eyeR == nil && back.rig.head == "Skull" && back.rig.faces == 90)
    // A clip handed to its own name says nothing, so it is not kept.
    #expect(back.rig.uses == ["scold": "Angry_Loop"])
}

@Test func anOldTuningFileStillReadsAndHasThePlainNewNumbers() throws {
    let text = #"{"fade":0.3,"size":0.5,"speeds":{"walk":1.3},"turn":40,"version":1}"#
    let read = try JSONDecoder().decode(Tuning.self, from: Data(text.utf8))
    #expect(read.fade == 0.3 && read.turn == 40)
    #expect(read.rig == Rig())
    #expect(read.blinks && read.headAcross == 0 && read.light == Tuning().light)
    // Out of range by hand: held.
    let wild = try JSONDecoder().decode(Tuning.self, from: Data(#"{"headAcross":400,"blinkEvery":0,"rig":{"faces":999,"head":""}}"#.utf8))
    #expect(wild.headAcross == 45 && wild.blinkEvery == 1 && wild.rig.faces == 180 && wild.rig.head == nil)
}

@Test func theTwoToneLightComesBackFromTheFileAndIsHeldInside() throws {
    let text = ##"{"toon":true,"toonShadow":"#dcccc0","toonEdge":0.2,"toonSoft":0.05,"lightAcross":-50}"##
    let read = try JSONDecoder().decode(Tuning.self, from: Data(text.utf8))
    #expect(read.toon && read.toonShadow == "DCCCC0" && read.toonEdge == 0.2 && read.toonSoft == 0.05)
    #expect(read.lightAcross == -50)
    // Left out: off, with the plain numbers. Nonsense by hand: held.
    let plain = try JSONDecoder().decode(Tuning.self, from: Data("{}".utf8))
    #expect(!plain.toon && plain.toonShadow == Tuning().toonShadow)
    let wild = try JSONDecoder().decode(Tuning.self, from: Data(#"{"toonShadow":"grey","toonEdge":5,"toonSoft":0}"#.utf8))
    #expect(wild.toonShadow == Tuning().toonShadow && wild.toonEdge == 1 && wild.toonSoft == 0.005)
}

@MainActor @Test func theTwoToneLightGoesOnEveryMaterialAndComesOffAgain() throws {
    var tuning = Tuning()
    tuning.toon = true
    let shown = try Shown(tuning: tuning)
    var materials: [SCNMaterial] = []
    shown.model.node.enumerateHierarchy { node, _ in materials += node.geometry?.materials ?? [] }
    #expect(!materials.isEmpty)
    #expect(materials.allSatisfy { $0.shaderModifiers?[.fragment] != nil })
    tuning.toon = false
    shown.model.apply(tuning)
    #expect(materials.allSatisfy { $0.shaderModifiers == nil })
}

@MainActor @Test func hisHeadFollowsOnTopOfTheLoopOnlyWhenAskedTo() throws {
    // Not asked to: the head is exactly where the clip has it, whatever it is told.
    let plain = try Shown()
    plain.model.play("idle")
    plain.at(0.5)
    let animated = try plain.bone("head").orientation
    plain.model.turnHead(yaw: 0.4, pitch: 0)
    plain.at(0.5)
    #expect(!turned(try plain.bone("head").orientation, from: animated))

    var tuning = Tuning()
    tuning.headAcross = 20
    let shown = try Shown(tuning: tuning)
    #expect(shown.model.headName == "head")
    shown.model.play("idle")
    shown.at(0.5)
    #expect(!turned(try shown.bone("head").orientation, from: animated))

    shown.model.turnHead(yaw: 0.4, pitch: 0)
    shown.at(0.5)
    #expect(turned(try shown.bone("head").orientation, from: animated))

    // Back to straight ahead, and then switched off while the model is in use.
    shown.model.turnHead(yaw: 0, pitch: 0)
    shown.at(0.5)
    #expect(!turned(try shown.bone("head").orientation, from: animated))
    shown.model.turnHead(yaw: 0.4, pitch: 0)
    shown.model.apply(Tuning())
    shown.at(0.5)
    #expect(!turned(try shown.bone("head").orientation, from: animated))
}

@MainActor @Test func theRigCanHandOneOfTheModelsClipsToAnotherName() throws {
    var tuning = Tuning()
    tuning.rig.uses = ["sleep": "celebrate", "greet": "celebrate", "work": "no_such_clip"]
    let shown = try Shown(tuning: tuning)
    #expect(shown.model.ownClips == ["blink", "celebrate", "idle", "scold", "walk"])
    #expect(shown.model.clipNames.contains("sleep") && shown.model.clipNames.contains("greet"))
    #expect(shown.model.play("sleep") == "sleep")
    #expect(shown.model.length(of: "sleep") == shown.model.length(of: "celebrate"))
    // Handed to a clip that plays once, it plays once, on top of the loop.
    #expect(shown.model.playOnce("greet"))
    // Asked for a clip the model does not have: said, and "work" falls back as before.
    #expect(shown.model.notes.contains { $0.contains("no_such_clip") })
    #expect(shown.model.play("work") == "idle")
    let status = shown.model.coverage.rows.first { $0.name == "sleep" }?.status
    #expect(status == .found)
}

@MainActor @Test func theRigCanSayWhichBonesAreHisEyesAndHead() throws {
    var tuning = Tuning()
    tuning.rig.eyeL = "head"          // any bone can be named
    tuning.rig.eyeR = "not_a_bone"
    let shown = try Shown(tuning: tuning)
    #expect(shown.model.eyeNames == ["head"])
    #expect(shown.model.notes.contains { $0.contains("not_a_bone") })
    #expect(shown.model.boneNames.contains("eyeL") && shown.model.boneNames.contains("head"))

    // With nothing said, they are found by name.
    let plain = try Shown()
    #expect(Set(plain.model.eyeNames) == ["eyeL", "eyeR"])
    #expect(plain.model.headName == "head")
}

@MainActor @Test func theRigCanTurnHimToFaceTheFront() throws {
    let plain = try Shown()
    plain.at(0)
    let before = try plain.bone("eyeL").worldPosition

    var tuning = Tuning()
    tuning.rig.faces = 180
    let shown = try Shown(tuning: tuning)
    shown.at(0)
    let after = try shown.bone("eyeL").worldPosition
    // Turned half way round: what was on one side and in front is on the other and behind.
    #expect(abs(after.x + before.x) < 0.01 && abs(after.z + before.z) < 0.01 && abs(after.y - before.y) < 0.01)
}

// MARK: When something lands

/// The blob in a folder of its own, with marks written into its clip list: scold (frames
/// 88 to 104) gets a hit half way and a tap three quarters of the way.
private func blobWithMarks() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("avatarkit-marks-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let model = folder.appendingPathComponent("blob.usdz")
    try FileManager.default.copyItem(at: fixture("blob.usdz"), to: model)
    var sheet = try ClipSheet(data: Data(contentsOf: fixture("blob.clips.json")))
    sheet.clips["scold"]?.marks = ["hit": [96], "tap": [100]]
    try JSONEncoder().encode(sheet).write(to: ClipSheet.url(beside: model))
    return model
}

@Test func theClipListSaysWhereThingsLand() throws {
    let text = """
    {"version": 1, "fps": 24, "first": 0, "last": 60, "clips": {
      "close": {"start": 10, "end": 34, "marks": {"hit": [22], "tap": [16, 28]}},
      "idle": {"start": 40, "end": 60}}}
    """
    let sheet = try ClipSheet(data: Data(text.utf8))
    #expect(sheet.problems.isEmpty)
    #expect(sheet.marks(of: "idle").isEmpty)
    let marks = sheet.marks(of: "close")
    #expect(marks.map(\.kind) == ["tap", "hit", "tap"])
    #expect(marks.map(\.at) == [0.25, 0.5, 0.75])
    #expect(marks.map(\.share) == [0.25, 0.5, 0.75])

    // A mark outside its clip is said, and not used.
    var wrong = sheet
    wrong.clips["close"]?.marks = ["hit": [36]]
    #expect(wrong.problems.contains { $0.contains("hit mark at frame 36") })
    #expect(wrong.marks(of: "close").isEmpty)
}

@MainActor @Test func aModelTellsWhenSomethingLandsAndCanFreezeOnIt() async throws {
    let model = try AvatarModel(contentsOf: blobWithMarks())
    #expect(model.notes.isEmpty)
    #expect(model.marks(of: "scold").map(\.kind) == ["hit", "tap"])
    #expect(model.marks(of: "idle").isEmpty)

    let stage = Stage()
    stage.scene.rootNode.addChildNode(model.node)
    let renderer = SCNRenderer(device: nil, options: nil)
    renderer.scene = stage.scene
    renderer.pointOfView = stage.camera
    /// Draw for this long, as a view on screen would, and let the main thread hear the news.
    func run(_ seconds: Double) async throws {
        let end = CACurrentMediaTime() + seconds
        repeat {
            SCNTransaction.flush()
            _ = renderer.snapshot(atTime: CACurrentMediaTime(), with: CGSize(width: 32, height: 32), antialiasingMode: .none)
            try await Task.sleep(for: .milliseconds(10))
        } while CACurrentMediaTime() < end
    }

    var heard: [String] = []
    model.onMark = { clip, kind in heard.append(clip + " " + kind) }
    try await run(0.05)
    model.play("scold")
    // One loop is two thirds of a second: the hit is a third of a second in, the tap half a second.
    try await run(0.6)
    #expect(heard == ["scold hit", "scold tap"])
    // It comes round again with the loop.
    try await run(0.67)
    #expect(heard == ["scold hit", "scold tap", "scold hit", "scold tap"])

    // The app freezes him on a hit. Frozen, the clip is still on its mark: that must
    // not count as landing again, or he would be frozen again and again and never move on.
    heard = []
    model.onMark = { clip, kind in
        heard.append(clip + " " + kind)
        model.freeze(for: 0.1)
    }
    try await run(1.5)
    // A loop now takes its two thirds of a second and two freezes: about two loops in this time.
    #expect(heard.count >= 3 && heard.count <= 5)
    #expect(Set(heard) == ["scold hit", "scold tap"])
    model.onMark = nil

    // Frozen, his arm stays where it is. Let go, it moves on. (Walking: the arms swing all the time.)
    let arm = try #require(model.bone("armL"))
    model.play("walk")
    try await run(0.3)
    model.freeze(for: 0.3)
    try await run(0.05)
    let held = arm.presentation.orientation
    try await run(0.15)
    #expect(!turned(arm.presentation.orientation, from: held))
    try await run(0.3)
    #expect(turned(arm.presentation.orientation, from: held))
}

@MainActor @Test func anExactModelNeverTellsSoPicturesStayTheSame() async throws {
    let shown = try Shown(try blobWithMarks())
    var heard = 0
    shown.model.onMark = { _, _ in heard += 1 }
    shown.model.play("scold")
    for step in 0...16 { shown.at(Double(step) / 24) }
    try await Task.sleep(for: .milliseconds(50))
    #expect(heard == 0)
    // The marks are still there to be read, for the Studio's timeline.
    #expect(shown.model.marks(of: "scold").count == 2)
}

@MainActor @Test func aFlashTurnsHimWhiteAndPutsHimBack() async throws {
    let model = try AvatarModel(contentsOf: fixture("blob.usdz"))
    var materials: [SCNMaterial] = []
    model.node.enumerateHierarchy { node, _ in materials += node.geometry?.materials ?? [] }
    #expect(!materials.isEmpty)
    let before = materials.map(\.emission.intensity)

    model.flash(0.8, for: 0.1)
    #expect(materials.allSatisfy { abs($0.emission.intensity - 0.8) < 0.001 })
    try await Task.sleep(for: .milliseconds(250))
    #expect(materials.map(\.emission.intensity) == before)
}

@Test func theHitNumbersComeBackFromTheFileAndAreHeld() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("avatarkit-hit-\(UUID().uuidString).json")
    var tuning = Tuning()
    #expect(tuning.hitStop == 0.1 && tuning.frames == 0)
    tuning.hitStop = 0.2
    tuning.hitShake = 0.9
    tuning.hitFlash = 0.1
    tuning.tapShare = 0.5
    tuning.frames = 12
    try tuning.write(to: file)
    #expect(Tuning.read(at: file) == tuning)

    try Data(#"{"hitStop": 9, "hitShake": -1, "tapShare": 7, "frames": 2}"#.utf8).write(to: file)
    let held = Tuning.read(at: file)
    #expect(held.hitStop == 0.4 && held.hitShake == 0 && held.tapShare == 1 && held.frames == 0)
    #expect(held.hitFlash == Tuning().hitFlash)
}

// MARK: Smoke

@Test func theSmokeNumbersComeBackFromTheFileAndAreHeld() throws {
    #expect(!Tuning().smoke)
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("avatarkit-smoke-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: file) }
    var tuning = Tuning()
    tuning.smoke = true
    tuning.smokeRate = 40
    tuning.smokeRise = 0.3
    tuning.smokeSize = 0.01
    tuning.smokeOpacity = 0.5
    tuning.smokeLife = 2
    tuning.smokeDrift = 0.1
    tuning.smokeCurl = 0.6
    tuning.smokeColour = "AABBCC"
    tuning.smokeClips = ["idle"]
    tuning.smokePuff = 0
    tuning.rig.smokeFrom = "Tip"
    tuning.rig.breathFrom = "Mouth"
    try tuning.write(to: file)
    #expect(Tuning.read(at: file) == tuning)

    let text = #"{"smoke": true, "smokeRate": 999, "smokeSize": 0, "smokeOpacity": 3, "smokeLife": 100, "smokeDrift": -9, "smokeColour": "smoky", "smokeClips": ["", "walk"], "rig": {"smokeFrom": ""}}"#
    try Data(text.utf8).write(to: file)
    let held = Tuning.read(at: file)
    #expect(held.smoke && held.smokeRate == 120 && held.smokeSize == 0.002 && held.smokeOpacity == 1)
    #expect(held.smokeLife == 6 && held.smokeDrift == -0.5)
    #expect(held.smokeColour == Tuning().smokeColour && held.smokeClips == ["walk"] && held.rig.smokeFrom == nil)
    // Left out: the plain numbers.
    #expect(held.smokeRise == Tuning().smokeRise && held.smokePuff == Tuning().smokePuff)
}

/// The blob has no cigarette, so its head stands in for the lit end.
private func smoking() -> Tuning {
    var tuning = Tuning()
    tuning.smoke = true
    tuning.rig.smokeFrom = "head"
    tuning.rig.breathFrom = "eyeL"
    return tuning
}

@MainActor @Test func smokeRisesOnlyInItsClipsAndIsHeldFromADragToThePuff() throws {
    let model = try AvatarModel(contentsOf: fixture("blob.usdz"), tuning: smoking())
    #expect(model.notes.isEmpty)
    #expect(model.hasSmoke)
    model.play("idle")
    #expect(model.smokes)
    model.play("walk")
    #expect(!model.smokes)
    model.play("idle")
    #expect(model.smokes)

    // The cigarette at his mouth: none rises until he breathes out.
    model.smokeMark("drag")
    #expect(!model.smokes)
    model.smokeMark("tap")
    #expect(!model.smokes)
    model.smokeMark("puff")
    #expect(model.smokes)
    // A new clip forgets a drag that was never followed by its puff.
    model.smokeMark("drag")
    model.play("walk")
    model.play("idle")
    #expect(model.smokes)

    // Off in the tuning: gone. On again: back.
    model.apply(Tuning())
    #expect(!model.smokes)
    model.apply(smoking())
    #expect(model.smokes)
}

@MainActor @Test func noSmokeWithoutTheTuningOrALitEnd() throws {
    // Off unless the tuning says so.
    var off = smoking()
    off.smoke = false
    let plain = try AvatarModel(contentsOf: fixture("blob.usdz"), tuning: off)
    plain.play("idle")
    #expect(!plain.smokes)

    // On, but the blob has no cig_tip: nothing, and nothing to say, as nothing was named.
    var on = Tuning()
    on.smoke = true
    let bare = try AvatarModel(contentsOf: fixture("blob.usdz"), tuning: on)
    bare.play("idle")
    #expect(!bare.smokes && !bare.hasSmoke)
    #expect(bare.notes.isEmpty)

    // A bone named that is not there is said, once.
    var wrong = on
    wrong.rig.smokeFrom = "Tip"
    let lost = try AvatarModel(contentsOf: fixture("blob.usdz"), tuning: wrong)
    lost.play("idle")
    lost.apply(wrong)
    #expect(!lost.smokes)
    #expect(lost.notes.filter { $0.contains("“Tip”") }.count == 1)
}

@MainActor @Test func withNoStreamOnlyTheBreathIsLeft() throws {
    var tuning = smoking()
    tuning.smokeRate = 0
    let model = try AvatarModel(contentsOf: fixture("blob.usdz"), tuning: tuning)
    model.play("idle")
    #expect(model.hasSmoke && !model.smokes)
    model.smokeMark("drag")
    model.smokeMark("puff")
    #expect(!model.smokes)
}
