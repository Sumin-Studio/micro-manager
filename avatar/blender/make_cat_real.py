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
  - Ears get a bone each, eyes get a bone each (see `add_ears` and `add_eyes`).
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
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import make_cat_blockout as cat  # noqa: E402

SOURCE = os.path.join(HERE, "source", "cat_businessman.glb")
PREFIX = "mixamorig:"

# How far the arms come down from the T-pose to make the rest pose, from level. 58
# degrees leaves the paws just clear of his jacket.
ARMS_DOWN = math.radians(58)

# The blockout's bones -> this rig's bones, with each one's share of the turn.
BONE_MAP = {
    "root": [("root", 1.0)],
    "hips": [("Hips", 1.0)],
    "spine": [("Spine", 1.0)],
    "chest": [("Spine1", 0.4), ("Spine2", 0.6)],
    "neck": [("Neck", 1.0)],
    "head": [("Head", 1.0)],
    "eyeL": [("eyeL", 1.0)],
    "eyeR": [("eyeR", 1.0)],
    # His ears are low cones in one surface with the head: tipped as far as the blockout's,
    # the top of the head creases, so they take 70% of each turn.
    "ear.L": [("ear.L", 0.7)],
    "ear.R": [("ear.R", 0.7)],
    "card": [("card", 1.0)],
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


# The eyes are round bumps in the face, inside the glasses. Each bone pivots a little
# behind its bump, so a turn slides the bump across the face like a pupil moving.
EYE_AT = Vector((0.087, -0.195, 0.664))
EYE_DEPTH = 0.05
EYE_INNER, EYE_OUTER = 0.016, 0.03


def add_eyes(rig, body):
    extra = {}
    for name, sign in (("eyeL", 1), ("eyeR", -1)):
        at = Vector((EYE_AT.x * sign, EYE_AT.y + EYE_DEPTH, EYE_AT.z))
        extra[name] = (at, at + Vector((0, -0.05, 0)), "Head", True)
    add_bones(rig, extra)
    for name, sign in (("eyeL", 1), ("eyeR", -1)):
        centre = Vector((EYE_AT.x * sign, EYE_AT.y, EYE_AT.z))

        def weight_of(co, centre=centre):
            if co.y > centre.y + 0.02:
                return 0.0
            d = (co - centre).length
            return 1.0 - smooth((d - EYE_INNER) / (EYE_OUTER - EYE_INNER))
        say(name, take_from_head(body, name, weight_of), "vertices")


# --- the report card ---------------------------------------------------------------------
# As on the blockout: built at a tenth of its size round the card bone's head, inside his
# chest, and shown by scaling the bone up ten. Here it sits further out, in front of his
# rounder jacket.
CARD_PIVOT = Vector((0.0, -0.03, 0.33))


def add_card(rig, body):
    add_bones(rig, {"card": (CARD_PIVOT, CARD_PIVOT + Vector((0, -0.06, 0)), "Spine2", True)})
    bm = bmesh.new()
    slots = {"white": cat.WHITE, "red": cat.RED, "navy": cat.NAVY}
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
        mesh.materials.append(cat.material("card_" + name, slots[name], rough=0.6))
    card = bpy.data.objects.new("Card", mesh)
    bpy.context.scene.collection.objects.link(card)
    group = card.vertex_groups.new(name="card")
    group.add(list(range(len(mesh.vertices))), 1.0, "REPLACE")
    for obj in bpy.context.view_layer.objects:
        obj.select_set(obj in (card, body))
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    say("card built in his chest")


# --- the clips ---------------------------------------------------------------------------
# The blockout's clips, as they are, except where his shape gets in the way: a head twice
# as wide as the blockout's and arms that are short for it, so a paw cannot reach his chin
# or his glasses, and arms straight up go into his head. Each change below keys the same
# bones on the same frames as the blockout, with numbers found by moving the paw to where
# it should be on this body (a search over the turns, then looked at). `turn` swings an
# arm that is already forward in toward his middle, which the blockout never needed.

def fix_suspicious(c):
    # The paw at his chin: as near as it reaches, in front of his chest under his chin.
    c.pose(1, "upper_arm.R", fwd=1.6, out=-0.4, turn=-1.2).pose(1, "paw.R", fwd=0.6)


def fix_point(c):
    # Up beside his glasses (it cannot reach them), then the paw thrust straight at you.
    for f in (5, 11):
        c.pose(f, "upper_arm.R", fwd=2.2, out=0.1).pose(f, "paw.R", fwd=0.6)
    for f in (14, 24):
        c.pose(f, "upper_arm.R", fwd=1.8, out=-0.4, turn=-0.8).pose(f, "paw.R", fwd=0.3)


def fix_close(c):
    # Wound up high beside his head, not into it, then the bonk lands in front of him.
    for f in (8, 11):
        c.pose(f, "upper_arm.R", fwd=-0.5, out=1.9)
    c.pose(11, "paw.R", fwd=0.4)
    for f in (13, 17):
        c.pose(f, "upper_arm.R", fwd=1.0, out=-1.2).pose(f, "paw.R", fwd=0.4)


def fix_carry(c):
    # The file held in front of his chest in both paws, not out to the sides.
    q = c.length // 4
    for f, lift in ((1, 0), (1 + q, -0.08), (1 + 2 * q, 0), (1 + 3 * q, -0.08)):
        c.pair(f, "upper_arm", fwd=1.1 + lift, out=-0.2, turn=-0.8)
    c.pair(1, "paw", fwd=0.3)


def fix_present(c):
    # Paws on the two edges of the card.
    c.pair(6, "upper_arm", fwd=1.0, out=-0.1, turn=-0.5)
    for f in (10, 30):
        c.pair(f, "upper_arm", fwd=1.3, out=0.0, turn=-0.8).pair(f, "paw")


def fix_emerge(c):
    # Arms up and out like a V: straight up they would be inside his head.
    c.pair(1, "upper_arm", out=1.95).pair(4, "upper_arm", out=1.9)


def fix_retreat(c):
    c.pair(8, "upper_arm", out=1.9).pair(11, "upper_arm", out=2.0).pair(16, "upper_arm", out=2.0)


FIXES = {"suspicious": fix_suspicious, "point": fix_point, "close": fix_close, "carry": fix_carry,
         "present": fix_present, "emerge": fix_emerge, "retreat": fix_retreat}


def clip_blink():
    """A blink, which the app plays now and then by itself. The blockout has none. His eyes
    are bumps in the face, so the eye bones squash them flat to a line and back."""
    c = cat.Clip("blink", 6, loops=False)
    for eye in ("eyeL", "eyeR"):
        c.size(1, eye).size(3, eye, 1.15, 0.12).size(4, eye, 1.15, 0.12).size(7, eye)
    return c


def make_clips(rig):
    for bone in rig.pose.bones:
        bone.rotation_mode = "QUATERNION"
    clips = []
    for make in cat.CLIPS:
        clip = make()
        if clip.name in FIXES:
            FIXES[clip.name](clip)
        clips.append(clip)
    if "eyeL" in rig.pose.bones:
        clips.append(clip_blink())
    made = [cat.make_action(rig, clip, BONE_MAP) for clip in clips]
    for action in made:
        marks = ", ".join("%s %d" % (m.name, m.frame) for m in action.pose_markers)
        say("clip %-11s %3d frames  %s  %s" % (action.name, action.frame_end - action.frame_start,
                                              "loop" if action.use_cyclic else "once", marks))
    return made


def build(out_path, source=SOURCE, force=False, ears=True, eyes=True):
    if os.path.exists(out_path) and not force:
        raise SystemExit("%s is already there. Add --force to write over it." % out_path)
    rig, body = import_model(source)
    scene = bpy.context.scene
    scene.render.fps = cat.FPS
    stand_him_up(rig, body)
    clean_weights(body)
    arms_down_as_rest(rig, body)
    add_bones(rig, {"root": ((0, 0, 0), (0, 0, 0.1), None, False)})
    if ears:
        add_ears(rig, body)
    if eyes:
        add_eyes(rig, body)
    add_card(rig, body)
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
    paths = [a for a in arguments if not a.startswith("--")]
    if not paths:
        raise SystemExit("Say where to save it: ... -P make_cat_real.py -- /path/to/cat_real.blend")
    build(os.path.abspath(paths[0]), force="--force" in arguments,
          ears="--no-ears" not in arguments, eyes="--no-eyes" not in arguments)
