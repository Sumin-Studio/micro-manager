import Foundation
import Testing
@testable import AvatarKit

// A model somebody else made names its bones its own way. These are the names real
// rigs use, written as they come out of a USD export (dots and colons become "_").

/// Bones from a list of "name" or "name < parent" lines, in order.
private func bones(_ lines: [String]) -> [BoneMatch.Bone] {
    var made: [BoneMatch.Bone] = []
    for line in lines {
        let halves = line.components(separatedBy: " < ")
        let parent = halves.count > 1 ? made.firstIndex { $0.name == halves[1] } : nil
        made.append(BoneMatch.Bone(name: halves[0], parent: parent))
    }
    return made
}

private func names(_ match: BoneMatch, in list: [BoneMatch.Bone]) -> [Part: String] {
    match.found.mapValues { list[$0].name }
}

@Test func namesAreCutIntoWords() {
    #expect(BoneMatch.words(in: "mixamorig_LeftUpLeg") == ["mixamorig", "left", "up", "leg"])
    #expect(BoneMatch.words(in: "upper_arm.L") == ["upper", "arm", "l"])
    #expect(BoneMatch.words(in: "eyeL") == ["eye", "l"])
    #expect(BoneMatch.words(in: "J_Bip_L_UpperArm") == ["j", "bip", "l", "upper", "arm"])
    #expect(BoneMatch.words(in: "upperarm_twist_01_l") == ["upper", "arm", "twist", "01", "l"])
    #expect(BoneMatch.words(in: "Bip01 L Forearm") == ["bip", "01", "l", "fore", "arm"])
    #expect(BoneMatch.words(in: "LThigh") == ["l", "thigh"])
    #expect(BoneMatch.words(in: "lefteye") == ["left", "eye"])
    #expect(BoneMatch.words(in: "rightupleg") == ["right", "up", "leg"])
    #expect(BoneMatch.words(in: "tail_1") == ["tail", "1"])
    #expect(BoneMatch.words(in: "HeadTop_End") == ["head", "top", "end"])
}

@Test func ourOwnCatMatchesItself() {
    let cat = bones([
        "root", "hips < root", "spine < hips", "chest < spine", "neck < chest", "head < neck",
        "eyeL < head", "eyeR < head", "ear_L < head", "ear_R < head",
        "upper_arm_L < chest", "paw_L < upper_arm_L", "upper_arm_R < chest", "paw_R < upper_arm_R",
        "card < chest",
        "tail_1 < hips", "tail_2 < tail_1", "tail_3 < tail_2",
        "thigh_L < hips", "shin_L < thigh_L", "foot_L < shin_L",
        "thigh_R < hips", "shin_R < thigh_R", "foot_R < shin_R",
    ])
    let match = BoneMatch(bones: cat)
    #expect(match.found.count == Part.allCases.count)
    #expect(match.missing.isEmpty)
    let found = names(match, in: cat)
    #expect(found[.root] == "root")
    #expect(found[.hips] == "hips")
    #expect(found[.chest] == "chest")
    #expect(found[.earL] == "ear_L")
    #expect(found[.upperArmR] == "upper_arm_R")
    #expect(found[.pawL] == "paw_L")
    #expect(found[.tail2] == "tail_2")
    #expect(found[.shinR] == "shin_R")
    #expect(found[.footL] == "foot_L")
    // The card he holds is not a part of him.
    #expect(!found.values.contains("card"))
}

@Test func aMixamoPersonIsMatched() {
    let rig = bones([
        "mixamorig_Hips",
        "mixamorig_Spine < mixamorig_Hips", "mixamorig_Spine1 < mixamorig_Spine", "mixamorig_Spine2 < mixamorig_Spine1",
        "mixamorig_Neck < mixamorig_Spine2", "mixamorig_Head < mixamorig_Neck", "mixamorig_HeadTop_End < mixamorig_Head",
        "mixamorig_LeftEye < mixamorig_Head", "mixamorig_RightEye < mixamorig_Head",
        "mixamorig_LeftShoulder < mixamorig_Spine2", "mixamorig_LeftArm < mixamorig_LeftShoulder",
        "mixamorig_LeftForeArm < mixamorig_LeftArm", "mixamorig_LeftHand < mixamorig_LeftForeArm",
        "mixamorig_LeftHandThumb1 < mixamorig_LeftHand", "mixamorig_LeftHandIndex1 < mixamorig_LeftHand",
        "mixamorig_RightShoulder < mixamorig_Spine2", "mixamorig_RightArm < mixamorig_RightShoulder",
        "mixamorig_RightForeArm < mixamorig_RightArm", "mixamorig_RightHand < mixamorig_RightForeArm",
        "mixamorig_LeftUpLeg < mixamorig_Hips", "mixamorig_LeftLeg < mixamorig_LeftUpLeg",
        "mixamorig_LeftFoot < mixamorig_LeftLeg", "mixamorig_LeftToeBase < mixamorig_LeftFoot",
        "mixamorig_LeftToe_End < mixamorig_LeftToeBase",
        "mixamorig_RightUpLeg < mixamorig_Hips", "mixamorig_RightLeg < mixamorig_RightUpLeg",
        "mixamorig_RightFoot < mixamorig_RightLeg", "mixamorig_RightToeBase < mixamorig_RightFoot",
    ])
    let match = BoneMatch(bones: rig)
    let found = names(match, in: rig)
    #expect(found[.hips] == "mixamorig_Hips")
    #expect(found[.spine] == "mixamorig_Spine")
    // With no bone called chest, the top of the spine is his chest.
    #expect(found[.chest] == "mixamorig_Spine2")
    #expect(found[.neck] == "mixamorig_Neck")
    #expect(found[.head] == "mixamorig_Head")
    #expect(found[.eyeL] == "mixamorig_LeftEye")
    #expect(found[.eyeR] == "mixamorig_RightEye")
    #expect(found[.upperArmL] == "mixamorig_LeftArm")
    #expect(found[.pawL] == "mixamorig_LeftForeArm")
    #expect(found[.upperArmR] == "mixamorig_RightArm")
    #expect(found[.pawR] == "mixamorig_RightForeArm")
    // Mixamo calls the thigh "UpLeg" and the shin just "Leg".
    #expect(found[.thighL] == "mixamorig_LeftUpLeg")
    #expect(found[.shinL] == "mixamorig_LeftLeg")
    #expect(found[.footL] == "mixamorig_LeftFoot")
    #expect(found[.shinR] == "mixamorig_RightLeg")
    #expect(Set(match.missing) == [.root, .earL, .earR, .tail1, .tail2, .tail3])
}

@Test func aVRMCharacterIsMatched() {
    let rig = bones([
        "Root", "J_Bip_C_Hips < Root", "J_Bip_C_Spine < J_Bip_C_Hips", "J_Bip_C_Chest < J_Bip_C_Spine",
        "J_Bip_C_UpperChest < J_Bip_C_Chest", "J_Bip_C_Neck < J_Bip_C_UpperChest", "J_Bip_C_Head < J_Bip_C_Neck",
        "J_Adj_L_FaceEye < J_Bip_C_Head", "J_Adj_R_FaceEye < J_Bip_C_Head",
        "J_Sec_Hair1_01 < J_Bip_C_Head",
        "J_Bip_L_Shoulder < J_Bip_C_UpperChest", "J_Bip_L_UpperArm < J_Bip_L_Shoulder",
        "J_Bip_L_LowerArm < J_Bip_L_UpperArm", "J_Bip_L_Hand < J_Bip_L_LowerArm",
        "J_Bip_L_Index1 < J_Bip_L_Hand",
        "J_Bip_R_Shoulder < J_Bip_C_UpperChest", "J_Bip_R_UpperArm < J_Bip_R_Shoulder",
        "J_Bip_R_LowerArm < J_Bip_R_UpperArm", "J_Bip_R_Hand < J_Bip_R_LowerArm",
        "J_Bip_L_UpperLeg < J_Bip_C_Hips", "J_Bip_L_LowerLeg < J_Bip_L_UpperLeg", "J_Bip_L_Foot < J_Bip_L_LowerLeg",
        "J_Bip_L_ToeBase < J_Bip_L_Foot",
        "J_Bip_R_UpperLeg < J_Bip_C_Hips", "J_Bip_R_LowerLeg < J_Bip_R_UpperLeg", "J_Bip_R_Foot < J_Bip_R_LowerLeg",
    ])
    let found = names(BoneMatch(bones: rig), in: rig)
    #expect(found[.root] == "Root")
    #expect(found[.hips] == "J_Bip_C_Hips")
    #expect(found[.spine] == "J_Bip_C_Spine")
    #expect(found[.chest] == "J_Bip_C_Chest")
    #expect(found[.head] == "J_Bip_C_Head")
    #expect(found[.eyeL] == "J_Adj_L_FaceEye")
    #expect(found[.upperArmL] == "J_Bip_L_UpperArm")
    #expect(found[.pawR] == "J_Bip_R_LowerArm")
    #expect(found[.thighR] == "J_Bip_R_UpperLeg")
    #expect(found[.shinL] == "J_Bip_L_LowerLeg")
    #expect(found[.footR] == "J_Bip_R_Foot")
}

@Test func helpersTwistsAndFingersAreNeverPicked() {
    // The Unreal mannequin, with the bones that are not for posing by hand.
    let rig = bones([
        "root", "pelvis < root", "spine_01 < pelvis", "spine_02 < spine_01", "spine_03 < spine_02",
        "neck_01 < spine_03", "head < neck_01",
        "clavicle_l < spine_03", "upperarm_l < clavicle_l", "upperarm_twist_01_l < upperarm_l",
        "lowerarm_l < upperarm_l", "lowerarm_twist_01_l < lowerarm_l", "hand_l < lowerarm_l",
        "thumb_01_l < hand_l", "index_01_l < hand_l",
        "clavicle_r < spine_03", "upperarm_r < clavicle_r", "lowerarm_r < upperarm_r", "hand_r < lowerarm_r",
        "thigh_l < pelvis", "thigh_twist_01_l < thigh_l", "calf_l < thigh_l", "foot_l < calf_l", "ball_l < foot_l",
        "thigh_r < pelvis", "calf_r < thigh_r", "foot_r < calf_r",
        "ik_foot_root < root", "ik_foot_l < ik_foot_root", "ik_hand_root < root", "ik_hand_l < ik_hand_root",
    ])
    let found = names(BoneMatch(bones: rig), in: rig)
    #expect(found[.root] == "root")
    #expect(found[.hips] == "pelvis")
    #expect(found[.spine] == "spine_01")
    #expect(found[.chest] == "spine_03")
    #expect(found[.neck] == "neck_01")
    #expect(found[.upperArmL] == "upperarm_l")
    #expect(found[.pawL] == "lowerarm_l")
    #expect(found[.thighL] == "thigh_l")
    #expect(found[.shinL] == "calf_l")
    #expect(found[.footL] == "foot_l")
    #expect(found[.footR] == "foot_r")
    for name in found.values {
        #expect(!name.contains("twist") && !name.contains("ik_") && !name.contains("thumb") && !name.contains("index"))
    }
}

@Test func aMaxBipedIsMatched() {
    let rig = bones([
        "Bip01", "Bip01 Pelvis < Bip01", "Bip01 Spine < Bip01 Pelvis", "Bip01 Spine1 < Bip01 Spine",
        "Bip01 Neck < Bip01 Spine1", "Bip01 Head < Bip01 Neck",
        "Bip01 L Clavicle < Bip01 Neck", "Bip01 L UpperArm < Bip01 L Clavicle", "Bip01 L Forearm < Bip01 L UpperArm",
        "Bip01 L Hand < Bip01 L Forearm", "Bip01 L Finger0 < Bip01 L Hand",
        "Bip01 R Clavicle < Bip01 Neck", "Bip01 R UpperArm < Bip01 R Clavicle", "Bip01 R Forearm < Bip01 R UpperArm",
        "Bip01 L Thigh < Bip01 Pelvis", "Bip01 L Calf < Bip01 L Thigh", "Bip01 L Foot < Bip01 L Calf",
        "Bip01 L Toe0 < Bip01 L Foot",
        "Bip01 R Thigh < Bip01 Pelvis", "Bip01 R Calf < Bip01 R Thigh", "Bip01 R Foot < Bip01 R Calf",
    ])
    let found = names(BoneMatch(bones: rig), in: rig)
    #expect(found[.hips] == "Bip01 Pelvis")
    #expect(found[.spine] == "Bip01 Spine")
    #expect(found[.chest] == "Bip01 Spine1")
    #expect(found[.upperArmL] == "Bip01 L UpperArm")
    #expect(found[.pawR] == "Bip01 R Forearm")
    #expect(found[.shinL] == "Bip01 L Calf")
    #expect(found[.footR] == "Bip01 R Foot")
    // "Bip01" by itself says nothing about what it is.
    #expect(found[.root] == nil)
}

@Test func aSimpleHomeMadeRigIsMatched() {
    // Plain names, numbered down a chain, the way Blender numbers a copy.
    let rig = bones([
        "Body", "Head < Body", "Eye.L < Head", "Eye.R < Head", "Ear.L < Head", "Ear.R < Head",
        "Arm.L < Body", "Arm.L.001 < Arm.L", "Arm.R < Body", "Arm.R.001 < Arm.R",
        "Leg.L < Body", "Leg.L.001 < Leg.L", "Leg.R < Body",
        "Tail < Body", "Tail.001 < Tail", "Tail.002 < Tail.001", "Tail.003 < Tail.002", "Tail.004 < Tail.003",
    ])
    let found = names(BoneMatch(bones: rig), in: rig)
    // With no hips or pelvis, the bone called body is the one that carries him.
    #expect(found[.hips] == "Body")
    #expect(found[.head] == "Head")
    #expect(found[.eyeR] == "Eye.R")
    #expect(found[.earL] == "Ear.L")
    #expect(found[.upperArmL] == "Arm.L")
    #expect(found[.pawL] == "Arm.L.001")
    #expect(found[.thighL] == "Leg.L")
    #expect(found[.shinL] == "Leg.L.001")
    #expect(found[.thighR] == "Leg.R")
    #expect(found[.shinR] == nil)
    // A long tail is shared out: the first bone, the middle one and the last.
    #expect(found[.tail1] == "Tail")
    #expect(found[.tail2] == "Tail.002")
    #expect(found[.tail3] == "Tail.004")
}

@Test func theOctopusLendsWhatItHas() {
    var lines = ["root", "body < root", "head < body", "eyeL < head", "eyeR < head"]
    for arm in 1...4 {
        for side in ["L", "R"] {
            for joint in 1...8 {
                let name = "arm\(arm)_\(joint)_\(side)"
                lines.append(joint == 1 ? "\(name) < body" : "\(name) < arm\(arm)_\(joint - 1)_\(side)")
            }
        }
    }
    let rig = bones(lines)
    let found = names(BoneMatch(bones: rig), in: rig)
    #expect(found[.root] == "root")
    #expect(found[.hips] == "body")
    #expect(found[.head] == "head")
    #expect(found[.eyeL] == "eyeL")
    #expect(found[.upperArmL] == "arm1_1_L")
    #expect(found[.pawL] == "arm1_2_L")
    #expect(found[.upperArmR] == "arm1_1_R")
    #expect(found[.thighL] == nil)
}

@Test func aFourLeggedAnimalGivesItsFrontLegsToHisArms() {
    let rig = bones([
        "Root", "Pelvis < Root", "Spine1 < Pelvis", "Spine2 < Spine1", "Neck < Spine2", "Head < Neck",
        "FrontLeg_Upper_L < Spine2", "FrontLeg_Lower_L < FrontLeg_Upper_L", "FrontPaw_L < FrontLeg_Lower_L",
        "FrontLeg_Upper_R < Spine2", "FrontLeg_Lower_R < FrontLeg_Upper_R",
        "HindLeg_Upper_L < Pelvis", "HindLeg_Lower_L < HindLeg_Upper_L", "HindPaw_L < HindLeg_Lower_L",
        "HindLeg_Upper_R < Pelvis", "HindLeg_Lower_R < HindLeg_Upper_R", "HindPaw_R < HindLeg_Lower_R",
        "Tail1 < Pelvis", "Tail2 < Tail1",
    ])
    let found = names(BoneMatch(bones: rig), in: rig)
    #expect(found[.upperArmL] == "FrontLeg_Upper_L")
    #expect(found[.pawL] == "FrontLeg_Lower_L")
    #expect(found[.pawR] == "FrontLeg_Lower_R")
    #expect(found[.thighL] == "HindLeg_Upper_L")
    #expect(found[.shinR] == "HindLeg_Lower_R")
    #expect(found[.footL] == "HindPaw_L")
    #expect(found[.tail1] == "Tail1")
    #expect(found[.tail2] == "Tail2")
    #expect(found[.tail3] == nil)
}

@Test func whereABoneIsSaysItsSideWhenItsNameDoesNot() {
    var rig = bones(["body", "head < body", "eye < head", "eye2 < head", "arm < body", "arm2 < body"])
    // His left is +X.
    rig[2].across = -0.2
    rig[3].across = 0.2
    rig[4].across = 0.5
    rig[5].across = -0.5
    let found = names(BoneMatch(bones: rig), in: rig)
    #expect(found[.eyeL] == "eye2")
    #expect(found[.eyeR] == "eye")
    #expect(found[.upperArmL] == "arm")
    #expect(found[.upperArmR] == "arm2")
    // With nothing to go on, a bone with no side is left alone.
    let blind = bones(["body", "arm < body", "arm2 < body"])
    #expect(BoneMatch(bones: blind).found[.upperArmL] == nil)
}

@Test func aModelThatFacesAwayIsNoticed() {
    var rig = bones(["Hips", "Head < Hips", "LeftArm < Hips", "RightArm < Hips", "LeftUpLeg < Hips", "RightUpLeg < Hips"])
    for (index, across) in [(2, 0.4), (3, -0.4), (4, 0.1), (5, -0.1)] { rig[index].across = across }
    #expect(BoneMatch(bones: rig).backwards == false)
    // The same model turned round: the bones named left are now on his right.
    for index in 2...5 { rig[index].across = -(rig[index].across ?? 0) }
    #expect(BoneMatch(bones: rig).backwards == true)
    // No way to tell without positions.
    #expect(BoneMatch(bones: bones(["Hips", "LeftArm < Hips", "RightArm < Hips"])).backwards == false)
}

@Test func theSummaryIsInPlainWords() {
    let rig = bones([
        "Hips", "Spine < Hips", "Neck < Spine", "Head < Neck", "LeftEye < Head", "RightEye < Head",
        "LeftArm < Spine", "RightArm < Spine", "LeftUpLeg < Hips", "LeftLeg < LeftUpLeg",
    ])
    let match = BoneMatch(bones: rig)
    #expect(match.summary == "Matched 10 of 23 parts: hips, spine, neck, head, eyes, upper arms, left thigh, left shin. "
        + "No match for: root, chest, ears, tail, paws, right thigh, right shin, feet.")
    #expect(BoneMatch(bones: []).summary == "No bones to match.")
    #expect(BoneMatch(bones: bones(["Cube", "Cube.001"])).summary == "None of the bones have a name the app knows.")
}
