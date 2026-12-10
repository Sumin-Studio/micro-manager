"""Builds a blocked-out cat manager: a predicted rig, a rough stand-in body and the nine
desktop clips, so the app can run end to end before the real model is rigged.

It is a first pass, not the final animation. The point is the rig's bone names, the clip
names, the timing and the hit marks. The body is boxes and balls, there to be thrown away:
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
from mathutils import Euler, Matrix, Vector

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
    "thigh.L":     ((0.075, 0, 0.17),   (0.075, 0, 0.11),    "hips",        False, True),
    "shin.L":      ((0.075, 0, 0.11),   (0.075, 0, 0.05),    "thigh.L",     True,  True),
    "foot.L":      ((0.075, 0, 0.05),   (0.075, -0.07, 0.05), "shin.L",     True,  True),
    "thigh.R":     ((-0.075, 0, 0.17),  (-0.075, 0, 0.11),   "hips",        False, True),
    "shin.R":      ((-0.075, 0, 0.11),  (-0.075, 0, 0.05),   "thigh.R",     True,  True),
    "foot.R":      ((-0.075, 0, 0.05),  (-0.075, -0.07, 0.05), "shin.R",    True,  True),
}

FUR = (0.93, 0.62, 0.32, 1.0)
CREAM = (0.98, 0.9, 0.78, 1.0)
NAVY = (0.07, 0.1, 0.26, 1.0)
WHITE = (0.95, 0.95, 0.95, 1.0)
RED = (0.78, 0.08, 0.1, 1.0)
BLACK = (0.03, 0.03, 0.035, 1.0)
PINK = (0.95, 0.5, 0.55, 1.0)
COLOURS = {"fur": FUR, "cream": CREAM, "navy": NAVY, "white": WHITE, "red": RED, "black": BLACK, "pink": PINK}


def material(name, colour):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = colour
    if mat.node_tree is None:
        mat.use_nodes = True
    if mat.node_tree:
        for node in mat.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                node.inputs["Base Color"].default_value = colour
                node.inputs["Roughness"].default_value = 0.7
    return mat


# --- the stand-in body -------------------------------------------------------------------

def build_mesh():
    """Boxes and balls, each one moved by one bone. Returns the object and its owners."""
    bm = bmesh.new()
    owner = {}
    slots = list(COLOURS)

    def place(verts, bone, colour):
        faces = set()
        for v in verts:
            owner[v] = bone
            faces.update(v.link_faces)
        for f in faces:
            f.material_index = slots.index(colour)
            f.smooth = False

    def box(bone, colour, centre, half):
        made = bmesh.ops.create_cube(bm, size=2.0)
        for v in made["verts"]:
            v.co = Vector((v.co.x * half[0], v.co.y * half[1], v.co.z * half[2])) + Vector(centre)
        place(made["verts"], bone, colour)

    def ball(bone, colour, centre, radii, segments=10, rings=7):
        made = bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=1.0)
        for v in made["verts"]:
            v.co = Vector((v.co.x * radii[0], v.co.y * radii[1], v.co.z * radii[2])) + Vector(centre)
        place(made["verts"], bone, colour)

    def along(bone, colour, start, end, thick, cone=False, sides=6):
        """A stiff piece from `start` to `end`: a six-sided tube, or a four-sided cone."""
        start, end = Vector(start), Vector(end)
        length = (end - start).length
        if cone:
            made = bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=thick, radius2=0.0, depth=length)
        else:
            made = bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=thick, radius2=thick * 0.85, depth=length)
        turn = Vector((0, 0, 1)).rotation_difference((end - start).normalized()).to_matrix()
        middle = (start + end) / 2
        for v in made["verts"]:
            v.co = turn @ v.co + middle
        place(made["verts"], bone, colour)

    # Body: trousers, then the jacket, a white shirt front and a red tie.
    box("hips", "navy", (0, 0, 0.2), (0.13, 0.1, 0.05))
    box("spine", "navy", (0, 0, 0.31), (0.14, 0.105, 0.06))
    box("chest", "navy", (0, 0, 0.41), (0.15, 0.11, 0.06))
    box("chest", "white", (0, -0.108, 0.42), (0.05, 0.006, 0.045))
    box("chest", "red", (0, -0.117, 0.39), (0.018, 0.006, 0.065))
    # The head, half of him: a chunky ball, a muzzle, a nose.
    ball("head", "fur", (0, 0, 0.70), (0.25, 0.21, 0.21))
    ball("head", "cream", (0, -0.185, 0.615), (0.075, 0.04, 0.045), 8, 5)
    box("head", "pink", (0, -0.228, 0.645), (0.015, 0.008, 0.01))
    # Square black glasses, on the head, round the eyes.
    for x in (0.095, -0.095):
        y, z, r, t = -0.226, 0.68, 0.055, 0.009
        box("head", "black", (x, y, z + r), (r + t, 0.006, t))
        box("head", "black", (x, y, z - r), (r + t, 0.006, t))
        box("head", "black", (x + r, y, z), (t, 0.006, r))
        box("head", "black", (x - r, y, z), (t, 0.006, r))
    box("head", "black", (0, -0.226, 0.69), (0.03, 0.006, 0.007))
    # Eyes: each on its own bone, with its middle on the bone's head.
    ball("eyeL", "black", BONES["eyeL"][0], (0.03, 0.02, 0.04), 8, 6)
    ball("eyeR", "black", BONES["eyeR"][0], (0.03, 0.02, 0.04), 8, 6)
    # Ears and tail.
    for side in ("L", "R"):
        head, tail = BONES["ear." + side][:2]
        along("ear." + side, "fur", head, tail, 0.065, cone=True)
    for name, thick in (("tail_1", 0.03), ("tail_2", 0.027), ("tail_3", 0.024)):
        head, tail = BONES[name][:2]
        along(name, "fur", head, tail, thick)
    # Stubby arms: a navy sleeve and a round paw. Short legs and black shoes.
    for side, sign in (("L", 1), ("R", -1)):
        head, tail = BONES["upper_arm." + side][:2]
        along("upper_arm." + side, "navy", head, tail, 0.045)
        ball("paw." + side, "fur", BONES["paw." + side][0], (0.045, 0.045, 0.045), 8, 6)
        for part in ("thigh", "shin"):
            head, tail = BONES[part + "." + side][:2]
            along(part + "." + side, "navy", head, tail, 0.045)
        box("foot." + side, "black", (0.075 * sign, -0.025, 0.025), (0.045, 0.065, 0.025))

    bm.verts.index_update()
    by_index = {v.index: bone for v, bone in owner.items()}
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
    for index, bone in owner.items():
        groups[bone].add([index], 1.0, "REPLACE")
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


CLIPS = [clip_idle, clip_walk, clip_carry, clip_watch, clip_suspicious, clip_scold,
         clip_march, clip_close, clip_notice]


# --- keying ------------------------------------------------------------------------------

def rest(rig):
    for bone in rig.pose.bones:
        bone.location = (0, 0, 0)
        bone.rotation_euler = (0, 0, 0)
        bone.scale = (1, 1, 1)


def local_axes(pose_bone):
    """The bone's rest turn in the armature, and which of its own axes lies along X, Y, Z."""
    m = pose_bone.bone.matrix_local.to_3x3()
    along = {}
    for i in range(3):
        column = Vector((m[0][i], m[1][i], m[2][i]))
        along[i] = max(range(3), key=lambda w: abs(column[w]))
    return m, along


def make_action(rig, clip):
    clip.finished()
    rest(rig)
    made = bpy.data.actions.new(clip.name)
    made.use_fake_user = True  # or Blender throws the action away when the file is saved
    rig.animation_data_create()
    rig.animation_data.action = made
    last_euler = {}
    by_frame = {}
    for (bone, channel), frames in clip.keys.items():
        for frame, value in frames.items():
            by_frame.setdefault(frame, []).append((bone, channel, value))
    for frame in sorted(by_frame):
        for bone_name, channel, value in by_frame[frame]:
            bone = rig.pose.bones[bone_name]
            m, along = local_axes(bone)
            if channel == "rot":
                turn = Euler(value, "XYZ").to_matrix()
                local = (m.inverted() @ turn @ m).to_euler("XYZ", last_euler.get(bone_name, Euler()))
                last_euler[bone_name] = local
                bone.rotation_euler = local
                bone.keyframe_insert("rotation_euler", frame=frame, group=bone_name)
            elif channel == "move":
                bone.location = m.inverted() @ Vector(value)
                bone.keyframe_insert("location", frame=frame, group=bone_name)
            elif channel == "size":
                wide, tall = value
                world = (wide, wide, tall)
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

def preview(folder):
    """One MP4 per clip and a contact sheet, drawn with Workbench. Nothing is saved."""
    import numpy as np

    os.makedirs(folder, exist_ok=True)
    scene = bpy.context.scene
    rig = next(o for o in scene.objects if o.type == "ARMATURE")
    rig.data.show_bone_colors = False
    rig.hide_render = True

    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.color_type = "MATERIAL"
    shading.show_shadows = True
    shading.show_cavity = True
    scene.render.resolution_x = scene.render.resolution_y = 360
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    if scene.world is None:
        scene.world = bpy.data.worlds.new("World")

    # A floor so the bob and the squash read.
    bpy.ops.mesh.primitive_plane_add(size=4, location=(0, 0, 0))
    floor = bpy.context.active_object
    floor.data.materials.append(material("floor", (0.82, 0.86, 0.9, 1.0)))

    camera_data = bpy.data.cameras.new("PreviewCam")
    camera_data.type = "ORTHO"
    camera_data.ortho_scale = 1.45
    camera = bpy.data.objects.new("PreviewCam", camera_data)
    scene.collection.objects.link(camera)
    camera.location = (1.15, -2.3, 1.05)
    look = Vector((0, 0, 0.5)) - camera.location
    camera.rotation_euler = look.to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera

    text_data = bpy.data.curves.new("Label", "FONT")
    text_data.size = 0.09
    label = bpy.data.objects.new("Label", text_data)
    scene.collection.objects.link(label)
    label.parent = camera
    label.location = (-0.68, 0.6, -1.0)
    label.data.materials.append(material("label", (0.1, 0.1, 0.12, 1.0)))

    names = [c().name for c in CLIPS]
    shots = 6
    sheet = []
    video = True
    for name in names:
        action = bpy.data.actions[name]
        rig.animation_data.action = action
        first, last = int(action.frame_start), int(action.frame_end)
        scene.frame_start, scene.frame_end = first, last
        marks = {int(m.frame): m.name for m in action.pose_markers}

        def caption(frame):
            word = name + "  " + str(frame - first + 1)
            if frame in marks:
                word += "  " + marks[frame].upper()
            text_data.body = word

        # The clip as a video. A loop plays three times.
        if video:
            frames_dir = os.path.join(folder, "_frames_" + name)
            os.makedirs(frames_dir, exist_ok=True)
            # Draw each frame with its caption, then join them as a video.
            scene.render.image_settings.media_type = "IMAGE"
            scene.render.image_settings.file_format = "PNG"
            count = 0
            repeats = 3 if action.use_cyclic else 1
            for _ in range(repeats):
                for frame in range(first, last + (0 if action.use_cyclic else 1)):
                    scene.frame_set(frame)
                    caption(frame)
                    scene.render.filepath = os.path.join(frames_dir, "%04d.png" % count)
                    bpy.ops.render.render(write_still=True)
                    count += 1
            print("CAT drew", name, count, "frames")

        # Six moments for the contact sheet, each mark among them.
        moments = sorted(set([first + round(i * (last - first) / (shots - 1)) for i in range(shots)]))
        for frame in marks:
            if frame not in moments:
                moments.append(frame)
        moments = sorted(moments)
        while len(moments) > shots:
            spare = [m for m in moments if m not in marks and m not in (first,)]
            moments.remove(spare[len(spare) // 2])
        row = []
        scene.render.image_settings.media_type = "IMAGE"
        scene.render.image_settings.file_format = "PNG"
        for frame in moments:
            scene.frame_set(frame)
            caption(frame)
            path = os.path.join(folder, "_still.png")
            scene.render.filepath = path
            bpy.ops.render.render(write_still=True)
            image = bpy.data.images.load(path)
            pixels = np.array(image.pixels[:], dtype=np.float32).reshape(image.size[1], image.size[0], 4)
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
    os.remove(os.path.join(folder, "_still.png"))
    print("CAT sheet", out.filepath_raw)
    stitch(folder)


def stitch(folder):
    """Joins each clip's drawn frames into an MP4 with Blender's own video editor, then
    throws the frames away. Blender has its own FFmpeg, so nothing else is needed."""
    import shutil

    for name in sorted(os.listdir(folder)):
        if not name.startswith("_frames_"):
            continue
        source = os.path.join(folder, name)
        files = sorted(f for f in os.listdir(source) if f.endswith(".png"))
        scene = bpy.data.scenes.new("video_" + name)
        scene.render.fps = FPS
        scene.render.resolution_x = scene.render.resolution_y = 360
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
        shutil.rmtree(source)
        print("CAT video", scene.render.filepath)


if __name__ == "__main__":
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if arguments and arguments[0] == "--preview":
        preview(arguments[1] if len(arguments) > 1 else "preview")
    else:
        paths = [a for a in arguments if not a.startswith("--")]
        if not paths:
            raise SystemExit("Say where to save it: ... -P make_cat_blockout.py -- /path/to/cat_blockout.blend")
        build(paths[0], force="--force" in arguments)
