"""Builds Simon's real cat: the Tripo model, its Mixamo skeleton, and the blockout's 15 clips
moved onto that skeleton.

The model is `source/cat_businessman.glb`: one skinned mesh (glasses, eyes, ears and suit
all one surface, one material with base colour, roughness-metal and normal textures) on a
65-bone Mixamo rig, standing in a T-pose. This script turns it into a file that follows
AVATAR.md and plays the cat's clips:

  - The bones lose their "mixamorig:" prefix (Hips, Spine, Head, LeftArm ...). The app
    finds his head by the name `Head`, and USD does not allow ":" in a name.
  - A `root` bone on the floor is added over Hips (does not deform). Hops and the
    whole-body squash are on it, as on the blockout.
  - The arms are brought down to his sides and that is made the rest pose, so a bone a
    clip does not key hangs naturally, and the app sizes him by his body, not a T.
  - The skin weights get a cheap clean-up (see `clean_weights`).
  - The report card is built small inside his chest on a `card` bone, as on the blockout.
  - His arms are cut to 0.8 of their length (upper arm and forearm; paws and shoulders
    stay as they are, see `shorten_arms`).
  - Ears get a bone each (see `add_ears`).
  - The look is made flat, like Simon's picture: Tripo's texture is turned into big plain
    regions of a short palette measured off the picture, two or three tones a colour
    (see `flat_texture`), and he is drawn with no light from any side (the lights in
    export/cat.tuning.json), so only the texture shows, never the lumpy surface.
  - For a light that does fall on him (the app's two-tone light, `toon` in the tuning),
    which way each point faces is taken from simple shapes, not from Tripo's lumpy
    surface: a rounded box for his head, body, paws and feet, a tube for each arm and
    leg (see `clean_normals`). The light then falls in big clean shapes.
  - The modelled glasses, eyes, nose and mouth are smoothed away and drawn back on as
    flat ink shapes with bones of their own, so clips can move them: eyes that follow
    the pointer, glasses, the ω mouth (always there) and an open mouth that hangs under
    it for a gasp or talking (see `clear_face`, `add_face`). No brows.
  - The 15 clips are made by make_cat_blockout.py's own pose descriptions, through
    BONE_MAP. Same names, timings, marks, loops and Fake User.

Make the file:

    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        -P make_cat_real.py -- cat_real.blend --force

Then export and preview as for the blockout (see AVATAR.md).
"""

import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import flat_texture as ft  # noqa: E402
import make_cat_blockout as cat  # noqa: E402

SOURCE = os.path.join(HERE, "source", "cat_businessman.glb")
PREFIX = "mixamorig:"

# How far the arms come down from the T-pose to make the rest pose, from level. 58
# degrees leaves the paws just clear of his jacket.
ARMS_DOWN = math.radians(58)
# Simon: his arms stood out from his body, as if he were posing. Wherever a clip has them
# hanging by his sides they come in from there and a little forward, the paws resting
# against his jacket at his hips (`hang_arms`). The rest pose stays as it is, so the
# poses made against it (carry, point, the cigarette) still hold.
# Then (12 Dec 2026) the free arm was "cut off": hung that tight (fwd 0.08, out -0.1) the
# paw slipped behind the jacket's flare at his hip, and Simon asked "is it tucked ? why".
# So the paw now rests on the outside of his jacket, a little forward: in from the 0.08
# out he found too posed, and seen from the front all the way down.
HANG = dict(fwd=0.2, out=0.04)
# Simon: the arms are too long. Upper arm and forearm are cut to this share of their
# length, the paw stays the size it is, and the shoulder stays where it is.
ARM_LENGTH = 0.8

# The blockout's bones -> this rig's bones, with each one's share of the turn.
BONE_MAP = {
    "root": [("root", 1.0)],
    "hips": [("Hips", 1.0)],
    "spine": [("Spine", 1.0)],
    "chest": [("Spine1", 0.4), ("Spine2", 0.6)],
    "neck": [("Neck", 1.0)],
    "head": [("Head", 1.0)],
    # His eyes are flat dots now (see `add_face`). eyeL and eyeR are the bones the app
    # turns to follow the pointer, so a clip's eye sizes go to the dots under them.
    "eyeL": [("pupil.L", 1.0)],
    "eyeR": [("pupil.R", 1.0)],
    # His ears are low cones in one surface with the head: tipped as far as the blockout's,
    # the top of the head creases, so they take 70% of each turn.
    "ear.L": [("ear.L", 0.7)],
    "ear.R": [("ear.R", 0.7)],
    "card": [("card", 1.0)],
    "glasses": [("glasses", 1.0)],
    "mouth": [("mouth", 1.0)],
    "mouth.open": [("mouth.open", 1.0)],
    # No tail on this model.
    "tail_1": [], "tail_2": [], "tail_3": [],
}
for side, long in (("L", "Left"), ("R", "Right")):
    BONE_MAP.update({
        # A little of every arm move goes to the shoulder, so a raised arm lifts it.
        "upper_arm." + side: [(long + "Shoulder", 0.2), (long + "Arm", 0.8)],
        "paw." + side: [(long + "ForeArm", 1.0)],
        "thigh." + side: [(long + "UpLeg", 1.0)],
        # His leg is one bone from hip to ankle (LeftLeg is a stub at the ankle), so the
        # blockout's knee bend is left out.
        "shin." + side: [],
        "foot." + side: [(long + "Foot", 1.0)],
    })
# The smoke break's props have bones of their own, under the same names.
for prop in ("cigarette",):
    BONE_MAP[prop] = [(prop, 1.0)]


def say(*words):
    print("REALCAT", *words)


def select_only(obj):
    for other in bpy.context.view_layer.objects:
        other.select_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


# --- bringing it in ----------------------------------------------------------------------

def import_model(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    rig = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
    body = next(o for o in bpy.context.scene.objects if o.type == "MESH" and o.parent == rig)
    # The importer adds a sphere for drawing bones. Nothing else is wanted.
    for obj in list(bpy.context.scene.objects):
        if obj not in (rig, body):
            bpy.data.objects.remove(obj)
    for bone in rig.data.bones:
        if bone.name.startswith(PREFIX):
            bone.name = bone.name[len(PREFIX):]
    rig.name = rig.data.name = "Cat"
    body.name = body.data.name = "CatBody"
    if body.data.materials:
        body.data.materials[0].name = "CatSkin"
    return rig, body


def stand_him_up(rig, body):
    """Facing the front view, Z up, feet on the floor, about one unit tall, transforms
    applied. Says what it had to change."""
    data = rig.data.bones
    up = data["Head"].head_local - data["Hips"].head_local
    toes = data["LeftToe_End"].tail_local - data["LeftFoot"].head_local
    fixes = []
    if up.z < 0.5 * up.length:
        raise SystemExit("His head is not above his hips. Turn the model upright first.")
    if toes.y > 0:
        # Toes point +Y: he faces away. Half a turn about Z.
        rig.matrix_world = Matrix.Rotation(math.pi, 4, "Z") @ rig.matrix_world
        fixes.append("turned half round to face the front view")
    bpy.context.view_layer.update()
    for obj in (rig, body):
        select_only(obj)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    points = [body.matrix_world @ v.co for v in body.data.vertices]
    low = min(p.z for p in points)
    tall = max(p.z for p in points) - low
    if abs(low) > 0.002 or not 0.9 <= tall <= 1.1:
        scale = 1.0 / tall if not 0.9 <= tall <= 1.1 else 1.0
        rig.matrix_world = Matrix.Scale(scale, 4) @ Matrix.Translation((0, 0, -low)) @ rig.matrix_world
        bpy.context.view_layer.update()
        for obj in (rig, body):
            select_only(obj)
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        fixes.append("moved to the floor and scaled to one unit (was %.3f tall from %.3f)" % (tall, low))
    say("stands", "%.3f tall," % tall, "; ".join(fixes) if fixes else "already facing the front view, Z up, on the floor")


# --- skin weights ------------------------------------------------------------------------

def clean_weights(body):
    """Tripo's weights, cleaned cheaply. Measured on the T-pose before this:

      - every head vertex had about 5% on each shoulder and some on Spine2, so lifting
        an arm pulled his face;
      - the arms had about 9% on Head, so turning his head bent his arms;
      - the jacket had about 4% on Head;
      - the paws were spread over finger bones, though the paws have no fingers.

    So: the fingers go to the hand, the head keeps only Head and Neck, the arms lose
    Head, Neck and the spine, the body below the chin loses Head, then every vertex is cut
    to four bones and made to add up to one.
    """
    groups = {g.name: g for g in body.vertex_groups}
    index = {g.index: g.name for g in body.vertex_groups}

    def region(co):
        across = abs(co.x)
        if co.z >= 0.5 and across < 0.34:
            return "head"
        if across >= 0.21 and 0.3 < co.z < 0.5:
            return "arm"
        if 0.46 <= co.z < 0.5:
            return "chin"
        return "body"

    keep_in = {
        "head": lambda n: n in ("Head", "Neck"),
        "chin": lambda n: n in ("Head", "Neck", "Spine2"),
        "arm": lambda n: n not in ("Head", "Neck", "Spine", "Spine1", "Spine2"),
        "body": lambda n: n != "Head",
    }
    fingers = ("Thumb", "Index", "Middle", "Ring", "Pinky")
    moved = 0
    for v in body.data.vertices:
        weights = {}
        for g in v.groups:
            name = index[g.group]
            if any(name.startswith(side + "Hand" + f) for side in ("Left", "Right") for f in fingers):
                name = name[:name.index("Hand") + 4]
            weights[name] = weights.get(name, 0.0) + g.weight
        place = region(v.co)
        kept = {n: w for n, w in weights.items() if keep_in[place](n) and w > 0.01}
        if not kept:
            kept = {"Head": 1.0} if place in ("head", "chin") else dict(sorted(weights.items(), key=lambda kv: -kv[1])[:1])
        kept = dict(sorted(kept.items(), key=lambda kv: -kv[1])[:4])
        total = sum(kept.values())
        kept = {n: w / total for n, w in kept.items()}
        if set(kept) != set(weights) or any(abs(kept[n] - weights[n]) > 0.005 for n in kept):
            moved += 1
        for name in weights:
            groups[name].remove([v.index])
        for name, w in kept.items():
            groups[name].add([v.index], w, "REPLACE")
    # Finger groups are empty now. Leave the groups (the bones are still there), but
    # nothing is weighted to them.
    say("weights cleaned on", moved, "of", len(body.data.vertices), "vertices")


# --- the rest pose -----------------------------------------------------------------------

def turn_in_armature(pose_bone, turn):
    """Sets a pose bone's rotation to `turn`, a rotation in the armature's axes about its
    head."""
    m = pose_bone.bone.matrix_local.to_3x3()
    pose_bone.rotation_mode = "QUATERNION"
    pose_bone.rotation_quaternion = (m.inverted() @ turn @ m).to_quaternion()


def arms_down_as_rest(rig, body):
    """Brings the arms down from the T and makes that the rest pose: the mesh is set in
    the new pose, then the skeleton's rest is moved to match."""
    select_only(rig)
    bpy.ops.object.mode_set(mode="POSE")
    for bone in rig.pose.bones:
        bone.rotation_mode = "QUATERNION"
        bone.rotation_quaternion = (1, 0, 0, 0)
    # A turn about Y takes the left arm's tip (+X) down, and the right arm's (-X) up.
    turn_in_armature(rig.pose.bones["LeftArm"], Matrix.Rotation(ARMS_DOWN, 3, "Y"))
    turn_in_armature(rig.pose.bones["RightArm"], Matrix.Rotation(-ARMS_DOWN, 3, "Y"))
    bpy.ops.object.mode_set(mode="OBJECT")
    select_only(body)
    modifier = next(m for m in body.modifiers if m.type == "ARMATURE")
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    select_only(rig)
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    modifier = body.modifiers.new("Armature", "ARMATURE")
    modifier.object = rig
    say("arms down %.0f degrees from level, made the rest pose" % math.degrees(ARMS_DOWN))


def shorten_arms(rig, body):
    """Cuts the upper arm and forearm to ARM_LENGTH of their length, skin and bones
    together, and makes that the rest pose. Each bone is squashed along itself only, so
    the arm keeps its thickness; the paw is not squashed, only carried up."""
    select_only(rig)
    bpy.ops.object.mode_set(mode="POSE")
    for bone in rig.pose.bones:
        bone.rotation_mode = "QUATERNION"
        bone.rotation_quaternion = (1, 0, 0, 0)
        bone.scale = (1, 1, 1)
    before = {}
    for side in ("Left", "Right"):
        # Each bone takes its own squash, along its own length, and not its parent's:
        # the forearm is a few degrees off the line of the upper arm.
        for name in ("ForeArm", "Hand"):
            rig.data.bones[side + name].inherit_scale = "NONE"
        rig.pose.bones[side + "Arm"].scale = (1, ARM_LENGTH, 1)
        rig.pose.bones[side + "ForeArm"].scale = (1, ARM_LENGTH, 1)
        before[side] = (rig.data.bones[side + "Hand"].head_local - rig.data.bones[side + "Arm"].head_local).length
    bpy.context.view_layer.update()
    for side in ("Left", "Right"):
        arm, fore = rig.pose.bones[side + "Arm"], rig.pose.bones[side + "ForeArm"]
        gap = (fore.head - arm.tail).length
        if gap > 1e-4:
            raise SystemExit("The %s forearm came away from the upper arm (%.4f)." % (side, gap))
    bpy.ops.object.mode_set(mode="OBJECT")
    select_only(body)
    modifier = next(m for m in body.modifiers if m.type == "ARMATURE")
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    select_only(rig)
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    for side in ("Left", "Right"):
        for name in ("ForeArm", "Hand"):
            rig.data.bones[side + name].inherit_scale = "FULL"
    modifier = body.modifiers.new("Armature", "ARMATURE")
    modifier.object = rig
    after = (rig.data.bones["LeftHand"].head_local - rig.data.bones["LeftArm"].head_local).length
    say("arms cut from %.3f to %.3f, shoulder to wrist" % (before["Left"], after))


# --- bones he did not come with ----------------------------------------------------------

def add_bones(rig, extra):
    """extra: {name: (head, tail, parent, deforms)}. Roll 0."""
    select_only(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    bones = rig.data.edit_bones
    for name, (head, tail, parent, deforms) in extra.items():
        bone = bones.new(name)
        bone.head, bone.tail, bone.roll = head, tail, 0.0
        bone.use_deform = deforms
        if parent:
            bone.parent = bones[parent]
    if "root" in extra:
        bones["Hips"].parent = bones["root"]
        bones["Hips"].use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")


def smooth(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def take_from_head(body, name, weight_of):
    """Gives vertices to bone `name` by `weight_of(co) -> 0..1`, taken from what they had."""
    group = body.vertex_groups.get(name) or body.vertex_groups.new(name=name)
    index = {g.index: g for g in body.vertex_groups}
    count = 0
    for v in body.data.vertices:
        w = weight_of(v.co)
        if w <= 0.001:
            continue
        for g in v.groups:
            if g.group != group.index:
                index[g.group].add([v.index], g.weight * (1 - w), "REPLACE")
        group.add([v.index], w, "REPLACE")
        count += 1
    return count


# The ears, measured off the mesh: a low cone each side of the top of his head.
EAR_BASE = Vector((0.175, 0.0, 0.82))
EAR_TIP = Vector((0.233, 0.0, 0.98))


def add_ears(rig, body):
    extra = {}
    for side, sign in (("L", 1), ("R", -1)):
        base = Vector((EAR_BASE.x * sign, EAR_BASE.y, EAR_BASE.z))
        tip = Vector((EAR_TIP.x * sign, EAR_TIP.y, EAR_TIP.z))
        extra["ear." + side] = (base, tip, "Head", True)
    add_bones(rig, extra)
    for side, sign in (("L", 1), ("R", -1)):
        base = Vector((EAR_BASE.x * sign, EAR_BASE.y, EAR_BASE.z))
        axis = Vector((EAR_TIP.x * sign, EAR_TIP.y, EAR_TIP.z)) - base
        length = axis.length
        axis.normalize()

        def weight_of(co, base=base, axis=axis, sign=sign, length=length):
            if co.x * sign < 0.09 or co.z < 0.76:
                return 0.0
            along = (co - base).dot(axis) / length
            return smooth((along + 0.1) / 0.4)
        say("ear." + side, take_from_head(body, "ear." + side, weight_of), "vertices")


# --- the flat look -----------------------------------------------------------------------
# Simon's picture is flat colour: big plain regions, each colour in two tones (three at
# most), crisp straight edges, no shine, no light playing on it. Tripo's texture was painted
# from that picture, so the regions are in it already, only soft and noisy. So the texture
# is made flat (see `flat_texture`) and he is drawn with no light from any side, only an
# even one all round (cat.tuning.json: light 0), so the shading is the texture's and the
# lumpy surface Tripo made never shows: only its outline does.

# Measured off Simon's picture (Front-facing T-pose suit cat.png).
PALETTE = {
    "fur": "FEE5CC", "fur_shade": "E5C3A5", "fur_deep": "BA9B7F",
    "peach": "FDA97C",
    "suit_light": "525984", "suit": "444B73", "suit_dark": "303353", "suit_deep": "22253C",
    "shirt": "EFEDEB", "shirt_shade": "CFCDCB",
    "tie": "D7342B", "tie_shade": "B32B23",
    "ink": "222222",
}
NAMES = list(PALETTE)
# The flat colours of the parts that are not the texture: the drawn face and the card.
LOOK = {"fur": PALETTE["fur"], "suit": PALETTE["suit"], "shirt": PALETTE["shirt"],
        "tie": PALETTE["tie"], "ink": PALETTE["ink"]}
# What Tripo's texture has in it (k-means on its texels), by family. A texel is of the
# family of its nearest; then which tone of the family by how light it is (CIE L, 0 to
# 100): the first tone it is at least as light as.
SEEN = {
    "fur": ["FBE3C2", "F8D9B4", "EFCBA5", "E9C49F", "E6C09B", "EAC29E", "CAA380", "D0A27C", "9D8777"],
    "peach": ["F69C6B", "F4A374"],
    "suit": ["474A73", "424675", "3D4371", "333861", "25294D", "232647"],
    "shirt": ["F1F3F2", "EEEFEE", "D7D6D4", "C6C6C4"],
    "tie": ["CF2C21", "DE271F", "D22D22"],
    "ink": ["100D0D", "21201B", "1A1514"],
}
TONES = {
    "fur": [(86.5, "fur"), (74.0, "fur_shade"), (0.0, "fur_deep")],
    "peach": [(0.0, "peach")],
    "suit": [(33.0, "suit_light"), (24.0, "suit"), (17.2, "suit_dark"), (0.0, "suit_deep")],
    "shirt": [(88.0, "shirt"), (0.0, "shirt_shade")],
    "tie": [(43.0, "tie"), (0.0, "tie_shade")],
    "ink": [(0.0, "ink")],
}
# Above this he is head: ink up here is the face Tripo modelled on, which goes flat.
FACE_ABOVE = 0.5
CHIN = 0.44
# The plain front of his face: fur up to FACE_TOP that faces the front at least this much.
FACE_FRONT, FACE_TOP = 0.6, 0.9
# The back of his suit: what faces the back at least this much.
SUIT_BACK = 0.4
TEXTURE_SIZE = 2048
TEXTURE_FILE = os.path.join(HERE, "textures", "cat_flat.png")
EDGE_SMOOTHING = 5      # texels round each one that vote on its colour, smoothing the edges
SPECK = 2500            # regions of fewer texels than this are taken in by the ones round them
SMALL_ON_PURPOSE = ("ink", "tie", "tie_shade", "shirt", "shirt_shade", "peach")   # never taken in
NORMAL_ROUNDS = 30      # how smooth the surface is taken to be, for which way it faces
FUR_SMOOTHING = 9       # the fur's tones are smoothed more: Tripo's shading there is ragged
FUR_SPECK = 6000        # and its smaller patches of shade go
FUR_TONES = ("fur", "fur_shade", "fur_deep")
CUFF_REACH = 0.1        # how far from the middle of his forearm a texel can be and count as on it
CUFF_BAND = 0.04        # how close to the cut a texel must be to be put on its side
SUIT_TONES = ("suit_light", "suit", "suit_dark", "suit_deep")


def srgb(code):
    return [int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)]


def linear(code):
    return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb(code)) + (1.0,)


def lab(rgb):
    """sRGB (0 to 1, in the last axis) to CIE Lab, where near means looks alike."""
    rgb = np.asarray(rgb, dtype=np.float32)
    lin = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    to_xyz = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]], np.float32)
    xyz = (lin @ to_xyz.T) / np.array([0.9505, 1.0, 1.089], np.float32)
    f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16 / 116)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


def flat_material(name, code):
    """One flat colour: no shine, not metal, rough all over, no textures. Marked
    "flat_look": the app draws these with its own flat light, not a lit surface, and the
    previews do the same (make_look_check.toon)."""
    mat = cat.material(name, linear(code), rough=1.0)
    mat["flat_look"] = True
    for node in mat.node_tree.nodes:
        if node.type == "BSDF_PRINCIPLED":
            node.inputs["Metallic"].default_value = 0.0
            node.inputs["Specular IOR Level"].default_value = 0.0
    return mat


def skin_image(body):
    bsdf = next(n for n in body.data.materials[0].node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    return bsdf.inputs["Base Color"].links[0].from_node.image


def texels_of(image):
    w, h = image.size
    return np.array(image.pixels[:], dtype=np.float32).reshape(h, w, 4)[:, :, :3]


def families(rgb):
    """For texels (n, 3) of Tripo's texture: the family of each (an index into SEEN) and
    its lightness."""
    names = [name for name, seen in SEEN.items() for _ in seen]
    family_of = np.array([list(SEEN).index(n) for n in names])
    known = lab([srgb(code) for seen in SEEN.values() for code in seen])
    out, light = np.empty(len(rgb), np.int64), np.empty(len(rgb), np.float32)
    for s in range(0, len(rgb), 400000):
        part = lab(rgb[s:s + 400000])
        out[s:s + 400000] = family_of[((part[:, None, :] - known[None]) ** 2).sum(-1).argmin(1)]
        light[s:s + 400000] = part[:, 0]
    return out, light


def tone_labels(family, light):
    """The palette colour (an index into NAMES) for each texel, from its family and lightness."""
    labels = np.empty(len(family), np.int64)
    for f, name in enumerate(SEEN):
        mine = family == f
        tone = np.full(mine.sum(), -1)
        for lightest, colour in reversed(TONES[name]):
            tone[light[mine] >= lightest] = NAMES.index(colour)
        labels[mine] = tone
    return labels


def read_face(body):
    """Marks the facets of the face Tripo modelled on his head as "modelled_face", for
    `clear_face` and `flat_texture`: on his head, every facet whose texture is mostly ink,
    or not fur or inner ear (the glasses have white glints painted on). Then welds the
    surface back into one piece: glTF cut it apart along every texture seam (101 pieces
    here), which would tear open when the outline is smoothed. The texture is kept."""
    me = body.data
    image = skin_image(body)
    w, h = image.size
    texels = texels_of(image)
    uv = me.uv_layers.active.data
    family, face = [], [0] * len(me.polygons)
    for p in me.polygons:
        corners = [Vector(uv[i].uv) for i in p.loop_indices]
        middle = sum(corners, Vector((0, 0))) / len(corners)
        family.append([texels[min(h - 1, max(0, int(q.y * h))), min(w - 1, max(0, int(q.x * w)))]
                       for q in [middle] + [middle.lerp(c, 0.6) for c in corners]])
    votes, _ = families(np.array(family, np.float32).reshape(-1, 3))
    votes = votes.reshape(len(me.polygons), -1)
    named = list(SEEN)
    for p in me.polygons:
        mine = [named[v] for v in votes[p.index]]
        most = max(mine, key=lambda n: (mine.count(n), n == mine[0]))
        if p.center.z > FACE_ABOVE and most not in ("fur", "peach"):
            face[p.index] = 1
    me.attributes.new("modelled_face", "INT", "FACE").data.foreach_set("value", face)
    select_only(body)
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bm = bmesh.new()
    bm.from_mesh(me)
    pieces = len(bm.verts)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    pieces -= len(bm.verts)
    bm.to_mesh(me)
    bm.free()
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.update()
    say("the face Tripo modelled on his head: %d facets; %d seam points welded" % (sum(face), pieces))


def smoothed_normals(me, rounds=None):
    """Which way each point of his surface faces, as if the surface were smooth: worked out
    on a copy smoothed by Taubin rounds (each moves every point halfway to the middle of
    its neighbours, then a little more than that back out, so nothing shrinks). Tripo's
    surface is noisy, many small facets at odd angles, and an edge drawn where it turns
    from the front would wobble with them. The surface itself is not changed: smoothing it
    softens the ears, paws and cheek tufts, which are crisp in Simon's picture."""
    rounds = NORMAL_ROUNDS if rounds is None else rounds
    n = len(me.vertices)
    points = np.empty(n * 3)
    me.vertices.foreach_get("co", points)
    points = points.reshape(-1, 3)
    edges = np.empty(len(me.edges) * 2, np.int64)
    me.edges.foreach_get("vertices", edges)
    edges = edges.reshape(-1, 2)
    count = np.maximum(np.bincount(edges.ravel(), minlength=n), 1)[:, None]

    def middles(p):
        total = np.zeros_like(p)
        np.add.at(total, edges[:, 0], p[edges[:, 1]])
        np.add.at(total, edges[:, 1], p[edges[:, 0]])
        return total / count

    for _ in range(rounds):
        points += 0.5 * (middles(points) - points)
        points -= 0.53 * (middles(points) - points)
    me.calc_loop_triangles()
    tris = np.empty(len(me.loop_triangles) * 3, np.int64)
    me.loop_triangles.foreach_get("vertices", tris)
    tris = tris.reshape(-1, 3)
    a, b, c = points[tris[:, 0]], points[tris[:, 1]], points[tris[:, 2]]
    facet = np.cross(b - a, c - a)
    normals = np.zeros_like(points)
    for k in range(3):
        np.add.at(normals, tris[:, k], facet)
    return normals / (np.linalg.norm(normals, axis=1, keepdims=True) + 1e-12)


def straight_ends(body, where, corners, weights, flat):
    """His cuffs are straight in Simon's picture; Tripo's wobble. Along each forearm
    (elbow to wrist) the place is found where the sleeve gives way to the paw, as the
    texture has it mostly, and the texels close to it are put on their side of a straight
    cut there: fur before it takes the sleeve's tone, suit past it the paw's. (The hems of
    his shorts were tried too: Tripo painted the backs of his legs navy further down than
    the front, and the cut came out too low.) Changes `flat` in place."""
    rig = body.find_armature()
    groups = [g.name for g in body.vertex_groups]
    me = body.data
    part = np.empty(len(me.vertices), object)
    for v in me.vertices:
        best = max(v.groups, key=lambda g: g.weight, default=None)
        part[v.index] = part_of(groups[best.group]) if best else "body"
    texel_part = part[corners[np.arange(len(corners)), weights.argmax(1)]]
    fur = np.isin(flat, [NAMES.index(n) for n in FUR_TONES])
    suit = np.isin(flat, [NAMES.index(n) for n in SUIT_TONES])
    report = []
    for side in ("Left", "Right"):
        for limb, end, start, stop in (("arm", "paw", "ForeArm", "Hand"),):
            a = np.array(rig.data.bones[side + start].head_local)
            b = np.array(rig.data.bones[side + stop].head_local)
            length = np.linalg.norm(b - a)
            along = (b - a) / length
            t = (where - a) @ along
            off = np.linalg.norm((where - a) - np.outer(t, along), axis=1)
            # The forearm and paw only: not his shoulder, not his body or head beside it.
            here = (np.isin(texel_part, [side + " " + limb, side + " " + end]) & (fur | suit)
                    & (t > 0.3 * length) & (t < 1.8 * length) & (off < CUFF_REACH))
            if not here.any():
                continue
            # The cut with fewest texels on the wrong side of it.
            order = np.argsort(t[here])
            ts, is_fur = t[here][order], fur[here][order]
            # wrong[k]: cut before the k-th texel, so fur among the first k, suit among the rest.
            wrong = np.concatenate([[0], np.cumsum(is_fur)]) + np.concatenate([[(~is_fur).sum()], (~is_fur).sum() - np.cumsum(~is_fur)])
            k = int(wrong.argmin())
            cut = ts[min(k, len(ts) - 1)]
            near = here & (np.abs(t - cut) < 0.03)
            def most(of, otherwise):
                found = np.bincount(flat[of], minlength=len(NAMES))
                return found.argmax() if found.any() else NAMES.index(otherwise)
            sleeve = most(near & suit & (t < cut), "suit_dark")
            skin = most(near & fur & (t >= cut), "fur")
            band = here & (np.abs(t - cut) < CUFF_BAND)
            to_suit = band & fur & (t < cut)
            to_fur = band & suit & (t >= cut)
            flat[to_suit] = sleeve
            flat[to_fur] = skin
            report.append("%s %s %d" % (side.lower(), limb, to_suit.sum() + to_fur.sum()))
    say("cuffs cut straight (texels moved):", ", ".join(report))


def flat_texture(body, paint_out_face=True):
    """Makes Tripo's soft texture flat, as a new texture (TEXTURE_FILE, packed in the file
    too) on one material for all of him:

      1. Tripo's texture is spread into the gaps between its islands, so nothing black
         runs in at their edges, and drawn at twice its size, so edges come out smooth.
      2. Each texel goes to the palette: its family (fur, suit ...) by its nearest colour
         in SEEN, its tone by how light it is (TONES).
      3. The face Tripo painted on his head (the facets `read_face` marked, and ink, white
         and red anywhere on his head) is painted out: filled in from the fur round it.
         The flat face is drawn over it later (`add_face`).
      4. Each texel takes the colour most of the texels round it have, twice, for smooth
         edges, and regions smaller than SPECK texels are taken in by the ones round them.
      5. The gaps between the islands are filled from the islands, so the picture can be
         drawn small (its smaller copies mix neighbouring texels) without dark edges.
    """
    me = body.data
    skin = me.materials[0]
    image = skin_image(body)
    original = texels_of(image)
    me.calc_loop_triangles()
    count = len(me.loop_triangles)
    loops = np.empty(count * 3, np.int64)
    me.loop_triangles.foreach_get("loops", loops)
    verts = np.empty(count * 3, np.int64)
    me.loop_triangles.foreach_get("vertices", verts)
    polys = np.empty(count, np.int64)
    me.loop_triangles.foreach_get("polygon_index", polys)
    loops, verts = loops.reshape(-1, 3), verts.reshape(-1, 3)
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    corners = uv.reshape(-1, 2)[loops]

    small, _ = ft.rasterise(corners, original.shape[0])
    spread, _ = ft.grow(original, small >= 0)
    colour = ft.resize(spread, TEXTURE_SIZE)
    tri, bary = ft.rasterise(corners, TEXTURE_SIZE)
    inside = tri >= 0

    family, light = families(colour[inside])
    labels = np.full(tri.shape, ft.EMPTY, np.int64)
    labels[inside] = tone_labels(family, light)

    if paint_out_face:
        points = np.empty(len(me.vertices) * 3, np.float32)
        me.vertices.foreach_get("co", points)
        points = points.reshape(-1, 3)
        where = np.einsum("nk,nkc->nc", bary[inside], points[verts[tri[inside]]])
        marked = np.zeros(len(me.polygons), np.int64)
        me.attributes["modelled_face"].data.foreach_get("value", marked)
        head = where[:, 2] > FACE_ABOVE
        named = list(SEEN)
        painted = (marked[polys[tri[inside]]] == 1) | (head & np.isin(family, [named.index(n) for n in ("ink", "shirt", "tie")]))
        painted |= head & (family == named.index("fur")) & (light < 60)
        # His chin comes down past FACE_ABOVE in front; nothing there is black on purpose.
        painted |= (where[:, 2] > CHIN) & (family == named.index("ink"))
        flat = labels[inside]
        flat[painted] = ft.UNKNOWN
        labels[inside] = flat
        labels, _ = ft.grow(labels, labels >= 0, where=inside)
        labels[labels == ft.UNKNOWN] = NAMES.index("fur")
        # The front of his face is one plain plane of fur in Simon's picture. Tripo painted
        # the shadows of its bumps (under the glasses, round the nose) on it: they go.
        facing = np.einsum("nk,nkc->nc", bary[inside], smoothed_normals(me)[verts[tri[inside]]])
        facing /= np.linalg.norm(facing, axis=1, keepdims=True) + 1e-9
        flat = labels[inside]
        fur = np.isin(flat, [NAMES.index(n) for n in ("fur", "fur_shade", "fur_deep")])
        front = head & fur & (-facing[:, 1] > FACE_FRONT) & (where[:, 2] < FACE_TOP)
        flat[front] = NAMES.index("fur")
        # Tripo had to make up his back, and its suit there is blotchy: it is one dark navy.
        suit = np.isin(flat, [NAMES.index(n) for n in ("suit_light", "suit", "suit_dark")])
        back = suit & (facing[:, 1] > SUIT_BACK)
        flat[back] = NAMES.index("suit_deep")
        straight_ends(body, where, verts[tri[inside]], bary[inside], flat)
        labels[inside] = flat
        say("old face painted out of the texture: %d texels; %d more made plain on the front of his face, "
            "%d on the back of his suit" % (painted.sum(), front.sum(), back.sum()))

    for _ in range(2):
        labels = ft.majority(labels, len(NAMES), EDGE_SMOOTHING, inside)
    labels, specks = ft.drop_specks(labels, inside, SPECK, keep=[NAMES.index(n) for n in SMALL_ON_PURPOSE])
    labels = ft.majority(labels, len(NAMES), EDGE_SMOOTHING, inside)
    # The fur's tones once more, more widely: only fur votes, so the edges of the ink, the
    # ears' insides and the suit stay where they are.
    on_fur = inside & np.isin(labels, [NAMES.index(n) for n in FUR_TONES])
    labels = ft.majority(labels, len(NAMES), FUR_SMOOTHING, on_fur)
    labels, fur_specks = ft.drop_specks(labels, on_fur, FUR_SPECK)
    specks += fur_specks
    shares = np.bincount(labels[inside], minlength=len(NAMES)) / inside.sum()
    labels, _ = ft.grow(labels, inside)

    rgb = np.array([srgb(PALETTE[n]) for n in NAMES], np.float32)[labels]
    flat_image = bpy.data.images.new("CatFlat", TEXTURE_SIZE, TEXTURE_SIZE, alpha=False)
    flat_image.pixels.foreach_set(np.concatenate([rgb, np.ones(rgb.shape[:2] + (1,), np.float32)], -1).ravel())
    os.makedirs(os.path.dirname(TEXTURE_FILE), exist_ok=True)
    flat_image.filepath_raw = TEXTURE_FILE
    flat_image.file_format = "PNG"
    flat_image.save()
    flat_image.filepath = bpy.path.relpath(TEXTURE_FILE) if bpy.data.filepath else TEXTURE_FILE
    flat_image.pack()

    mat = flat_material("CatFlat", PALETTE["fur"])
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    node = nodes.new("ShaderNodeTexImage")
    node.image = flat_image
    node.interpolation = "Linear"
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
    me.materials[0] = mat
    me.materials.append(flat_material("ink", LOOK["ink"]))
    for p in me.polygons:
        p.material_index = 0
    old = {n.image for n in skin.node_tree.nodes if n.type == "TEX_IMAGE" and n.image}
    bpy.data.materials.remove(skin)
    for gone in old:
        bpy.data.images.remove(gone)
    if "modelled_face" in me.attributes:
        me.attributes.remove(me.attributes["modelled_face"])
    me.update()
    say("flat texture, %d specks taken in:" % specks,
        ", ".join("%s %.1f%%" % (n, 100 * s) for n, s in sorted(zip(NAMES, shares), key=lambda t: -t[1]) if s > 0))


# --- the face ----------------------------------------------------------------------------
# Simon wants the glasses, eyes, nose and mouth flat, like a drawing on his head, so they
# can be animated as drawings are (a blink is a dot squashed to a line, a gasp is a mouth
# swapped for an "o"). Tripo modelled them as bumps. The bumps are smoothed back into his
# head, and flat ink shapes are laid on it a hair in front, each on a bone of its own.

# The middle of his head. Bumps slide in along the line to here, and the flat face stands
# off his head along it.
HEAD_MIDDLE = Vector((0.0, -0.03, 0.66))
FACE_LIFT = 0.0035
SMOOTH_ROUNDS = 25
BUMP_REACH = 0.012
# A part that is only shown in some clips (the open mouth) is kept at this
# size, tucked inside his head round its bone, which sits TUCK behind his face. A clip
# shows it by scaling the bone by SHOW.
HIDDEN = 0.01
SHOW = 1 / HIDDEN
TUCK = 0.012

# The shapes, as seen from the front (x across, z up), measured off Tripo's model. His left
# side; the right is the mirror.
EYE_AT, EYE_SIZE = (0.092, 0.663), 0.02
# How far a dot may slide when he looks about, before it reaches his glasses.
EYE_ROOM = (0.016, 0.014)
LENS = (0.045, 0.185, 0.618, 0.732)   # middle line of the frame: inner, outer, bottom, top
LENS_CUT, LENS_CORNER = 0.022, 0.008  # the big cut corners (top inner, bottom outer), the rest
FRAME = 0.02                          # how thick the frames are
TEMPLE_Z, TEMPLE_BACK = 0.703, -0.07  # the arms go back along his head to here
NOSE = [(-0.026, 0.612), (0.026, 0.612), (0.0, 0.584)]
MOUTH_AT = (0.0, 0.566)
# The open mouth: an oval hanging from where the two curves of the ω meet. Its bone is at
# its top, so making it bigger opens it downward, still hanging from the ω.
OPEN_AT, OPEN_SIZE = (0.0, 0.534), (0.019, 0.025)
OPEN_TOP = OPEN_AT[1] + OPEN_SIZE[1]
STROKE = 0.013


def surface(tree, x, z):
    """The point on his head straight in from the front at (x, z)."""
    hit = tree.ray_cast(Vector((x, -1.0, z)), Vector((0, 1, 0)))[0]
    if hit is None:
        raise SystemExit("Nothing on his face at x %.3f, z %.3f." % (x, z))
    return hit


def outward(point):
    return (point - HEAD_MIDDLE).normalized()


def clear_face(body):
    """Smooths the modelled face (raised glasses, eyes, nose and mouth) back into his head.
    Every point of those facets, and two rings round them, slides along the line to the
    middle of his head to the average of its neighbours' distance, over and over, with the
    head round them held still. Seen from the front nothing moves, so the facets keep
    their shape; only the bumps go. A part with nothing still round it (a loose eyeball,
    say) is taken out."""
    me = body.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    marked = bm.faces.layers.int["modelled_face"]
    bumps = {v.index for f in bm.faces if f[marked] for v in f.verts}
    # Everything near a bump moves, by distance and not by rings of edges: the tip of the
    # nose is a fan of tiny facets, and rings would stop short of its middle.
    near_bump = KDTree(len(bumps))
    for i in bumps:
        near_bump.insert(bm.verts[i].co, i)
    near_bump.balance()
    moving = {v.index for v in bm.verts
              if v.co.z > FACE_ABOVE - 0.03 and near_bump.find(v.co)[2] < BUMP_REACH}
    moving |= {e.other_vert(bm.verts[i]).index for i in moving for e in bm.verts[i].link_edges}
    near = {i: [e.other_vert(bm.verts[i]).index for e in bm.verts[i].link_edges] for i in moving}
    held = [i for i in moving if any(j not in moving for j in near[i])]
    reached, todo = set(held), list(held)
    while todo:
        for j in near[todo.pop()]:
            if j in moving and j not in reached:
                reached.add(j)
                todo.append(j)
    loose = moving - reached
    reach = [(v.co - HEAD_MIDDLE).length for v in bm.verts]
    for _ in range(400):
        settled = {i: sum(reach[j] for j in near[i]) / len(near[i]) for i in reached}
        for i, r in settled.items():
            reach[i] = r
    for i in reached:
        v = bm.verts[i]
        v.co = HEAD_MIDDLE + outward(v.co) * reach[i]
    # The sides of a bump end up folded flat on top of each other: slivers that catch the
    # light as thin lines. A few rounds of each point to the middle of its neighbours pull
    # them apart into even facets. Too few rounds to flatten the face itself.
    region = {bm.verts[i] for i in reached}
    if loose:
        bmesh.ops.delete(bm, geom=[bm.verts[i] for i in loose], context="VERTS")
    inner = [v for v in region if all(e.other_vert(v) in region for e in v.link_edges)]
    for _ in range(SMOOTH_ROUNDS):
        middles = [sum((e.other_vert(v).co for e in v.link_edges), Vector()) / len(v.link_edges) for v in inner]
        for v, middle in zip(inner, middles):
            v.co = middle
    bm.to_mesh(me)
    bm.free()
    me.update()
    say("modelled face smoothed into his head: %d points, %d loose ones taken out" % (len(reached), len(loose)))


# Flat shapes, in front-view coordinates (2D vectors: x, z), as (points, faces).

def densify(points, step, closed=False):
    ends = list(points) + ([points[0]] if closed else [])
    out = []
    for a, b in zip(ends, ends[1:]):
        n = max(1, math.ceil((b - a).length / step))
        out += [a.lerp(b, k / n) for k in range(n)]
    return out if closed else out + [ends[-1]]


def band(points, width, closed=False):
    """A band `width` wide along a line of points, mitred at the corners. It has a middle
    row as well as its two edges, so it rides over a ridge in his head, not through it."""
    n = len(points)
    left, right = [], []
    for i in range(n):
        ways = []
        if closed or i > 0:
            ways.append((points[i] - points[i - 1]).normalized())
        if closed or i < n - 1:
            ways.append((points[(i + 1) % n] - points[i]).normalized())
        along = sum(ways, Vector((0, 0))).normalized()
        side = Vector((-along.y, along.x))
        reach = width / 2 / max(side.dot(Vector((-ways[0].y, ways[0].x))), 0.3)
        left.append(points[i] + side * reach)
        right.append(points[i] - side * reach)
    quads = []
    for i in range(n if closed else n - 1):
        j = (i + 1) % n
        quads += [(i, j, 2 * n + j, 2 * n + i), (2 * n + i, 2 * n + j, n + j, n + i)]
    return left + right + list(points), quads


def filled(outline, rings=2):
    """A shape filled from its middle (it must be roughly round, or convex)."""
    middle = sum(outline, Vector((0, 0))) / len(outline)
    n = len(outline)
    points = [middle] + [middle.lerp(p, r / rings) for r in range(1, rings + 1) for p in outline]
    faces = [(0, 1 + s, 1 + (s + 1) % n) for s in range(n)]
    for r in range(rings - 1):
        a, b = 1 + r * n, 1 + (r + 1) * n
        faces += [(a + s, b + s, b + (s + 1) % n, a + (s + 1) % n) for s in range(n)]
    return points, faces


def oval(middle, across, up, sides=24):
    return filled([Vector(middle) + Vector((math.cos(a) * across, math.sin(a) * up))
                   for a in (2 * math.pi * s / sides for s in range(sides))])


def arc(middle, radius, start, end, step=0.005):
    n = max(2, math.ceil(abs(end - start) * radius / step))
    return [Vector(middle) + Vector((math.cos(a), math.sin(a))) * radius
            for a in (start + (end - start) * k / n for k in range(n + 1))]


def stroke(points, width=STROKE):
    """A line drawn with a round-ended pen."""
    parts = [band(densify(points, 0.005), width)]
    for end in (points[0], points[-1]):
        parts.append(oval(end, width / 2, width / 2, 12))
    return join_flat(parts)


def join_flat(parts):
    points, faces = [], []
    for more, their in parts:
        faces += [tuple(i + len(points) for i in f) for f in their]
        points += list(more)
    return points, faces


def rounded(points, times=3):
    for _ in range(times):
        points = [q for a, b in zip(points, points[1:] + points[:1]) for q in (a.lerp(b, 0.25), a.lerp(b, 0.75))]
    return points


def lens(sign):
    x0, x1, z0, z1 = LENS
    c, r = LENS_CUT, LENS_CORNER
    corners = [(x0 + r, z0), (x1 - c, z0), (x1, z0 + c), (x1, z1 - r), (x1 - r, z1), (x0 + c, z1),
               (x0, z1 - c), (x0, z0 + r)]
    return band(densify([Vector((sign * x, z)) for x, z in corners], 0.006, closed=True), FRAME, closed=True)


def temple(tree, sign):
    """A glasses arm, in 3D: from the outer edge of the frame round the side of his head to
    TEMPLE_BACK, as a band FRAME high, found by looking in at his head from all round."""
    def hit(angle, z):
        way = Vector((sign * math.sin(angle), -math.cos(angle), 0))
        start = Vector((HEAD_MIDDLE.x, HEAD_MIDDLE.y, z)) + way
        found = tree.ray_cast(start, -way)[0]
        if found is None:
            raise SystemExit("Nothing on the side of his head at %.0f degrees." % math.degrees(angle))
        return found
    first = surface(tree, sign * (LENS[1] - FRAME * 0.25), TEMPLE_Z)
    angle = math.atan2(abs(first.x), -(first.y - HEAD_MIDDLE.y))
    points, faces = [], []
    while angle < math.radians(115):
        low, high = hit(angle, TEMPLE_Z - FRAME / 2), hit(angle, TEMPLE_Z + FRAME / 2)
        points += [low, high]
        if len(points) > 2:
            k = len(points)
            faces.append((k - 4, k - 2, k - 1, k - 3))
        if (low.y + high.y) / 2 > TEMPLE_BACK:
            break
        angle += math.radians(2.5)
    return points, faces


def fit_circle(pairs):
    """The middle (a, b) of the circle nearest to points (a, b)."""
    a = np.array([[p, q, 1.0] for p, q in pairs])
    rhs = -np.array([p * p + q * q for p, q in pairs])
    d, e, _ = np.linalg.lstsq(a, rhs, rcond=None)[0]
    return -d / 2, -e / 2


def eye_pivot(tree, sign):
    """Where the eye bone turns from, so a turn slides the dot over his face and not into
    it or off it: the middle of the bend of his face round the eye, across and up."""
    x, z = sign * EYE_AT[0], EYE_AT[1]
    on = surface(tree, x, z)
    steps = (-0.05, -0.025, 0.0, 0.025, 0.05)
    across = [surface(tree, x + d, z) for d in steps]
    up = [surface(tree, x, z + d) for d in steps]
    cx, cy1 = fit_circle([(p.x, p.y) for p in across])
    cz, cy2 = fit_circle([(p.z, p.y) for p in up])
    pivot = Vector((cx, (cy1 + cy2) / 2, cz))
    if not 0.12 <= (on - pivot).length <= 0.45:
        pivot = on - outward(on) * 0.25
    return on, pivot


def add_face(rig, body):
    """Lays the flat face on his head and gives each part its bone:

      eyeL, eyeR       turn from deep behind his face (the app turns these to look at
                       the pointer), so the dot slides over his face
      pupil.L, .R      the dots, on the eye bones: squashed flat for a blink
      glasses          frames, bridge and arms
      mouth            the line from his nose and the ω: always there, whatever he
                       does, so he always reads as a cat (Simon's rule)
      mouth.open       a small open mouth hanging under the middle of the ω, for a gasp
                       or talking; tucked away until a clip shows it. It is only ever
                       added under the ω, never shown in its place.

    No brows: Simon does not want them. Anger is in his eyes and his body. His nose
    stays on Head."""
    me = body.data
    bm = bmesh.new()
    bm.from_mesh(me)
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    ink = next(m for m in me.materials if m and m.name == "ink")

    def front(shape):
        """A front-view shape laid on his head: each point taken straight back onto it."""
        points, faces = shape
        return [surface(tree, p.x, p.y) for p in points], faces

    parts = []   # (3D points on his head, faces, bone, tucked)
    for side, sign in (("L", 1), ("R", -1)):
        parts.append(front(oval((sign * EYE_AT[0], EYE_AT[1]), EYE_SIZE, EYE_SIZE)) + ("pupil." + side, False))
        parts.append(front(lens(sign)) + ("glasses", False))
        parts.append(temple(tree, sign) + ("glasses", False))
    bridge = band(densify([Vector((-LENS[0], 0.708)), Vector((LENS[0], 0.708))], 0.006), FRAME)
    parts.append(front(bridge) + ("glasses", False))
    parts.append(front(filled(rounded([Vector(p) for p in NOSE]))) + ("Head", False))
    mx, mz = MOUTH_AT
    bend = 0.035
    mouth = join_flat([stroke([Vector((0.0, 0.592)), Vector((mx, mz + 0.004))]),
                       stroke(arc((mx - bend, mz + 0.005), bend, -0.02, -math.pi + 0.15)),
                       stroke(arc((mx + bend, mz + 0.005), bend, -math.pi + 0.02, -0.15))])
    parts.append(front(mouth) + ("mouth", False))
    parts.append(front(oval(OPEN_AT, *OPEN_SIZE)) + ("mouth.open", True))

    # The bones.
    extra, looks = {}, []
    for side, sign in (("L", 1), ("R", -1)):
        on, pivot = eye_pivot(tree, sign)
        extra["eye" + side] = (pivot, on, "Head", True)
        extra["pupil." + side] = (on - outward(on) * 0.0005, on + outward(on) * 0.03, "eye" + side, True)
        looks.append((on - pivot).length)
    for name, (x, z) in (("glasses", (0.0, 0.708)), ("mouth", MOUTH_AT), ("mouth.open", (OPEN_AT[0], OPEN_TOP))):
        on = surface(tree, x, z)
        extra[name] = (on - outward(on) * TUCK, on + outward(on) * 0.03, "Head", True)
    add_bones(rig, extra)

    mesh = bpy.data.meshes.new("Face")
    shape = bpy.data.objects.new("Face", mesh)
    bpy.context.scene.collection.objects.link(shape)
    mesh.materials.append(ink)
    group = {}
    fb = bmesh.new()
    deform = fb.verts.layers.deform.verify()
    for points, faces, bone, tucked in parts:
        if bone not in group:
            group[bone] = shape.vertex_groups.new(name=bone).index
        tuck_at = extra[bone][0] if tucked else None
        made = []
        for p in points:
            p = p + outward(p) * FACE_LIFT
            if tuck_at is not None:
                p = tuck_at + (p - tuck_at) * HIDDEN
            v = fb.verts.new(p)
            v[deform][group[bone]] = 1.0
            made.append(v)
        for f in faces:
            new = fb.faces.new([made[i] for i in f])
            new.smooth = False
            new.normal_update()
            if new.normal.dot(outward(new.calc_center_median())) < 0:
                new.normal_flip()
    fb.to_mesh(mesh)
    fb.free()
    for obj in bpy.context.view_layer.objects:
        obj.select_set(obj in (shape, body))
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    reach = sum(looks) / 2
    say("flat face laid on, %d shapes; eyes turn from %.3f behind his face: lookAcross %.1f, lookUp %.1f"
        % (len(parts), reach, math.degrees(math.asin(EYE_ROOM[0] / reach)),
           math.degrees(math.asin(EYE_ROOM[1] / reach))))


# --- clean normals, for the light -------------------------------------------------------------
# The app can light him in two tones (`toon` in cat.tuning.json): lit where he faces the
# light, a shadow tone where he turns away. Which way a point faces is its normal, and
# Tripo's surface is lumpy: its own normals would put a speck of shadow on every bump.
# So each point's normal is taken from a simple shape for its part of him, blended across
# the joins by his skin weights. The surface itself is not changed.
ROUNDNESS = 3        # the rounded boxes: 2 is an egg, higher is boxier with rounder corners
EAR_ROUNDS = 10      # the ears keep their own crisp planes, only lightly smoothed


def part_of(bone):
    """Which simple shape a bone's points take their facing from."""
    if bone in ("Head", "Neck", "HeadTop_End", "glasses", "mouth", "mouth.open") or bone.startswith(("eye", "pupil")):
        return "head"
    if bone.startswith("ear."):
        return "ears"
    if bone in ("card", "cigarette"):
        return "card"
    for side in ("Left", "Right"):
        if bone.startswith(side):
            rest = bone[len(side):]
            if rest in ("Shoulder", "Arm", "ForeArm"):
                return side + " arm"
            if rest.startswith("Hand"):
                return side + " paw"
            if rest in ("UpLeg", "Leg"):
                return side + " leg"
            if rest in ("Foot", "ToeBase", "Toe_End"):
                return side + " foot"
    return "body"


def clean_normals(rig, body):
    """Sets every point's normal from its part's simple shape (see the note above): a
    rounded box fitted round the head, the body, each paw and each foot, a tube down each
    arm (shoulder to wrist) and leg (hip to ankle). The ears keep their own facing, lightly
    smoothed; the card and the cigarette keep their flat faces. Ink on his face faces as his head does there."""
    me = body.data
    n = len(me.vertices)
    points = np.empty(n * 3)
    me.vertices.foreach_get("co", points)
    points = points.reshape(-1, 3)
    groups = [g.name for g in body.vertex_groups]
    kinds = sorted(set(part_of(g) for g in groups))
    share = np.zeros((n, len(kinds)))
    for v in me.vertices:
        for g in v.groups:
            share[v.index, kinds.index(part_of(groups[g.group]))] += g.weight
    main = share.argmax(1)
    skin = np.zeros(n, bool)
    for poly in me.polygons:
        if poly.material_index == 0:
            skin[list(poly.vertices)] = True
    own = smoothed_normals(me, EAR_ROUNDS)

    def rounded_box(where):
        lo, hi = points[where].min(0), points[where].max(0)
        middle, half = (lo + hi) / 2, (hi - lo) / 2
        d = (points - middle) / half
        return np.sign(d) * np.abs(d) ** (ROUNDNESS - 1) / half

    def tube(start, end):
        start, end = np.array(start), np.array(end)
        along = (end - start) / np.linalg.norm(end - start)
        d = points - start
        return d - np.outer(d @ along, along)

    def joint(name):
        return rig.data.bones[name].head_local

    normals = np.zeros((n, 3))
    for k, kind in enumerate(kinds):
        side = kind.split()[0]
        if kind.endswith(" arm"):
            facing = tube(joint(side + "Arm"), joint(side + "Hand"))
        elif kind.endswith(" leg"):
            facing = tube(joint(side + "UpLeg"), joint(side + "Foot"))
        elif kind in ("ears", "card"):
            facing = own
        else:
            facing = rounded_box((main == k) & skin)
        facing = facing / (np.linalg.norm(facing, axis=1, keepdims=True) + 1e-12)
        normals += share[:, k:k + 1] * facing
    normals /= np.linalg.norm(normals, axis=1, keepdims=True) + 1e-12

    corner_point = np.empty(len(me.loops), np.int64)
    me.loops.foreach_get("vertex_index", corner_point)
    corners = normals[corner_point]
    card = {i for i, m in enumerate(me.materials) if m and m.name.startswith(("card", "prop"))}
    for poly in me.polygons:
        poly.use_smooth = True
        if poly.material_index in card:
            corners[poly.loop_start:poly.loop_start + poly.loop_total] = poly.normal
    me.normals_split_custom_set([tuple(c) for c in corners])
    say("normals for the light taken from simple shapes:", ", ".join(kinds))


# --- the report card ---------------------------------------------------------------------
# As on the blockout: built at a tenth of its size round the card bone's head, inside his
# chest, and shown by scaling the bone up ten. Here it sits further out, in front of his
# rounder jacket.
CARD_PIVOT = Vector((0.0, -0.03, 0.33))


def add_card(rig, body):
    add_bones(rig, {"card": (CARD_PIVOT, CARD_PIVOT + Vector((0, -0.06, 0)), "Spine2", True)})
    bm = bmesh.new()
    slots = {"white": LOOK["shirt"], "red": LOOK["tie"], "navy": LOOK["suit"]}
    names = list(slots)

    def box(colour, at, half):
        made = bmesh.ops.create_cube(bm, size=2.0)
        for v in made["verts"]:
            v.co = CARD_PIVOT + (Vector(at) + Vector((v.co.x * half[0], v.co.y * half[1], v.co.z * half[2]))) * 0.1
        for f in {f for v in made["verts"] for f in v.link_faces}:
            f.material_index = names.index(colour)
            f.smooth = False

    box("white", (0, -0.21, 0.04), (0.11, 0.004, 0.075))
    box("red", (-0.05, -0.216, 0.06), (0.025, 0.003, 0.03))
    for i in range(3):
        box("navy", (0.04, -0.216, 0.085 - i * 0.03), (0.045, 0.003, 0.006))
    mesh = bpy.data.meshes.new("Card")
    bm.to_mesh(mesh)
    bm.free()
    for name in names:
        mesh.materials.append(flat_material("card_" + name, slots[name]))
    card = bpy.data.objects.new("Card", mesh)
    bpy.context.scene.collection.objects.link(card)
    group = card.vertex_groups.new(name="card")
    group.add(list(range(len(mesh.vertices))), 1.0, "REPLACE")
    for obj in bpy.context.view_layer.objects:
        obj.select_set(obj in (card, body))
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    say("card built in his chest")


# --- the smoke break ---------------------------------------------------------------------
# Simon: "what if he smokes", then: his idle is a smoke break, and wait is that with the
# restless foot. A cigarette in his right paw. His arm stays stiff, one piece from the
# shoulder, as he wants every arm (no elbow bend): it swings up to his face and his head
# dips to meet it, so the paw comes to his mouth. Simon's drawing: the cigarette hangs from
# the paw at the corner of his mouth, down and out over his shoulder, away from his face,
# the lit end lowest. Down by his side it points forward and down. The cigarette turns in
# his paw between the two (its own bone turns; the arm does not bend). It is built tucked
# away (HIDDEN) and shown by scaling its bone, so no other clip shows it.
#
# The smoke is not in the model. Simon found drawn smoke (puffs, then ribbons) awful, so the
# app makes real smoke with SceneKit's particles (AvatarKit's Smoke.swift). The model only
# says where and when: `cig_tip`, a bone keyed on every frame to the cigarette's lit end,
# `smoke_mouth` at his mouth for the breath out, and two marks in the clip, `drag` (the
# cigarette is at his mouth) and `puff` (he breathes out).

# The right arm up at his face, and his head's dip to meet it: a search over the turns for
# the paw nearest his mouth, in front of his face, then looked at.
SMOKE_DRAG = dict(fwd=1.8, out=0.2, turn=-1.1)
SMOKE_DIP = 0.25
SMOKE_LIFT = dict(fwd=1.0, out=0.35, turn=-0.5)
# Down by his side and in close, like the free arm (Simon: the arms stood out), held a
# little forward so the cigarette is clear of his leg.
SMOKE_DOWN = dict(fwd=0.3, out=-0.08)
# Which way the cigarette points out of his paw, in each arm pose (x to his left, y away
# from you, z up). At the drag: 60 degrees below level, out to his right and a little
# toward you, so the lit end is the lowest, outermost point, clear of his face.
CIG_DRAG = Vector((-0.41, -0.287, -0.866)).normalized()
CIG_LIFT = Vector((-0.55, -0.6, -0.58)).normalized()
CIG_DOWN = Vector((-0.3, -0.8, -0.52)).normalized()
CIG_RADIUS = 0.011
CIG_LENGTH = 0.085
# White all along, a grey ring of ash and an orange lit end.
CIG_COLOURS = {"paper": "EFEDEB", "filter": "E6E1D8", "ash": "9A9692", "ember": "EE7A2E"}
# Where the app's smoke is told what he is doing: from DRAG_AT his arm swings up for a
# drag and the stream from the lit end stops (swung fast it breaks into dots, and at his
# mouth it would only cloud his face); on PUFF_AT his arm is back down and he breathes
# out (his mouth opens on 44), and it starts again.
DRAG_AT = 10
PUFF_AT = 46
SMOKING_LENGTH = 192          # 8 s: a drag and the smoke out, then standing, breathing


def pose_now(rig, turns):
    """Puts turns of the blockout's bones on the rig as make_action keys them, to measure."""
    for name, value in turns.items():
        for target, share in BONE_MAP[name]:
            bone = rig.pose.bones[target]
            bone.rotation_mode = "QUATERNION"
            m, _ = cat.local_axes(bone)
            turn = Quaternion().slerp(Euler(value, "XYZ").to_quaternion(), share)
            bone.rotation_quaternion = (m.inverted() @ turn.to_matrix() @ m).to_quaternion()
    bpy.context.view_layer.update()


def mouth_front(rig):
    bone = rig.pose.bones["mouth"]
    return bone.head + (bone.tail - bone.head).normalized() * TUCK


def hand_turn(rig, arm):
    """How the right paw is turned from rest with the arm in `arm` (armature axes)."""
    cat.rest(rig)
    pose_now(rig, {"upper_arm.R": cat.world_turn("upper_arm.R", **arm)})
    hand = rig.pose.bones["RightHand"]
    turned = hand.matrix.to_3x3().normalized() @ hand.bone.matrix_local.to_3x3().inverted()
    cat.rest(rig)
    bpy.context.view_layer.update()
    return turned


def cigarette_turn(rig, arm, pointing):
    """The cigarette bone's turn (armature axes, about the end in his paw) that points it
    along `pointing` with the arm in `arm`."""
    along = (Vector(rig["cig_end"]) - Vector(rig["cig_start"])).normalized()
    want = hand_turn(rig, arm).inverted() @ pointing
    return tuple(along.rotation_difference(want).to_euler("XYZ"))


def add_smoke(rig, body):
    # Where the cigarette lies with his arm up at his face, carried back to the rest pose.
    cat.rest(rig)
    bpy.context.view_layer.update()
    mouth_at_rest = mouth_front(rig)
    pose_now(rig, {"upper_arm.R": cat.world_turn("upper_arm.R", **SMOKE_DRAG),
                   "head": cat.world_turn("head", fwd=SMOKE_DIP)})
    hand = rig.pose.bones["RightHand"]
    wrist = hand.head.copy()
    tip = wrist + (wrist - rig.pose.bones["RightForeArm"].head).normalized() * 0.04
    start = tip + Vector((0.0, -0.012, 0.0))
    back = hand.bone.matrix_local @ hand.matrix.inverted()
    start, end = back @ start, back @ (start + CIG_DRAG * CIG_LENGTH)
    cat.rest(rig)
    bpy.context.view_layer.update()
    rig["cig_start"], rig["cig_end"] = list(start), list(end)

    # Where the smoke comes from: the lit end (moved there on every frame by key_tip) and,
    # for the breath out, just in front of his mouth. Neither moves the mesh.
    breath_at = mouth_at_rest + Vector((0.0, -0.025, -0.005))
    add_bones(rig, {"cigarette": (start, start + (end - start).normalized() * 0.03, "RightHand", True),
                    "cig_tip": (end, end + Vector((0, 0, 0.03)), "root", False),
                    "smoke_mouth": (breath_at, breath_at + Vector((0, -0.03, 0)), "Head", False)})

    bm = bmesh.new()
    slots = dict(CIG_COLOURS)
    names = list(slots)
    owner = {}
    length = (end - start).length
    turn_to = Vector((0, 0, 1)).rotation_difference((end - start).normalized()).to_matrix()

    def piece(colour, bone, verts, pivot):
        for v in verts:
            v.co = pivot + (v.co - pivot) * HIDDEN
            owner[v] = bone
        for f in {f for v in verts for f in v.link_faces}:
            f.material_index = names.index(colour)
            f.smooth = False

    # Filter in his paw, the paper, a ring of ash and the lit end.
    for colour, a, b in (("filter", 0.0, 0.022), ("paper", 0.022, length - 0.012),
                         ("ash", length - 0.012, length - 0.005), ("ember", length - 0.005, length)):
        made = bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=CIG_RADIUS, radius2=CIG_RADIUS, depth=b - a)
        for v in made["verts"]:
            v.co = start + turn_to @ (v.co + Vector((0, 0, (a + b) / 2)))
        piece(colour, "cigarette", made["verts"], start)

    mesh = bpy.data.meshes.new("Smoke")
    bm.verts.index_update()
    order = {v.index: owner[v] for v in bm.verts}
    bm.to_mesh(mesh)
    bm.free()
    for name in names:
        mesh.materials.append(flat_material("prop_" + name, slots[name]))
    props = bpy.data.objects.new("Smoke", mesh)
    bpy.context.scene.collection.objects.link(props)
    for bone in sorted(set(order.values())):
        group = props.vertex_groups.new(name=bone)
        group.add([i for i, b in order.items() if b == bone], 1.0, "REPLACE")
    for obj in bpy.context.view_layer.objects:
        obj.select_set(obj in (props, body))
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    say("cigarette (%.3f long) in his right paw; cig_tip at its lit end, smoke_mouth at his mouth" % length)


# --- the clips ---------------------------------------------------------------------------
# The blockout's clips, as they are, except where his shape gets in the way: a head twice
# as wide as the blockout's and arms that are short for it, so a paw cannot reach his chin
# or his glasses, and arms straight up go into his head. Each change below keys the same
# bones on the same frames as the blockout, with numbers found by moving the paw to where
# it should be on this body (a search over the turns, then looked at). `turn` swings an
# arm that is already forward in toward his middle, which the blockout never needed.

def fix_suspicious(c):
    # Simon: the body is watch's (standing straight, paws behind his back); only the face
    # (eyes narrowed, ears out flat) and the head tilt are suspicious's.
    face_and_tilt = {k: v for k, v in c.keys.items() if k[0] in ("head", "eyeL", "eyeR", "ear.L", "ear.R")}
    c.keys = {k: v for k, v in cat.clip_watch().keys.items() if k[0] not in ("ear.L", "ear.R")}
    c.keys.update(face_and_tilt)


def fix_point(c):
    # Up beside his glasses (it cannot reach them), then the paw thrust straight at you.
    for f in (5, 11):
        c.pose(f, "upper_arm.R", fwd=2.2, out=0.1).pose(f, "paw.R", fwd=0.6)
    for f in (14, 24):
        c.pose(f, "upper_arm.R", fwd=1.8, out=-0.4, turn=-0.8).pose(f, "paw.R", fwd=0.3)
    # On the way back down the paw goes round his belly, not through it.
    c.pose(27, "upper_arm.R", fwd=1.0, out=0.05, turn=-0.4)


def fix_close(c):
    # Wound up high beside his head, not into it, then the bonk lands in front of him, out
    # to his right side, not across his tummy: on the desk it comes down on the window's
    # red close button beside him, and from the front a paw across his tummy hardly shows.
    for f in (8, 11):
        c.pose(f, "upper_arm.R", fwd=-0.5, out=1.9)
    c.pose(11, "paw.R", fwd=0.4)
    for f in (13, 17):
        c.pose(f, "upper_arm.R", fwd=1.0, out=0.1).pose(f, "paw.R", fwd=0.4)


def fix_carry(c):
    # Simon: the arms were narrow and squeezed his body. They are stiff (no elbow bend) and
    # out wide in front of him, paws about 0.54 apart. Then: the thing he held clipped into
    # his face, because his paws were nearly up at his chin. So they are as low and as far
    # out in front as his short arms go (paws 0.33 to 0.40 up, his chin is at 0.5), and he
    # no longer leans back, which tipped them up and in. A wide folder 0.16 tall and 0.03
    # thick, its middle just under and in front of his paws, clears his head by 0.05 and his
    # body in every frame (checked over every point of him, not by eye).
    q = c.length // 4
    for f, lift in ((1, 0), (1 + q, -0.05), (1 + 2 * q, 0), (1 + 3 * q, -0.05)):
        c.pair(f, "upper_arm", fwd=0.9 + lift, out=0.3, turn=-0.2)
    c.pair(1, "paw")
    c.pose(1, "spine")


def fix_present(c):
    # Paws on the two edges of the card. On the way up they go round his belly.
    c.pair(3, "upper_arm", fwd=0.45, out=0.05, turn=-0.15)
    c.pair(6, "upper_arm", fwd=1.0, out=-0.1, turn=-0.5)
    for f in (10, 30):
        c.pair(f, "upper_arm", fwd=1.3, out=0.0, turn=-0.8).pair(f, "paw")


def fix_emerge(c):
    # Arms up and out like a V: straight up they would be inside his head.
    c.pair(1, "upper_arm", out=1.95).pair(4, "upper_arm", out=1.9)


def fix_retreat(c):
    c.pair(8, "upper_arm", out=1.9).pair(11, "upper_arm", out=2.0).pair(16, "upper_arm", out=2.0)


# Faces, now that his face is drawn on: a part tucked away is shown by scaling its bone by
# SHOW, and his usual mouth is put away by scaling it down to nothing. Depth is never
# scaled, so nothing sinks into his head or stands off it.

def face(c, frame, bone, across=1.0, up=1.0):
    c._put(bone, "size", frame, (across, 1.0, up))


def show(c, frame, bone):
    c._put(bone, "size", frame, (SHOW, SHOW, SHOW))


def tuck(c, frame, bone):
    c._put(bone, "size", frame, (1.0, 1.0, 1.0))


def open_mouth(c, frames, wide=1.0):
    """The open mouth shown under his ω from the first frame to the last, and tucked away
    again. The ω itself is never touched (Simon: he must always read as a cat)."""
    first, last = frames
    tuck(c, first - 1, "mouth.open")
    c._put("mouth.open", "size", first, (SHOW * wide, SHOW, SHOW * wide))
    c._put("mouth.open", "size", last, (SHOW * wide, SHOW, SHOW * wide))
    tuck(c, last + 1, "mouth.open")


def face_notice(c):
    # A gasp: the mouth falls open under the ω from the pop until he has landed.
    tuck(c, 1, "mouth.open")
    open_mouth(c, (5, 13))


def face_scold(c):
    # Cross the whole way through: his eyes narrowed to slits. And he tells you off: the
    # mouth opens under the ω with each tap of his paw.
    for eye in ("eyeL", "eyeR"):
        c.size(1, eye, 1.15, 0.45)
    tuck(c, 1, "mouth.open")
    for tap in SCOLD_TAPS:
        open_mouth(c, (tap - 1, tap + 2))


def face_present(c):
    # Pleased with himself: eyes squeezed half shut while he holds the card up.
    for eye in ("eyeL", "eyeR"):
        c.size(1, eye).size(8, eye).size(10, eye, 1.1, 0.55).size(30, eye, 1.1, 0.55).size(34, eye)


def fix_notice(c):
    face_notice(c)


def fix_scold(c):
    face_scold(c)


def fix_present_and_face(c):
    fix_present(c)
    face_present(c)


# Where scold's taps land (cat.clips.json's marks for it).
SCOLD_TAPS = (13, 22)

FIXES = {"suspicious": fix_suspicious, "point": fix_point, "close": fix_close, "carry": fix_carry,
         "present": fix_present_and_face, "emerge": fix_emerge, "retreat": fix_retreat,
         "notice": fix_notice, "scold": fix_scold}


def words(bone, turn):
    """`cat.world_turn` backwards: the fwd, out and turn a key was made from."""
    d = cat.direction(bone)
    toward = 1.0 if d.z > 0.01 else (-1.0 if d.z < -0.01 else 1.0)
    side = cat.SIDE[bone]
    outward = (1.0 if d.z >= 0 else -1.0) * side
    return turn[0] * toward, turn[1] * outward, turn[2] * side


def hang_arms(c):
    """An arm by his side in the blockout's clips (no twist, out from 0 to 0.12, swung no
    more than 0.75 either way, as walking and marching swing it) hangs in at HANG instead,
    and keeps its swing. An arm a clip leaves out while it keys the other one hangs there
    too. A clip that keys neither arm is left alone: blink plays over the others."""
    arms = ("upper_arm.L", "upper_arm.R")
    if not any((arm, "rot") in c.keys for arm in arms):
        return
    for arm in arms:
        frames = c.keys.setdefault((arm, "rot"), {1: (0.0, 0.0, 0.0)})
        for f, turn in frames.items():
            fwd, out, twist = words(arm, turn)
            if abs(twist) < 1e-6 and -1e-6 <= out <= 0.12 + 1e-6 and abs(fwd) <= 0.75 + 1e-6:
                frames[f] = cat.world_turn(arm, fwd=fwd + HANG["fwd"], out=HANG["out"])


# --- how he walks: three to choose from ---------------------------------------------------
# Simon found the first walk too fast and far too bouncy (most of it was the app's own hop,
# about 11 a second, on top of the clip's bob), then the calm one too slow with no bounce.
#   original  the blockout's clips as first made
#   between   Simon's pick, "somewhere between 1 and 2": halfway between the original and
#             middle, about 80% of the first bob and squash, the first's step rhythm, and
#             middle's sharp landing
#   middle    brisk little steps, each with one clear bounce: about 60% of the first bob
#             and squash, sharp where the foot lands (a hop per step, in time with his feet)
#   calm      the slow, soft waddle
# WALK is the one built; try another with `-- cat_real.blend --force --walk calm`. The app's
# speeds go with it (DeskAvatarCharacter: -deskWalkSpeed, -deskMarchSpeed, -deskHop).
WALKS = {
    "between": {
        "walk": dict(length=24, stride=0.41, bob=0.028, squash=0.04, swing=0.43, roll=0.078),
        "carry": dict(length=28, stride=0.3, bob=0.024, squash=0.056, swing=0, roll=0.068, arms=False),
        "march": dict(length=20, stride=0.5, bob=0.036, squash=0.088, swing=0.68, roll=0.095, shin=0.29,
                      head_level=0.038),
        "sharp": True,
    },
    "middle": {
        "walk": dict(length=28, stride=0.42, bob=0.021, squash=0.03, swing=0.4, roll=0.075),
        "carry": dict(length=32, stride=0.3, bob=0.018, squash=0.042, swing=0, roll=0.065, arms=False),
        "march": dict(length=20, stride=0.5, bob=0.027, squash=0.066, swing=0.65, roll=0.09, shin=0.28,
                      head_level=0.035),
        "sharp": True,
    },
    "calm": {
        "walk": dict(length=32, stride=0.45, bob=0.012, squash=0.018, swing=0.35, roll=0.07),
        "carry": dict(length=36, stride=0.3, bob=0.01, squash=0.025, swing=0, roll=0.06, arms=False),
        "march": dict(length=24, stride=0.5, bob=0.02, squash=0.06, swing=0.6, roll=0.08, shin=0.25,
                      head_level=0.03),
        "sharp": False,
    },
}
WALK = "between"


def walking(name, numbers):
    """One of the walking clips from the blockout's walk cycle with these numbers."""
    numbers = dict(numbers)
    c = cat.Clip(name, numbers.pop("length"))
    landL, landR = cat.walk_cycle(c, **numbers)
    if name == "carry":
        c.pair(1, "paw", fwd=0.35)
        c.pose(1, "spine", fwd=-0.05)
    if name == "march":
        c.mark("tap", landL).mark("tap", landR)
        c.pose(1, "chest", fwd=0.12)
        c.pose(1, "neck", fwd=0.06)
    return c


def sharpen_landings(action):
    """The bounce turns sharp where each foot lands: he falls into it and goes straight back
    up, like a ball, instead of easing through the bottom. The landing key's handles point at
    the keys either side, twice as steep as a straight line (a ball dropped from rest lands at
    twice its average speed). Both landings are a quarter and three quarters of the way
    through (walk_cycle); the up-down and the squash both snap there."""
    length = int(round(action.frame_end - action.frame_start))
    q = length // 4
    lands = {1 + q, 1 + 3 * q}
    for layer in action.layers:
        for strip in layer.strips:
            for bag in strip.channelbags:
                for curve in bag.fcurves:
                    if curve.data_path not in ('pose.bones["root"].location', 'pose.bones["root"].scale'):
                        continue
                    keys = list(curve.keyframe_points)
                    for i, key in enumerate(keys):
                        if int(round(key.co[0])) not in lands or i == 0 or i == len(keys) - 1:
                            continue
                        f, v = key.co
                        (fp, vp), (fn, vn) = keys[i - 1].co, keys[i + 1].co
                        key.handle_left_type = key.handle_right_type = "FREE"
                        key.handle_left = (f - (f - fp) / 3, v + (vp - v) * 2 / 3)
                        key.handle_right = (f + (fn - f) / 3, v + (vn - v) * 2 / 3)
                    curve.update()


def clip_close_big():
    """A spare, kept in the file as `_close_b` and not exported: a bigger bonk made to read
    at the desk's size (Simon looked at it beside the close and kept the close). From the
    front a raised paw is hidden by his head (his arms are short and his head is wide), so
    this one is told by his whole body and both paws: a deep crouch, a hop up with both arms raised, a hold at the top, then down
    hard with both paws slammed in front of him (present's path, which clears his belly)
    and a big squash. One hit, on the frame the paws land."""
    c = cat.Clip("_close_b", 30)
    hit = 16
    # Body: crouch, hop up and lean back, held, then down hard and over.
    c.move(1).size(1, "root")
    c.size(4, "root", 1.14, 0.84).move(4, up=-0.03)
    c.size(9, "root", 0.9, 1.12).move(9, up=0.12).size(13, "root", 0.92, 1.1).move(13, up=0.13)
    c.size(hit, "root", 1.24, 0.76).move(hit, up=-0.03, fwd=0.03)
    c.size(20, "root", 1.1, 0.9).move(20, up=-0.01, fwd=0.03)
    c.size(26, "root", 1.0, 1.0).move(26)
    c.pose(1, "spine").pose(4, "spine", fwd=0.12).pose(9, "spine", fwd=-0.22).pose(13, "spine", fwd=-0.24)
    c.pose(hit, "spine", fwd=0.28).pose(20, "spine", fwd=0.22).pose(26, "spine")
    c.pose(1, "head").pose(9, "head", fwd=-0.15).pose(13, "head", fwd=-0.15)
    c.pose(hit, "head", fwd=0.12).pose(20, "head", fwd=0.1).pose(26, "head")
    # Both arms: up beside his head (as high as the approved close's), then slammed down in
    # front of him.
    c.pair(1, "upper_arm").pair(4, "upper_arm", fwd=-0.3, out=0.15)
    for f in (9, 13):
        c.pair(f, "upper_arm", fwd=-0.5, out=1.9)
    c.pair(1, "paw").pair(13, "paw", fwd=0.4)
    for f in (hit, 20):
        c.pair(f, "upper_arm", fwd=1.0, out=-0.1, turn=-0.5).pair(f, "paw", fwd=0.3)
    c.pair(26, "upper_arm").pair(26, "paw")
    # Ears up on the way up, flat on the bonk.
    c.pair(1, "ear").pair(9, "ear", fwd=0.15).pair(13, "ear", fwd=0.15)
    c.pair(hit, "ear", fwd=-0.5, out=0.3).pair(20, "ear", fwd=-0.45, out=0.3).pair(26, "ear")
    c.mark("hit", hit)
    return c


def clip_blink():
    """A blink, which the app plays now and then by itself. The blockout has none. His eyes
    are bumps in the face, so the eye bones squash them flat to a line and back."""
    c = cat.Clip("blink", 6, loops=False)
    for eye in ("eyeL", "eyeR"):
        c.size(1, eye).size(3, eye, 1.2, 0.12).size(4, eye, 1.2, 0.12).size(7, eye)
    return c


def clip_smoking(rig, name):
    """His idle (and, with the foot tapping, wait), 8 s: a smoke break. The cigarette is in
    his right paw the whole time (the app's smoke rises from its lit end). The arm swings up
    to his face stiff, in one piece from the shoulder, and his head dips to meet it; a drag,
    eyes half shut. The arm swings back down, he lifts his chin and blows (a small open
    mouth under the ω, which stays; a `puff` mark, where the app breathes smoke out). Then he
    stands and breathes, as the old idle did, with an ear flick, until the next drag."""
    n = SMOKING_LENGTH
    c = cat.Clip(name, n)
    c._put("cigarette", "size", 1, (SHOW, SHOW, SHOW))
    down = cigarette_turn(rig, SMOKE_DOWN, CIG_DOWN)
    lift = cigarette_turn(rig, SMOKE_LIFT, CIG_LIFT)
    drag = cigarette_turn(rig, SMOKE_DRAG, CIG_DRAG)
    for f, arm, cig in ((1, SMOKE_DOWN, down), (10, SMOKE_DOWN, down), (16, SMOKE_LIFT, lift),
                        (21, SMOKE_DRAG, drag), (34, SMOKE_DRAG, drag), (40, SMOKE_LIFT, lift),
                        (46, SMOKE_DOWN, down)):
        c.pose(f, "upper_arm.R", **arm)
        c._put("cigarette", "rot", f, cig)
    c.pose(1, "paw.R")                       # stiff: the elbow never bends
    # The old idle underneath: a slow breath, the free arm with it, an ear flick.
    for f in range(1, n, 24):
        up = (f // 24) % 2 == 1
        c.size(f, "root", *((0.985, 1.025) if up else (1.0, 1.0)))
        c.pose(f, "upper_arm.L", fwd=HANG["fwd"], out=HANG["out"] + (0.03 if up else 0.0))
    c.pose(1, "ear.L").pose(130, "ear.L").pose(132, "ear.L", fwd=-0.25, out=0.3)
    c.pose(134, "ear.L").pose(136, "ear.L", fwd=-0.12, out=0.15).pose(139, "ear.L")
    c.pose(1, "head").pose(14, "head").pose(21, "head", fwd=SMOKE_DIP).pose(34, "head", fwd=SMOKE_DIP)
    c.pose(44, "head", fwd=-0.1).pose(72, "head", fwd=-0.1).pose(86, "head")
    c.pose(1, "chest").pose(21, "chest").pose(32, "chest", fwd=-0.04).pose(44, "chest")
    for eye in ("eyeL", "eyeR"):
        c.size(1, eye).size(19, eye).size(23, eye, 1.1, 0.5).size(34, eye, 1.1, 0.5).size(38, eye)
    tuck(c, 1, "mouth.open")
    open_mouth(c, (44, 52), wide=0.6)
    c.mark("drag", DRAG_AT)
    c.mark("puff", PUFF_AT)
    if name == "wait":
        # The restless foot: the toe up and down twice a second, a tap on each.
        c.pose(1, "foot.R")
        for down_at in range(8, n, 12):
            c.pose(down_at - 3, "foot.R", fwd=-0.55).pose(down_at, "foot.R").pose(min(down_at + 3, n), "foot.R")
            c.mark("tap", down_at)
    return c


def key_tip(rig, action):
    """Keys `cig_tip` on every frame to where the cigarette's lit end is, so the app's smoke
    comes from it wherever the paw goes. The bone is on root and never turns."""
    scene = bpy.context.scene
    rig.animation_data.action = action
    if hasattr(rig.animation_data, "action_slot") and len(action.slots):
        rig.animation_data.action_slot = action.slots[0]
    start, end = Vector(rig["cig_start"]), Vector(rig["cig_end"])
    cig, tip = rig.pose.bones["cigarette"], rig.pose.bones["cig_tip"]
    m, _ = cat.local_axes(tip)
    for f in range(int(action.frame_start), int(action.frame_end) + 1):
        scene.frame_set(f)
        loc, rot, _ = cig.matrix.decompose()
        lit = Matrix.LocRotScale(loc, rot, None) @ cig.bone.matrix_local.inverted() @ end
        tip.location = m.inverted() @ (lit - tip.bone.head_local)
        tip.keyframe_insert("location", frame=f, group="cig_tip")
    rig.animation_data.action = None
    cat.rest(rig)


def make_clips(rig):
    for bone in rig.pose.bones:
        bone.rotation_mode = "QUATERNION"
    clips = []
    smoking = "cigarette" in rig.pose.bones
    for make in cat.CLIPS:
        clip = make()
        if WALK in WALKS and clip.name in WALKS[WALK]:
            clip = walking(clip.name, WALKS[WALK][clip.name])
        if clip.name in FIXES:
            FIXES[clip.name](clip)
        hang_arms(clip)
        if smoking and clip.name in ("idle", "wait"):
            # Simon: his idle is the smoke break, and wait is that with the foot. The old idle
            # is kept in the file as `_idle_plain` (the export leaves out names starting "_").
            if clip.name == "idle":
                clip.name = "_idle_plain"
                clips.append(clip)
            clips.append(clip_smoking(rig, clip.name if clip.name == "wait" else "idle"))
            continue
        clips.append(clip)
    big = clip_close_big()
    hang_arms(big)
    clips.append(big)
    if "pupil.L" in rig.pose.bones:
        clips.append(clip_blink())
    for clip in clips:
        # The eye sizes squash the flat dots across and up only, never in depth.
        for (bone, channel), frames in clip.keys.items():
            if bone in ("eyeL", "eyeR") and channel == "size":
                for frame, value in frames.items():
                    if len(value) == 2:
                        frames[frame] = (value[0], 1.0, value[1])
    made = [cat.make_action(rig, clip, BONE_MAP) for clip in clips]
    if WALKS.get(WALK, {}).get("sharp"):
        for action in made:
            if action.name in ("walk", "carry", "march"):
                sharpen_landings(action)
    for action in made:
        if action.name in ("idle", "wait") and smoking:
            key_tip(rig, action)
    for action in made:
        marks = ", ".join("%s %d" % (m.name, m.frame) for m in action.pose_markers)
        say("clip %-11s %3d frames  %s  %s" % (action.name, action.frame_end - action.frame_start,
                                              "loop" if action.use_cyclic else "once", marks))
    return made


def build(out_path, source=SOURCE, force=False, ears=True, flat_face=True):
    if os.path.exists(out_path) and not force:
        raise SystemExit("%s is already there. Add --force to write over it." % out_path)
    rig, body = import_model(source)
    scene = bpy.context.scene
    scene.render.fps = cat.FPS
    stand_him_up(rig, body)
    clean_weights(body)
    arms_down_as_rest(rig, body)
    shorten_arms(rig, body)
    add_bones(rig, {"root": ((0, 0, 0), (0, 0, 0.1), None, False)})
    if ears:
        add_ears(rig, body)
    read_face(body)
    if flat_face:
        clear_face(body)
    flat_texture(body, paint_out_face=flat_face)
    if flat_face:
        add_face(rig, body)
    add_card(rig, body)
    add_smoke(rig, body)
    clean_normals(rig, body)
    rig.data.display_type = "STICK"
    rig.show_in_front = True
    make_clips(rig)
    rig.animation_data.action = bpy.data.actions["idle"]
    scene.frame_start, scene.frame_end = 1, 49
    scene.frame_set(1)
    bpy.ops.wm.save_as_mainfile(filepath=out_path)
    say("saved", out_path, "with", len(rig.data.bones), "bones")


if __name__ == "__main__":
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--walk" in arguments:
        WALK = arguments[arguments.index("--walk") + 1]
        arguments.remove(WALK)
    paths = [a for a in arguments if not a.startswith("--")]
    if not paths:
        raise SystemExit("Say where to save it: ... -P make_cat_real.py -- /path/to/cat_real.blend")
    build(os.path.abspath(paths[0]), force="--force" in arguments,
          ears="--no-ears" not in arguments, flat_face="--no-face" not in arguments)
