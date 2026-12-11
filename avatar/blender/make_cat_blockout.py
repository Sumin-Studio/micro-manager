"""Builds a blocked-out cat manager: a predicted rig, a generic blob body and the
desktop clips, so the app can run end to end before the real model is rigged.

It is a first pass, not the final animation. The point is the rig's bone names, the clip
names, the timing and the hit marks. The body is smooth blobs, there to be thrown away:
the animations are on the bones, so a real mesh on a rig with the same bone names moves
the same way.

Make the file:

    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        -P make_cat_blockout.py -- /path/to/cat_blockout.blend

It will not write over a file that is already there. Add --force to do that.

Export it for the app (the same script the octopus uses):

    /Applications/Blender.app/Contents/MacOS/Blender -b cat_blockout.blend \
        -P export_avatar.py -- export cat

Draw previews (one MP4 per clip and a contact sheet), without changing the .blend:

    /Applications/Blender.app/Contents/MacOS/Blender -b cat_blockout.blend \
        -P make_cat_blockout.py -- --preview export/preview

Style: Animal Crossing villager animation. Pose to pose with few keys, held poses,
short snappy moves between them, limbs swinging as stiff whole units, a bob and a
squash on every step, the head mostly level, ears and tail with gentle simple sway.
24 frames a second.

How a pose is written (see Clip below). Every turn is in plain words, the same on both
sides of him:

    fwd    the bone's tip moves toward the viewer (an arm comes up in front of him, a leg
           steps forward, the head or body leans forward, an ear tips forward)
    out    the tip moves away from his middle (an arm lifts out to the side, an ear
           tips outward). For a bone in his middle, `side` tips it toward his left.
    turn   turns about the up axis. On a left/right pair it is mirrored.
    size   wide and tall, around the bone (root: the whole of him, from the floor)
    move   the root only: up, fwd (toward the viewer) and side (toward his left)
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

FPS = 24

# --- the rig --------------------------------------------------------------------------
# He faces Blender's front view (looks along -Y), stands on the floor (Z = 0) and is
# about one unit tall to the tips of his ears. His left is +X. The head is about half
# of him. Arms and legs are short and stubby, the paws have no fingers.

BONES = {
    # name: (head, tail, parent, connected, deforms)
    "root":        ((0, 0, 0.0),        (0, 0, 0.10),        None,          False, False),
    "hips":        ((0, 0, 0.17),       (0, 0, 0.27),        "root",        False, True),
    "spine":       ((0, 0, 0.27),       (0, 0, 0.36),        "hips",        True,  True),
    "chest":       ((0, 0, 0.36),       (0, 0, 0.46),        "spine",       True,  True),
    "neck":        ((0, 0, 0.46),       (0, 0, 0.50),        "chest",       True,  True),
    "head":        ((0, 0, 0.50),       (0, 0, 0.90),        "neck",        True,  True),
    "eyeL":        ((0.095, -0.20, 0.68), (0.095, -0.26, 0.68), "head",      False, True),
    "eyeR":        ((-0.095, -0.20, 0.68), (-0.095, -0.26, 0.68), "head",    False, True),
    "ear.L":       ((0.13, 0.0, 0.85),  (0.19, 0.0, 0.99),   "head",        False, True),
    "ear.R":       ((-0.13, 0.0, 0.85), (-0.19, 0.0, 0.99),  "head",        False, True),
    "tail_1":      ((0, 0.11, 0.20),    (0, 0.20, 0.24),     "hips",        False, True),
    "tail_2":      ((0, 0.20, 0.24),    (0, 0.26, 0.32),     "tail_1",      True,  True),
    "tail_3":      ((0, 0.26, 0.32),    (0, 0.28, 0.42),     "tail_2",      True,  True),
    "upper_arm.L": ((0.16, 0, 0.43),    (0.20, 0, 0.34),     "chest",       False, True),
    "paw.L":       ((0.20, 0, 0.34),    (0.215, 0, 0.28),    "upper_arm.L", True,  True),
    "upper_arm.R": ((-0.16, 0, 0.43),   (-0.20, 0, 0.34),    "chest",       False, True),
    "paw.R":       ((-0.20, 0, 0.34),   (-0.215, 0, 0.28),   "upper_arm.R", True,  True),
    # The report card. At rest it is a tenth of its size and sits inside his chest, so it
    # cannot be seen. A clip shows it, held out in front of him, by scaling this bone up ten.
    "card":        ((0, 0, 0.40),       (0, -0.06, 0.40),    "chest",       False, True),
    "thigh.L":     ((0.075, 0, 0.17),   (0.075, 0, 0.11),    "hips",        False, True),
    "shin.L":      ((0.075, 0, 0.11),   (0.075, 0, 0.05),    "thigh.L",     True,  True),
    "foot.L":      ((0.075, 0, 0.05),   (0.075, -0.07, 0.05), "shin.L",     True,  True),
    "thigh.R":     ((-0.075, 0, 0.17),  (-0.075, 0, 0.11),   "hips",        False, True),
    "shin.R":      ((-0.075, 0, 0.11),  (-0.075, 0, 0.05),   "thigh.R",     True,  True),
    "foot.R":      ((-0.075, 0, 0.05),  (-0.075, -0.07, 0.05), "shin.R",    True,  True),
}

# --- the stand-in body -------------------------------------------------------------------
# A generic blob cat after Simon's picture: a big round cream head, two pointed ears with
# peach insides, square black glasses, a navy pill of a body in a suit with a white shirt
# front and a red tie, stubby arms with round paws, short legs, dark round shoes and a
# little tail. Smooth shapes, no detail. Each part follows one bone, except the body,
# which bends across hips, spine and chest.

FUR = (0.96, 0.86, 0.68, 1.0)
CREAM = (1.0, 0.95, 0.86, 1.0)
PEACH = (0.98, 0.66, 0.56, 1.0)
NAVY = (0.09, 0.13, 0.32, 1.0)
WHITE = (0.96, 0.96, 0.95, 1.0)
RED = (0.82, 0.12, 0.12, 1.0)
BLACK = (0.04, 0.04, 0.05, 1.0)
PINK = (0.95, 0.52, 0.58, 1.0)
COLOURS = {"fur": FUR, "cream": CREAM, "peach": PEACH, "navy": NAVY, "white": WHITE,
           "red": RED, "black": BLACK, "pink": PINK}


def material(name, colour, rough=0.75):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = colour
    if mat.node_tree is None:
        mat.use_nodes = True
    if mat.node_tree:
        for node in mat.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                node.inputs["Base Color"].default_value = colour
                node.inputs["Roughness"].default_value = rough
    return mat


def body_share(z):
    """How the body is shared out by height: {bone: weight}."""
    def ramp(a, b):
        t = min(max((z - a) / (b - a), 0.0), 1.0)
        return t * t * (3 - 2 * t)
    up1 = ramp(0.22, 0.32)   # hips -> spine
    up2 = ramp(0.33, 0.43)   # spine -> chest
    return {"hips": 1 - up1, "spine": up1 * (1 - up2), "chest": up1 * up2}


def build_mesh():
    """Returns the object and, for each vertex, {bone: weight}."""
    bm = bmesh.new()
    owner = {}
    slots = list(COLOURS)

    def place(verts, bone, colour, smooth=True):
        faces = set()
        for v in verts:
            owner[v] = bone
            faces.update(v.link_faces)
        for f in faces:
            f.material_index = slots.index(colour)
            f.smooth = smooth

    def ball(bone, colour, centre, radii, segments=24, rings=16, smooth=True):
        made = bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=1.0)
        for v in made["verts"]:
            v.co = Vector((v.co.x * radii[0], v.co.y * radii[1], v.co.z * radii[2])) + Vector(centre)
        place(made["verts"], bone, colour, smooth)
        return made["verts"]

    def pill(bone, colour, start, end, radius, flat=1.0, segments=20, rings=14):
        """A capsule from `start` to `end`. `flat` squeezes it front to back."""
        start, end = Vector(start), Vector(end)
        axis = end - start
        half = axis.length / 2
        made = bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=1.0)
        turn = Vector((0, 0, 1)).rotation_difference(axis.normalized()).to_matrix()
        middle = (start + end) / 2
        for v in made["verts"]:
            p = Vector((v.co.x * radius, v.co.y * radius * flat, v.co.z * radius))
            p.z += half if v.co.z > 0 else -half
            v.co = turn @ p + middle
        place(made["verts"], bone, colour)
        return made["verts"]

    def cone(bone, colour, start, end, radius, flat=0.6, segments=16):
        start, end = Vector(start), Vector(end)
        made = bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=radius,
                                     radius2=radius * 0.12, depth=(end - start).length)
        turn = Vector((0, 0, 1)).rotation_difference((end - start).normalized()).to_matrix()
        middle = (start + end) / 2
        for v in made["verts"]:
            v.co = turn @ Vector((v.co.x, v.co.y * flat, v.co.z)) + middle
        place(made["verts"], bone, colour)

    def box(bone, colour, centre, half):
        made = bmesh.ops.create_cube(bm, size=2.0)
        for v in made["verts"]:
            v.co = Vector((v.co.x * half[0], v.co.y * half[1], v.co.z * half[2])) + Vector(centre)
        place(made["verts"], bone, colour, smooth=False)

    # The body: one navy pill from the hips to the chest, bending across three bones.
    for v in pill("BODY", "navy", (0, 0, 0.2), (0, 0, 0.42), 0.15, flat=0.78):
        owner[v] = body_share(v.co.z)
    ball("chest", "white", (0, -0.1, 0.405), (0.06, 0.025, 0.055), 16, 10)
    cone("chest", "red", (0, -0.122, 0.43), (0, -0.124, 0.34), 0.026, flat=0.35, segments=8)
    # The head, half of him, and his face.
    ball("head", "fur", (0, 0, 0.70), (0.26, 0.22, 0.215), 32, 20)
    ball("head", "cream", (0, -0.185, 0.615), (0.085, 0.045, 0.05), 20, 12)
    ball("head", "pink", (0, -0.232, 0.645), (0.016, 0.01, 0.011), 10, 6)
    ball("eyeL", "black", BONES["eyeL"][0], (0.026, 0.016, 0.034), 14, 10)
    ball("eyeR", "black", BONES["eyeR"][0], (0.026, 0.016, 0.034), 14, 10)
    # Square black glasses.
    for x in (0.095, -0.095):
        y, z, r, t = -0.228, 0.68, 0.052, 0.008
        box("head", "black", (x, y, z + r), (r + t, 0.006, t))
        box("head", "black", (x, y, z - r), (r + t, 0.006, t))
        box("head", "black", (x + r, y, z), (t, 0.006, r))
        box("head", "black", (x - r, y, z), (t, 0.006, r))
    box("head", "black", (0, -0.228, 0.69), (0.03, 0.006, 0.006))
    # Ears, with a peach inside facing front.
    for side in ("L", "R"):
        head, tail = (Vector(p) for p in BONES["ear." + side][:2])
        base = head - (tail - head) * 0.25
        cone("ear." + side, "fur", base, tail, 0.075)
        cone("ear." + side, "peach", base + Vector((0, -0.022, 0.01)), tail + Vector((0, -0.012, -0.03)), 0.045, flat=0.4)
    # A little tail, three pills that overlap at the joints.
    for name, r in (("tail_1", 0.03), ("tail_2", 0.027), ("tail_3", 0.025)):
        head, tail = BONES[name][:2]
        pill(name, "fur", head, tail, r, segments=12, rings=8)
    # Stubby arms in navy sleeves, round paws, short legs, round dark shoes.
    for side, sign in (("L", 1), ("R", -1)):
        head, tail = BONES["upper_arm." + side][:2]
        pill("upper_arm." + side, "navy", head, tail, 0.045, segments=14, rings=10)
        ball("paw." + side, "fur", BONES["paw." + side][0], (0.05, 0.05, 0.05), 16, 10)
        head, _ = BONES["thigh." + side][:2]
        pill("thigh." + side, "navy", head, (0.075 * sign, 0, 0.115), 0.05, segments=14, rings=10)
        pill("shin." + side, "navy", (0.075 * sign, 0, 0.115), (0.075 * sign, 0, 0.06), 0.047, segments=14, rings=10)
        ball("foot." + side, "black", (0.075 * sign, -0.025, 0.03), (0.052, 0.075, 0.032), 16, 10)

    # The report card, built at a tenth of its size round the card bone's head (inside his
    # chest). Scaled up ten it is a white card in front of him, facing front, with a red
    # grade and three lines.
    pivot = Vector(BONES["card"][0])
    def tiny(colour, at, half):
        box("card", colour, pivot + Vector(at) * 0.1, tuple(h * 0.1 for h in half))
    tiny("white", (0, -0.16, 0.03), (0.11, 0.004, 0.075))
    tiny("red", (-0.05, -0.166, 0.05), (0.025, 0.003, 0.03))
    for i in range(3):
        tiny("navy", (0.04, -0.166, 0.075 - i * 0.03), (0.045, 0.003, 0.006))

    bm.verts.index_update()
    by_index = {v.index: (bone if isinstance(bone, dict) else {bone: 1.0}) for v, bone in owner.items()}
    mesh = bpy.data.meshes.new("CatStandIn")
    bm.to_mesh(mesh)
    bm.free()
    for name in slots:
        mesh.materials.append(material(name, COLOURS[name]))
    obj = bpy.data.objects.new("CatStandIn", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj, by_index


def build_rig():
    data = bpy.data.armatures.new("Cat")
    rig = bpy.data.objects.new("Cat", data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}
    for name, (head, tail, parent, connected, deforms) in BONES.items():
        bone = data.edit_bones.new(name)
        bone.head, bone.tail = head, tail
        bone.roll = 0
        bone.use_deform = deforms
        if parent:
            bone.parent = made[parent]
            bone.use_connect = connected
        made[name] = bone
    bpy.ops.object.mode_set(mode="OBJECT")
    for bone in rig.pose.bones:
        bone.rotation_mode = "XYZ"
    data.display_type = "STICK"
    rig.show_in_front = True
    return rig


def skin(obj, rig, owner):
    groups = {name: obj.vertex_groups.new(name=name) for name in BONES if BONES[name][4]}
    for index, shares in owner.items():
        for bone, weight in shares.items():
            if weight > 0.001:
                groups[bone].add([index], weight, "REPLACE")
    obj.parent = rig
    modifier = obj.modifiers.new("Armature", "ARMATURE")
    modifier.object = rig


# --- writing a pose in plain words -----------------------------------------------------

def sides():
    """+1 for his left, -1 for his right, 0 for his middle, by bone."""
    found = {}
    for name in BONES:
        found[name] = 1 if name.endswith(".L") or name == "eyeL" else (-1 if name.endswith(".R") or name == "eyeR" else 0)
    return found


SIDE = sides()


def direction(name):
    head, tail = BONES[name][:2]
    return (Vector(tail) - Vector(head)).normalized()


def world_turn(name, fwd=0.0, out=0.0, side=0.0, turn=0.0):
    """The turn in the armature's axes, from the plain words."""
    d = direction(name)
    # Turning about X moves a tip's Y by -dz: an upright bone leans toward the viewer.
    toward_viewer = 1.0 if d.z > 0.01 else (-1.0 if d.z < -0.01 else 1.0)
    rx = fwd * toward_viewer
    s = SIDE[name]
    if s:
        # Turning about Y moves a tip's X by dz.
        outward = (1.0 if d.z >= 0 else -1.0) * s
        ry = out * outward
        rz = turn * s
    else:
        ry = side
        rz = turn
    return rx, ry, rz


class Clip:
    """One action, keyed pose to pose. Frames count from 1. A loop's last frame (length + 1)
    gets its first frame's pose by itself."""

    def __init__(self, name, length, loops=True):
        self.name, self.length, self.loops = name, length, loops
        self.keys = {}   # (bone, channel) -> {frame: value}
        self.marks = []

    def _put(self, bone, channel, frame, value):
        self.keys.setdefault((bone, channel), {})[frame] = value

    def pose(self, frame, bone, fwd=0.0, out=0.0, side=0.0, turn=0.0):
        self._put(bone, "rot", frame, world_turn(bone, fwd, out, side, turn))
        return self

    def pair(self, frame, bone, fwd=0.0, out=0.0, turn=0.0):
        """Both sides of a pair the same, mirrored: `pair(f, "ear", ...)`."""
        self.pose(frame, bone + ".L", fwd, out, 0, turn)
        self.pose(frame, bone + ".R", fwd, out, 0, turn)
        return self

    def size(self, frame, bone, wide=1.0, tall=1.0):
        self._put(bone, "size", frame, (wide, tall))
        return self

    def move(self, frame, up=0.0, fwd=0.0, side=0.0):
        self._put("root", "move", frame, (side, -fwd, up))
        return self

    def mark(self, kind, frame):
        self.marks.append((kind, frame))
        return self

    def finished(self):
        last = self.length + 1
        for channel, frames in self.keys.items():
            if self.loops:
                if 1 not in frames:
                    raise ValueError("%s: %s has no key on frame 1" % (self.name, channel))
                frames[last] = frames[1]
            elif max(frames) > last:
                raise ValueError("%s: %s keyed past its end" % (self.name, channel))
        return self


# --- the clips -------------------------------------------------------------------------

def walk_cycle(c, stride, bob, squash, swing, roll, arms=True, shin=0.15, head_level=0.03):
    """Two quick steps, Animal Crossing style: stiff legs swinging from the hip, a bob up
    between steps and a squash as each foot lands, a side to side waddle, arms swinging
    as stiff units. Feet land on the second and fourth quarter, so a stomp's mark never
    sits on the loop's seam."""
    q = c.length // 4
    passL, landL, passR, landR = 1, 1 + q, 1 + 2 * q, 1 + 3 * q
    # Up as he passes, down and squashed as a foot lands.
    for f in (passL, passR):
        c.move(f, up=bob)
        c.size(f, "root", 1 - squash * 0.5, 1 + squash * 0.6)
    for f in (landL, landR):
        c.move(f, up=0)
        c.size(f, "root", 1 + squash, 1 - squash)
    # The waddle: he tips onto the foot that just landed.
    c.pose(passL, "root").pose(passR, "root")
    c.pose(landL, "root", side=roll, turn=0.04)
    c.pose(landR, "root", side=-roll, turn=-0.04)
    # Left leg lands in front on landL and is behind on landR.
    c.pose(passL, "thigh.L", fwd=0).pose(landL, "thigh.L", fwd=stride)
    c.pose(passR, "thigh.L", fwd=0).pose(landR, "thigh.L", fwd=-stride)
    c.pose(passL, "thigh.R", fwd=0).pose(landL, "thigh.R", fwd=-stride)
    c.pose(passR, "thigh.R", fwd=0).pose(landR, "thigh.R", fwd=stride)
    # A small knee lift on the leg that swings through.
    c.pose(passL, "shin.L", fwd=-shin).pose(landL, "shin.L").pose(passR, "shin.L").pose(landR, "shin.L")
    c.pose(passL, "shin.R").pose(landL, "shin.R").pose(passR, "shin.R", fwd=-shin).pose(landR, "shin.R")
    if arms:
        c.pose(passL, "upper_arm.L", out=0.12).pose(landL, "upper_arm.L", fwd=-swing, out=0.12)
        c.pose(passR, "upper_arm.L", out=0.12).pose(landR, "upper_arm.L", fwd=swing, out=0.12)
        c.pose(passL, "upper_arm.R", out=0.12).pose(landL, "upper_arm.R", fwd=swing, out=0.12)
        c.pose(passR, "upper_arm.R", out=0.12).pose(landR, "upper_arm.R", fwd=-swing, out=0.12)
    # Head stays level: a small nod against the bob.
    for f in (passL, passR):
        c.pose(f, "head", fwd=-head_level)
    for f in (landL, landR):
        c.pose(f, "head", fwd=head_level)
    # Ears flop a little on each landing.
    for f in (passL, passR):
        c.pair(f, "ear", fwd=-0.08)
    for f in (landL, landR):
        c.pair(f, "ear", fwd=0.12)
    # Tail sways once a cycle, the tip a quarter late.
    c.pose(passL, "tail_1", turn=0).pose(landL, "tail_1", turn=0.22)
    c.pose(passR, "tail_1", turn=0).pose(landR, "tail_1", turn=-0.22)
    c.pose(passL, "tail_2", turn=-0.25).pose(landL, "tail_2", turn=0)
    c.pose(passR, "tail_2", turn=0.25).pose(landR, "tail_2", turn=0)
    return landL, landR


def clip_idle():
    """Standing straight. A slow breath, a blink-quick ear twitch, a lazy tail."""
    c = Clip("idle", 48)
    c.size(1, "root").size(25, "root", 0.985, 1.025)
    c.pose(1, "chest").pose(25, "chest", fwd=-0.02)
    c.pose(1, "head").pose(25, "head", fwd=-0.015)
    c.pair(1, "upper_arm", out=0.08).pair(25, "upper_arm", out=0.11)
    # The left ear flicks once, quick, and is still the rest of the time.
    c.pose(1, "ear.L").pose(30, "ear.L").pose(32, "ear.L", fwd=-0.25, out=0.3)
    c.pose(34, "ear.L").pose(36, "ear.L", fwd=-0.12, out=0.15).pose(39, "ear.L")
    c.pose(1, "tail_1", turn=0.12).pose(25, "tail_1", turn=-0.12)
    c.pose(1, "tail_2", turn=0).pose(13, "tail_2", turn=0.15).pose(37, "tail_2", turn=-0.15)
    return c


def clip_walk():
    """Across the desk: small quick steps, half a second each."""
    c = Clip("walk", 24)
    walk_cycle(c, stride=0.4, bob=0.035, squash=0.05, swing=0.45, roll=0.08)
    return c


def clip_carry():
    """Walking with a file held out in front in both paws: arms stiff and level, a
    heavier, slower bob, leaning back a little against the weight."""
    c = Clip("carry", 28)
    walk_cycle(c, stride=0.3, bob=0.03, squash=0.07, swing=0, roll=0.07, arms=False)
    q = c.length // 4
    for f, lift in ((1, 0), (1 + q, -0.08), (1 + 2 * q, 0), (1 + 3 * q, -0.08)):
        c.pair(f, "upper_arm", fwd=1.45 + lift, out=-0.25)
    c.pair(1, "paw", fwd=0.35)
    c.pose(1, "spine", fwd=-0.05)
    return c


def clip_watch():
    """On duty, all is well. Paws behind his back, ears up, still. The app moves his eyes,
    so his head and body hold steady."""
    c = Clip("watch", 48)
    c.size(1, "root").size(25, "root", 0.993, 1.012)
    c.pose(1, "chest", fwd=0.03)
    c.pair(1, "upper_arm", fwd=-0.55, out=-0.12)
    c.pair(1, "paw", fwd=-0.35, out=-0.3)
    c.pair(1, "ear", fwd=0.1, out=-0.08)
    c.pose(1, "tail_1", turn=0.08).pose(25, "tail_1", turn=-0.08)
    c.pose(1, "tail_3", turn=0).pose(13, "tail_3", turn=0.18).pose(37, "tail_3", turn=-0.18)
    return c


def clip_suspicious():
    """You have drifted. He leans in, head tipped, eyes narrowed, a paw at his chin, ears
    out flat, and the tail tip flicks."""
    c = Clip("suspicious", 48)
    c.pose(1, "root", side=0.03).pose(25, "root", side=0.05)
    c.pose(1, "chest", fwd=0.12, side=0.04).pose(25, "chest", fwd=0.16, side=0.06)
    c.pose(1, "head", fwd=0.08, side=0.2, turn=0.1).pose(25, "head", fwd=0.1, side=0.24, turn=0.12)
    c.size(1, "eyeL", 1.0, 0.55).size(1, "eyeR", 1.0, 0.4)
    c.pair(1, "ear", fwd=-0.15, out=0.45)
    c.pose(1, "upper_arm.R", fwd=1.9, out=-0.55).pose(1, "paw.R", fwd=0.7)
    c.pose(1, "upper_arm.L", fwd=-0.5, out=-0.1).pose(1, "paw.L", fwd=-0.3)
    c.pose(1, "tail_1", turn=0.05).pose(25, "tail_1", turn=-0.05)
    c.pose(1, "tail_3").pose(30, "tail_3").pose(32, "tail_3", turn=0.6).pose(35, "tail_3", turn=-0.25)
    c.pose(38, "tail_3", turn=0.1).pose(41, "tail_3")
    return c


def clip_scold():
    """Telling you off: a cross little hop, then a foot stomp, one stubby arm up and
    flailing, the other paw on his hip, head shaking no. A tap on each landing."""
    c = Clip("scold", 30)
    c.move(1).size(1, "root")
    c.size(4, "root", 1.12, 0.86).move(4)
    c.size(7, "root", 0.92, 1.1).move(7, up=0.09)
    c.size(10, "root", 1.0, 1.0).move(10, up=0.1)
    c.size(13, "root", 1.15, 0.84).move(13).mark("tap", 13)
    c.size(16, "root", 1.0, 1.0).move(16)
    # The stomp: lift the right foot, bring it down hard.
    c.pose(1, "root").pose(16, "root").pose(19, "root", side=-0.07).pose(22, "root").pose(25, "root")
    c.pose(1, "thigh.R").pose(16, "thigh.R").pose(19, "thigh.R", fwd=0.55).pose(21, "thigh.R")
    c.pose(1, "shin.R").pose(16, "shin.R").pose(19, "shin.R", fwd=-0.4).pose(21, "shin.R")
    c.size(21, "root", 1.0, 1.0).size(22, "root", 1.08, 0.9).size(25, "root", 1.0, 1.0)
    c.move(22).mark("tap", 22)
    # Angry lean, ears flat back, tail up and puffed.
    c.pose(1, "chest", fwd=0.08)
    c.pair(1, "ear", fwd=-0.5, out=0.6)
    c.pose(1, "tail_1", fwd=0.35).pose(1, "tail_2", fwd=0.2)
    for name in ("tail_1", "tail_2", "tail_3"):
        c.size(1, name, 1.5, 1.0)
    # The right arm up and out, flailing as one stiff piece, every three frames.
    for i, f in enumerate(range(1, 31, 3)):
        c.pose(f, "upper_arm.R", fwd=0.3, out=1.55 if i % 2 == 0 else 1.95)
        c.pose(f, "tail_3", turn=0.12 if i % 2 == 0 else -0.12)
    # Left paw on his hip.
    c.pose(1, "upper_arm.L", out=0.5).pose(1, "paw.L", out=-1.6)
    # Head shakes no, every five frames.
    for i, f in enumerate(range(1, 31, 5)):
        c.pose(f, "head", fwd=0.1, turn=0.14 if i % 2 == 0 else -0.14)
    return c


def clip_march():
    """Stomping over to your window: quicker, bigger steps, a deep squash and a tap on
    every footfall, leaning in, arms swinging hard, ears back."""
    c = Clip("march", 20)
    landL, landR = walk_cycle(c, stride=0.5, bob=0.045, squash=0.11, swing=0.7, roll=0.1, shin=0.3, head_level=0.04)
    c.mark("tap", landL).mark("tap", landR)
    c.pose(1, "chest", fwd=0.12)
    c.pose(1, "neck", fwd=0.06)
    return c


def clip_close():
    """Shutting the tab: one big one-paw bonk. Crouch, the right paw goes high and holds,
    then comes down in two frames. He squashes on it and holds it before he lets go.
    One hit, on the frame the paw lands."""
    c = Clip("close", 24)
    hit = 13
    c.move(1).size(1, "root")
    c.size(4, "root", 1.08, 0.9).move(4)
    c.size(8, "root", 0.95, 1.07).move(8, up=0.02).size(11, "root", 0.96, 1.06).move(11, up=0.02)
    c.size(hit, "root", 1.14, 0.85).move(hit).size(17, "root", 1.06, 0.93).move(17)
    c.size(21, "root", 1.0, 1.0)
    # Body: back on the wind-up, over hard on the bonk.
    c.pose(1, "spine").pose(4, "spine", fwd=0.06).pose(8, "spine", fwd=-0.14).pose(11, "spine", fwd=-0.16)
    c.pose(hit, "spine", fwd=0.14).pose(17, "spine", fwd=0.11).pose(21, "spine")
    c.pose(1, "head").pose(8, "head", fwd=-0.1, turn=-0.12).pose(11, "head", fwd=-0.1, turn=-0.12)
    c.pose(hit, "head", fwd=0.06).pose(17, "head", fwd=0.05).pose(21, "head")
    # The bonking arm: up and back, held, then down onto the tab in front of him.
    c.pose(1, "upper_arm.R").pose(4, "upper_arm.R", fwd=-0.3, out=0.1)
    c.pose(8, "upper_arm.R", fwd=1.6, out=1.5).pose(11, "upper_arm.R", fwd=1.7, out=1.55)
    c.pose(hit, "upper_arm.R", fwd=1.2, out=0.05).pose(17, "upper_arm.R", fwd=1.15, out=0.05)
    c.pose(21, "upper_arm.R")
    c.pose(1, "paw.R").pose(11, "paw.R", fwd=-0.2).pose(hit, "paw.R", fwd=0.35).pose(17, "paw.R", fwd=0.35)
    c.pose(21, "paw.R")
    # The other arm out a little for balance.
    c.pose(1, "upper_arm.L").pose(8, "upper_arm.L", out=0.35).pose(hit, "upper_arm.L", out=0.55, fwd=-0.2)
    c.pose(17, "upper_arm.L", out=0.5, fwd=-0.2).pose(21, "upper_arm.L")
    # Ears up on the wind-up, flat on the bonk. Tail goes up with it.
    c.pair(1, "ear").pair(8, "ear", fwd=0.1).pair(hit, "ear", fwd=-0.45, out=0.3).pair(17, "ear", fwd=-0.4, out=0.3)
    c.pair(21, "ear")
    c.pose(1, "tail_1").pose(8, "tail_1", fwd=-0.2).pose(hit, "tail_1", fwd=0.4).pose(21, "tail_1")
    c.mark("hit", hit)
    return c


def clip_notice():
    """The moment he catches you: a little crouch, then he pops up startled, eyes wide,
    ears straight up, arms out, tail straight up. The hit is the pop. He lands and
    settles back to rest. Plays once, so it starts and ends at rest."""
    c = Clip("notice", 20, loops=False)
    pop = 5
    c.move(1).size(1, "root")
    c.size(3, "root", 1.07, 0.92).move(3)
    c.size(pop, "root", 0.9, 1.14).move(pop, up=0.08)
    c.size(8, "root", 0.97, 1.05).move(8, up=0.1)
    c.size(11, "root", 1.1, 0.9).move(11)
    c.size(14, "root", 1.0, 1.0).move(14).size(21, "root").move(21)
    for eye in ("eyeL", "eyeR"):
        c.size(1, eye).size(3, eye, 1.0, 0.8).size(pop, eye, 1.35, 1.35).size(11, eye, 1.3, 1.3)
        c.size(15, eye, 1.1, 1.1).size(21, eye)
    c.pair(1, "ear").pair(pop, "ear", fwd=0.15, out=-0.2).pair(11, "ear", fwd=0.15, out=-0.2).pair(21, "ear")
    c.pair(1, "upper_arm").pair(3, "upper_arm", out=0.1).pair(pop, "upper_arm", out=0.9, fwd=0.3)
    c.pair(11, "upper_arm", out=0.8, fwd=0.25).pair(15, "upper_arm", out=0.25).pair(21, "upper_arm")
    c.pose(1, "head").pose(3, "head", fwd=0.05).pose(pop, "head", fwd=-0.08).pose(11, "head", fwd=-0.06)
    c.pose(21, "head")
    c.pose(1, "tail_1").pose(pop, "tail_1", fwd=0.5).pose(11, "tail_1", fwd=0.45).pose(21, "tail_1")
    c.mark("hit", pop)
    return c


def clip_emerge():
    """Down out of the notch, in place. The app moves him from the notch to the desk and
    times the drop so that he lands on the hit. He starts stretched thin with his arms up,
    as if falling, lands with a big squash (the hit), bounces once and settles to rest.
    The root stays on the floor."""
    c = Clip("emerge", 20, loops=False)
    land = 5
    c.size(1, "root", 0.75, 1.3).size(land - 1, "root", 0.78, 1.28)
    c.size(land, "root", 1.3, 0.7).mark("hit", land)
    c.size(8, "root", 0.92, 1.1).size(11, "root", 1.06, 0.94).size(14, "root").size(21, "root")
    c.pair(1, "upper_arm", out=2.4).pair(land - 1, "upper_arm", out=2.3)
    c.pair(land, "upper_arm", out=1.0, fwd=0.2).pair(9, "upper_arm", out=0.6).pair(15, "upper_arm").pair(21, "upper_arm")
    c.pair(1, "thigh", fwd=0.15).pair(land - 1, "thigh", fwd=0.15).pair(land, "thigh").pair(21, "thigh")
    c.pair(1, "ear", fwd=-0.25).pair(land, "ear", fwd=0.35, out=0.2)
    c.pair(9, "ear", fwd=-0.1).pair(13, "ear", fwd=0.08).pair(17, "ear").pair(21, "ear")
    c.pose(1, "head", fwd=-0.05).pose(land, "head", fwd=0.1).pose(9, "head", fwd=-0.04).pose(14, "head").pose(21, "head")
    c.pose(1, "tail_1", fwd=0.5).pose(land, "tail_1", fwd=-0.2).pose(10, "tail_1", fwd=0.15).pose(15, "tail_1").pose(21, "tail_1")
    return c


def clip_retreat():
    """Back up into the notch, in place. From rest he crouches, holds it, then springs (the
    hit is the take-off) into a tall stretch with his arms up, and holds that to the end.
    The app starts moving him up on the hit and hides him in the notch. The root stays on
    the floor, and the clip ends stretched, not at rest."""
    c = Clip("retreat", 15, loops=False)
    off = 8
    c.size(1, "root").size(5, "root", 1.15, 0.84).size(off - 1, "root", 1.17, 0.82)
    c.size(off, "root", 0.8, 1.3).mark("hit", off)
    c.size(11, "root", 0.72, 1.38).size(16, "root", 0.72, 1.38)
    c.pair(1, "upper_arm").pair(5, "upper_arm", fwd=-0.45, out=0.2).pair(off - 1, "upper_arm", fwd=-0.5, out=0.2)
    c.pair(off, "upper_arm", out=2.4).pair(11, "upper_arm", out=2.6).pair(16, "upper_arm", out=2.6)
    c.pair(1, "thigh").pair(5, "thigh", fwd=0.25).pair(off - 1, "thigh", fwd=0.25).pair(off, "thigh", fwd=-0.1).pair(16, "thigh", fwd=-0.1)
    c.pose(1, "head").pose(5, "head", fwd=0.1).pose(off, "head", fwd=-0.1).pose(16, "head", fwd=-0.06)
    c.pair(1, "ear").pair(5, "ear", fwd=0.15).pair(off, "ear", fwd=-0.3).pair(16, "ear", fwd=-0.35)
    c.pose(1, "tail_1").pose(off, "tail_1", fwd=-0.35).pose(16, "tail_1", fwd=-0.4)
    return c


def clip_stroll():
    """A relaxed slow walk round the desk: paws behind his back, small slow steps, a soft
    bob, and his head turning to look about him, once each way a loop."""
    c = Clip("stroll", 40)
    walk_cycle(c, stride=0.25, bob=0.02, squash=0.03, swing=0, roll=0.05, arms=False, shin=0.12, head_level=0.02)
    c.pair(1, "upper_arm", fwd=-0.55, out=-0.12)
    c.pair(1, "paw", fwd=-0.35, out=-0.3)
    q = c.length // 4
    for i, turn in enumerate((0.0, 0.35, 0.0, -0.35)):
        level = -0.02 if i % 2 == 0 else 0.02
        c.pose(1 + i * q, "head", fwd=level, turn=turn)
    c.pose(1, "chest", fwd=-0.03)
    return c


def clip_wait():
    """Waiting on you: arms folded as far as stubby arms fold, a foot tapping twice a
    second (a tap on each), weight on the other leg, head tipped, tail tip flicking."""
    c = Clip("wait", 24)
    c.pair(1, "upper_arm", fwd=1.15, out=-0.55)
    c.pair(1, "paw", out=-1.1, fwd=0.2)
    c.pose(1, "root", side=0.04).pose(1, "chest", fwd=-0.04)
    c.pose(1, "head", side=0.12, fwd=0.03).pose(13, "head", side=0.15, fwd=0.03)
    for toe_up, down in ((5, 8), (17, 20)):
        c.pose(1 if toe_up == 5 else 10, "foot.R").pose(toe_up, "foot.R", fwd=-0.55).pose(down, "foot.R")
        c.size(toe_up, "root", 0.99, 1.012).size(down, "root", 1.025, 0.98)
        c.mark("tap", down)
    c.size(1, "root").size(11, "root").size(23, "root")
    c.pose(1, "foot.R").pose(23, "foot.R")
    c.pose(1, "tail_3").pose(9, "tail_3", turn=0.35).pose(12, "tail_3").pose(21, "tail_3", turn=-0.35)
    return c


def clip_point():
    """'I'm watching you', for a paw with no fingers: the right paw comes up to his
    glasses and holds, then thrusts out at you (the hit), holds, and goes back to rest."""
    c = Clip("point", 32, loops=False)
    thrust = 14
    c.pose(1, "upper_arm.R").pose(5, "upper_arm.R", fwd=2.6, out=-0.35).pose(11, "upper_arm.R", fwd=2.65, out=-0.35)
    c.pose(thrust, "upper_arm.R", fwd=1.7, out=0.4).pose(24, "upper_arm.R", fwd=1.65, out=0.4)
    c.pose(29, "upper_arm.R").pose(33, "upper_arm.R")
    c.pose(1, "paw.R").pose(5, "paw.R", fwd=0.6).pose(11, "paw.R", fwd=0.6).pose(thrust, "paw.R", fwd=-0.25)
    c.pose(24, "paw.R", fwd=-0.25).pose(29, "paw.R").pose(33, "paw.R")
    c.pose(1, "chest").pose(5, "chest", fwd=-0.04).pose(11, "chest", fwd=-0.05).pose(thrust, "chest", fwd=0.12)
    c.pose(24, "chest", fwd=0.1).pose(29, "chest").pose(33, "chest")
    c.pose(1, "head").pose(5, "head", side=0.06).pose(11, "head", side=0.06).pose(thrust, "head", fwd=0.08)
    c.pose(24, "head", fwd=0.07).pose(29, "head").pose(33, "head")
    c.size(1, "root").size(thrust - 1, "root").size(thrust, "root", 1.06, 0.95).size(17, "root").size(33, "root")
    c.mark("hit", thrust)
    c.pair(1, "ear").pair(5, "ear", fwd=0.1).pair(thrust, "ear", fwd=-0.3, out=0.3).pair(24, "ear", fwd=-0.25, out=0.25).pair(33, "ear")
    return c


def clip_present():
    """Showing you your report card: both paws come up in front of him and the card pops
    out between them, facing you (the hit is the card at full size), a proud little
    bounce, a hold, then the card goes away and he is back at rest."""
    c = Clip("present", 40, loops=False)
    up = 10
    c.pair(1, "upper_arm").pair(6, "upper_arm", fwd=1.2, out=-0.2).pair(up, "upper_arm", fwd=1.35, out=-0.3)
    c.pair(30, "upper_arm", fwd=1.35, out=-0.3).pair(35, "upper_arm", fwd=0.8).pair(41, "upper_arm")
    c.pair(1, "paw").pair(up, "paw", fwd=0.4, out=-0.4).pair(30, "paw", fwd=0.4, out=-0.4).pair(36, "paw").pair(41, "paw")
    c.size(1, "card").size(6, "card").size(up, "card", 10, 10).size(30, "card", 10, 10).size(34, "card").size(41, "card")
    c.size(1, "root").size(up, "root").size(13, "root", 1.07, 0.93).size(16, "root", 0.96, 1.05).size(19, "root").size(41, "root")
    c.move(1).move(13).move(16, up=0.03).move(19).move(41)
    c.mark("hit", up)
    c.pose(1, "chest").pose(up, "chest", fwd=-0.06).pose(30, "chest", fwd=-0.06).pose(36, "chest").pose(41, "chest")
    c.pose(1, "head").pose(up, "head", side=-0.1, fwd=-0.06).pose(30, "head", side=-0.12, fwd=-0.06).pose(36, "head").pose(41, "head")
    c.pose(1, "tail_1").pose(up, "tail_1", fwd=0.35).pose(34, "tail_1").pose(41, "tail_1")
    for i, f in enumerate(range(14, 31, 4)):
        c.pose(f, "tail_2", turn=0.3 if i % 2 == 0 else -0.3)
    c.pose(1, "tail_2").pose(34, "tail_2").pose(41, "tail_2")
    return c


CLIPS = [clip_idle, clip_walk, clip_carry, clip_watch, clip_suspicious, clip_scold,
         clip_march, clip_close, clip_notice, clip_emerge, clip_retreat, clip_stroll,
         clip_wait, clip_point, clip_present]


# --- keying ------------------------------------------------------------------------------

def rest(rig):
    for bone in rig.pose.bones:
        bone.location = (0, 0, 0)
        bone.rotation_euler = (0, 0, 0)
        bone.rotation_quaternion = (1, 0, 0, 0)
        bone.scale = (1, 1, 1)


def local_axes(pose_bone):
    """The bone's rest turn in the armature, and which of its own axes lies along X, Y, Z."""
    m = pose_bone.bone.matrix_local.to_3x3()
    along = {}
    for i in range(3):
        column = Vector((m[0][i], m[1][i], m[2][i]))
        along[i] = max(range(3), key=lambda w: abs(column[w]))
    return m, along


def make_action(rig, clip, bone_map=None):
    """Keys one clip on `rig`.

    The clip is written for the bones above. For a rig with other bones, `bone_map` says
    where each of them goes: {bone above: [(bone on that rig, share), ...]}. A share is how
    much of the turn that bone takes, so a chest turn can be spread over two spine bones.
    A bone above that is not in the map, or maps to [], is left out of the clip. The turns
    are in the armature's axes, so they come out the same whatever way the bones there
    point. Such a rig is keyed in quaternions (a bone that does not lie along an axis turns
    the short way between keys); the blockout's own rig keeps its Euler keys.
    """
    clip.finished()
    rest(rig)
    made = bpy.data.actions.new(clip.name)
    made.use_fake_user = True  # or Blender throws the action away when the file is saved
    rig.animation_data_create()
    rig.animation_data.action = made
    last_euler = {}
    last_quat = {}
    by_frame = {}
    for (bone, channel), frames in clip.keys.items():
        goes_to = bone_map.get(bone, []) if bone_map is not None else [(bone, 1.0)]
        for target, share in goes_to:
            if target not in rig.pose.bones:
                continue
            for frame, value in frames.items():
                by_frame.setdefault(frame, []).append((target, channel, value, share))
    for frame in sorted(by_frame):
        for bone_name, channel, value, share in by_frame[frame]:
            bone = rig.pose.bones[bone_name]
            m, along = local_axes(bone)
            if channel == "rot" and bone.rotation_mode == "QUATERNION":
                turn = Quaternion().slerp(Euler(value, "XYZ").to_quaternion(), share)
                local = (m.inverted() @ turn.to_matrix() @ m).to_quaternion()
                if bone_name in last_quat and local.dot(last_quat[bone_name]) < 0:
                    local.negate()
                last_quat[bone_name] = local
                bone.rotation_quaternion = local
                bone.keyframe_insert("rotation_quaternion", frame=frame, group=bone_name)
            elif channel == "rot":
                turn = Euler(value, "XYZ").to_matrix()
                local = (m.inverted() @ turn @ m).to_euler("XYZ", last_euler.get(bone_name, Euler()))
                last_euler[bone_name] = local
                bone.rotation_euler = local
                bone.keyframe_insert("rotation_euler", frame=frame, group=bone_name)
            elif channel == "move":
                bone.location = m.inverted() @ Vector(value)
                bone.keyframe_insert("location", frame=frame, group=bone_name)
            elif channel == "size":
                # (wide, tall), or (x, y, z) to give the depth its own number.
                world = tuple(value) if len(value) == 3 else (value[0], value[0], value[1])
                bone.scale = tuple(world[along[i]] for i in range(3))
                bone.keyframe_insert("scale", frame=frame, group=bone_name)
    end = clip.length + 1
    made.use_frame_range = True
    made.frame_start, made.frame_end = 1, end
    made.use_cyclic = clip.loops
    for kind, frame in clip.marks:
        made.pose_markers.new(kind).frame = frame
    rig.animation_data.action = None
    rest(rig)
    return made


def build(out_path, force=False):
    if os.path.exists(out_path) and not force:
        raise SystemExit("%s is already there. Add --force to write over it." % out_path)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    obj, owner = build_mesh()
    rig = build_rig()
    skin(obj, rig, owner)
    made = [make_action(rig, clip()) for clip in CLIPS]
    rig.animation_data.action = bpy.data.actions["idle"]
    scene.frame_start, scene.frame_end = 1, 49
    scene.frame_set(1)
    bpy.ops.wm.save_as_mainfile(filepath=out_path)
    print("CAT saved", out_path)
    for action in made:
        marks = ", ".join("%s %d" % (m.name, m.frame) for m in action.pose_markers)
        print("CAT  %-11s %3d frames  %s  %s" % (action.name, action.frame_end - action.frame_start,
                                               "loop" if action.use_cyclic else "once", marks))


# --- previews ----------------------------------------------------------------------------
# Used here for a plain look (Workbench, a grey floor) and by make_office_scene.py for the
# office. Nothing here is saved into the .blend.

# The order the manager uses them: on duty in the notch, he catches you, pops out onto
# the desk, tells you off, marches over, shuts the tab and goes back up.
CLIP_ORDER = ["idle", "walk", "stroll", "carry", "wait", "watch", "suspicious", "notice",
              "emerge", "point", "scold", "march", "close", "present", "retreat", "blink"]


def add_label(camera, size=0.09, at=(-0.68, 0.6, -1.0), colour=(0.1, 0.1, 0.12, 1.0)):
    """A caption that rides on the camera: the clip, the frame, and HIT or TAP."""
    text_data = bpy.data.curves.new("Label", "FONT")
    text_data.size = size
    label = bpy.data.objects.new("Label", text_data)
    bpy.context.scene.collection.objects.link(label)
    label.parent = camera
    label.location = at
    mat = material("label", colour)
    if mat.node_tree:
        # Lit or not, the words stay their colour.
        nodes = mat.node_tree.nodes
        out = next(n for n in nodes if n.type == "OUTPUT_MATERIAL")
        emit = nodes.new("ShaderNodeEmission")
        emit.inputs["Color"].default_value = colour
        mat.node_tree.links.new(emit.outputs[0], out.inputs["Surface"])
    label.data.materials.append(mat)
    return text_data


def render_clips(folder, text_data, shots=6, loops_in_video=3, loops_in_reel=2, size=360):
    """For each clip: an MP4, six moments on the contact sheet, and its part of the reel
    (every clip back to back, in the order the manager uses them)."""
    import shutil
    import numpy as np

    os.makedirs(folder, exist_ok=True)
    scene = bpy.context.scene
    rig = next(o for o in scene.objects if o.type == "ARMATURE")
    rig.hide_render = True
    if hasattr(scene.render.image_settings, "media_type"):
        scene.render.image_settings.media_type = "IMAGE"
    scene.render.image_settings.file_format = "PNG"
    reel = os.path.join(folder, "_frames_reel")
    os.makedirs(reel, exist_ok=True)
    reel_count = 0
    sheet = []
    for name in [n for n in CLIP_ORDER if n in bpy.data.actions]:
        action = bpy.data.actions[name]
        # A bone the clip does not key keeps whatever the last clip left on it, so start
        # each clip from rest, as the app does.
        rest(rig)
        rig.animation_data.action = action
        first, last = int(action.frame_start), int(action.frame_end)
        marks = {int(m.frame): m.name for m in action.pose_markers}

        def caption(frame):
            word = name + "  " + str(frame - first + 1)
            if frame in marks:
                word += "  " + marks[frame].upper()
            text_data.body = word

        frames_dir = os.path.join(folder, "_frames_" + name)
        os.makedirs(frames_dir, exist_ok=True)
        one_pass = list(range(first, last + (0 if action.use_cyclic else 1)))
        drawn = []
        for frame in one_pass:
            scene.frame_set(frame)
            caption(frame)
            path = os.path.join(frames_dir, "%04d.png" % len(drawn))
            scene.render.filepath = path
            bpy.ops.render.render(write_still=True)
            drawn.append(path)
        # Loops play again from the frames already drawn.
        count = len(drawn)
        for _ in range(loops_in_video - 1 if action.use_cyclic else 0):
            for path in drawn:
                shutil.copy(path, os.path.join(frames_dir, "%04d.png" % count))
                count += 1
        for _ in range(loops_in_reel if action.use_cyclic else 1):
            for path in drawn:
                shutil.copy(path, os.path.join(reel, "%05d.png" % reel_count))
                reel_count += 1
        # A short still beat between clips in the reel.
        for _ in range(8):
            shutil.copy(drawn[-1], os.path.join(reel, "%05d.png" % reel_count))
            reel_count += 1
        print("CAT drew", name, len(drawn), "frames")

        # Six moments for the contact sheet, each mark among them.
        moments = sorted(set([first + round(i * (last - first) / (shots - 1)) for i in range(shots)]))
        for frame in marks:
            if frame not in moments:
                moments.append(frame)
        moments = sorted(moments)
        while len(moments) > shots:
            # More marks than shots (wait taps 16 times): then marks can go too.
            spare = [m for m in moments if m not in marks and m != first] or [m for m in moments if m != first]
            moments.remove(spare[len(spare) // 2])
        row = []
        for frame in moments:
            path = drawn[min(frame - first, len(drawn) - 1)]
            image = bpy.data.images.load(path)
            w, h = image.size
            pixels = np.array(image.pixels[:], dtype=np.float32).reshape(h, w, 4)
            bpy.data.images.remove(image)
            row.append(pixels)
        while len(row) < shots:
            row.append(np.ones_like(row[0]))
        sheet.append(np.concatenate(row, axis=1))
    # Image rows run bottom to top, so the first clip goes last.
    whole = np.concatenate(list(reversed(sheet)), axis=0)
    height, width = whole.shape[:2]
    out = bpy.data.images.new("sheet", width=width, height=height, alpha=True)
    out.pixels = whole.ravel()
    out.filepath_raw = os.path.join(folder, "contact_sheet.png")
    out.file_format = "PNG"
    out.save()
    print("CAT sheet", out.filepath_raw)
    stitch(folder)


def stitch(folder):
    """Joins each folder of drawn frames into an MP4 with Blender's own video editor, then
    throws the frames away. Blender has its own FFmpeg, so nothing else is needed."""
    import shutil

    for name in sorted(os.listdir(folder)):
        if not name.startswith("_frames_"):
            continue
        source = os.path.join(folder, name)
        files = sorted(f for f in os.listdir(source) if f.endswith(".png"))
        first = bpy.data.images.load(os.path.join(source, files[0]))
        w, h = first.size
        bpy.data.images.remove(first)
        scene = bpy.data.scenes.new("video_" + name)
        scene.render.fps = FPS
        # The frames are already finished pictures: pass them through as they are.
        scene.view_settings.view_transform = "Standard"
        scene.view_settings.look = "None"
        scene.render.resolution_x, scene.render.resolution_y = w, h
        scene.render.resolution_percentage = 100
        editor = scene.sequence_editor_create()
        strips = editor.strips if hasattr(editor, "strips") else editor.sequences
        strip = strips.new_image("frames", os.path.join(source, files[0]), 1, 1)
        for f in files[1:]:
            strip.elements.append(f)
        scene.frame_start, scene.frame_end = 1, len(files)
        try:
            scene.render.image_settings.media_type = "VIDEO"
        except Exception:
            pass
        scene.render.image_settings.file_format = "FFMPEG"
        scene.render.ffmpeg.format = "MPEG4"
        scene.render.ffmpeg.codec = "H264"
        scene.render.ffmpeg.constant_rate_factor = "HIGH"
        scene.render.use_file_extension = False
        scene.render.filepath = os.path.join(folder, name[len("_frames_"):] + ".mp4")
        bpy.ops.render.render(animation=True, scene=scene.name)
        bpy.data.scenes.remove(scene)
        shutil.rmtree(source)
        print("CAT video", os.path.join(folder, name[len("_frames_"):] + ".mp4"))


def preview(folder):
    """The plain look: Workbench, a grey floor, an orthographic camera from the front and
    a little to his left."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.color_type = "MATERIAL"
    shading.show_shadows = True
    shading.show_cavity = True
    scene.render.resolution_x = scene.render.resolution_y = 360
    scene.render.resolution_percentage = 100
    bpy.ops.mesh.primitive_plane_add(size=4, location=(0, 0, 0))
    bpy.context.active_object.data.materials.append(material("floor", (0.82, 0.86, 0.9, 1.0)))
    camera_data = bpy.data.cameras.new("PreviewCam")
    camera_data.type = "ORTHO"
    camera_data.ortho_scale = 1.45
    camera = bpy.data.objects.new("PreviewCam", camera_data)
    scene.collection.objects.link(camera)
    camera.location = (1.15, -2.3, 1.05)
    camera.rotation_euler = (Vector((0, 0, 0.5)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera
    render_clips(folder, add_label(camera))


if __name__ == "__main__":
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if arguments and arguments[0] == "--preview":
        preview(arguments[1] if len(arguments) > 1 else "preview")
    else:
        paths = [a for a in arguments if not a.startswith("--")]
        if not paths:
            raise SystemExit("Say where to save it: ... -P make_cat_blockout.py -- /path/to/cat_blockout.blend")
        build(paths[0], force="--force" in arguments)
