"""Builds a throwaway rigged blob, to prove the way from Blender into Micro Manager.

It is not the octopus. It is the smallest thing that has everything a character needs:
one skinned mesh, a few bones, two eye bones, a shape key, something stuck on a bone,
and a handful of named animations. Open the .blend it makes to see how each part is set up.

Run it without opening Blender:

    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        -P make_test_blob.py -- /path/to/blob.blend

Then export it with export_avatar.py, the same script the real octopus uses.
"""

import math
import sys

import bmesh
import bpy
from mathutils import Vector

FPS = 24

# The character faces Blender's front view (he looks along -Y), stands on the floor
# (Z = 0) and is one unit tall. His left is +X.
BONES = {
    # name: (head, tail, parent, connected)
    "root": ((0, 0, 0.0), (0, 0, 0.2), None, False),
    "body": ((0, 0, 0.2), (0, 0, 0.55), "root", True),
    "head": ((0, 0, 0.55), (0, 0, 1.0), "body", True),
    "armL": ((0.36, 0, 0.42), (0.68, 0, 0.42), "body", False),
    "armR": ((-0.36, 0, 0.42), (-0.68, 0, 0.42), "body", False),
    "eyeL": ((0.15, -0.34, 0.68), (0.15, -0.46, 0.68), "head", False),
    "eyeR": ((-0.15, -0.34, 0.68), (-0.15, -0.46, 0.68), "head", False),
}

AMBER = (0.96, 0.62, 0.11, 1.0)
DARK = (0.02, 0.02, 0.03, 1.0)
WHITE = (0.9, 0.9, 0.9, 1.0)


def material(name, colour):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = colour
    if mat.node_tree is None:
        mat.use_nodes = True  # older Blender: a new material has no nodes until asked
    if mat.node_tree:
        for node in mat.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                node.inputs["Base Color"].default_value = colour
                node.inputs["Roughness"].default_value = 0.5
    return mat


def build_mesh():
    """One mesh: a body, two arms and two eyes. Returns the object and which bone owns each vertex."""
    bm = bmesh.new()
    owner = {}  # vertex index -> part name

    def blob(part, centre, size, slot, segments=24, rings=14):
        made = bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=1.0)
        faces = set()
        for v in made["verts"]:
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(centre)
            owner[v] = part
            faces.update(v.link_faces)
        for f in faces:
            f.material_index = slot
            f.smooth = True

    blob("body", (0, 0, 0.5), (0.42, 0.40, 0.5), 0)
    blob("armL", (0.52, 0, 0.42), (0.18, 0.09, 0.09), 0, 16, 10)
    blob("armR", (-0.52, 0, 0.42), (0.18, 0.09, 0.09), 0, 16, 10)
    blob("eyeL", (0.15, -0.36, 0.68), (0.075, 0.05, 0.085), 1, 16, 10)
    blob("eyeR", (-0.15, -0.36, 0.68), (0.075, 0.05, 0.085), 1, 16, 10)
    # A white glint on each eye, moved by the eye bone, so a turned eye can be seen.
    glints = {}
    for name, x in (("eyeL", 0.15), ("eyeR", -0.15)):
        before = set(owner)
        blob(name, (x, -0.405, 0.69), (0.028, 0.02, 0.028), 2, 10, 6)
        glints[name] = set(owner) - before

    bm.verts.index_update()
    by_index = {v.index: part for v, part in owner.items()}
    heights = {v.index: v.co.z for v in bm.verts}

    mesh = bpy.data.meshes.new("blob")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(material("amber", AMBER))
    mesh.materials.append(material("dark", DARK))
    mesh.materials.append(material("glint", WHITE))

    obj = bpy.data.objects.new("blob", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj, by_index, heights


def build_rig():
    data = bpy.data.armatures.new("rig")
    rig = bpy.data.objects.new("rig", data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}
    for name, (head, tail, parent, connected) in BONES.items():
        bone = data.edit_bones.new(name)
        bone.head, bone.tail = head, tail
        if parent:
            bone.parent = made[parent]
            bone.use_connect = connected
        made[name] = bone
    bpy.ops.object.mode_set(mode="OBJECT")
    for bone in rig.pose.bones:
        bone.rotation_mode = "XYZ"
    return rig


def skin(obj, rig, owner, heights):
    """Give every vertex to its bone. The body is shared between `body` and `head` by height."""
    groups = {name: obj.vertex_groups.new(name=name) for name in BONES}
    for index, part in owner.items():
        if part == "body":
            t = min(max((heights[index] - 0.35) / 0.4, 0.0), 1.0)
            upper = t * t * (3 - 2 * t)
            if upper < 1:
                groups["body"].add([index], 1 - upper, "REPLACE")
            if upper > 0:
                groups["head"].add([index], upper, "REPLACE")
        else:
            groups[part].add([index], 1.0, "REPLACE")
    obj.parent = rig
    modifier = obj.modifiers.new("Armature", "ARMATURE")
    modifier.object = rig


def add_shape_key(obj):
    """A shape key, to learn whether face shapes survive the trip. It puffs the cheeks out."""
    obj.shape_key_add(name="Basis", from_mix=False)
    puff = obj.shape_key_add(name="puff", from_mix=False)
    for i, point in enumerate(puff.data):
        co = point.co
        if 0.3 < co.z < 0.65 and abs(co.x) < 0.45 and abs(co.y) < 0.42:
            swell = 1.0 + 0.35 * math.sin((co.z - 0.3) / 0.35 * math.pi)
            point.co = Vector((co.x * swell, co.y * swell, co.z))
    return obj.data.shape_keys


def add_hat(rig):
    """A separate object stuck on the head bone, the way an accessory or a rigid eye might be."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=0.16, radius2=0.0, depth=0.22)
    mesh = bpy.data.meshes.new("hat")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(material("white", WHITE))
    hat = bpy.data.objects.new("hat", mesh)
    bpy.context.scene.collection.objects.link(hat)
    hat.parent = rig
    hat.parent_type = "BONE"
    hat.parent_bone = "head"
    # A bone-parented object sits at the bone's tail. The head bone ends at the top of the body.
    hat.location = (0, 0.1, 0)
    hat.rotation_euler = (math.radians(-90), 0, 0)
    return hat


def rest(rig):
    for bone in rig.pose.bones:
        bone.location = (0, 0, 0)
        bone.rotation_euler = (0, 0, 0)
        bone.scale = (1, 1, 1)


def action(rig, name, keys, shape_keys=None, shape_frames=None):
    """`keys` is {frame: {bone: {"location"|"rotation_euler"|"scale": (x, y, z)}}}."""
    rest(rig)
    made = bpy.data.actions.new(name)
    made.use_fake_user = True  # or Blender throws the action away when the file is saved
    rig.animation_data_create()
    rig.animation_data.action = made
    for frame in sorted(keys):
        for bone_name, channels in keys[frame].items():
            bone = rig.pose.bones[bone_name]
            for path, value in channels.items():
                setattr(bone, path, value)
                bone.keyframe_insert(path, frame=frame)
    if shape_keys and shape_frames:
        # The same action carries the shape key's animation, in a slot of its own.
        shape_keys.animation_data_create()
        shape_keys.animation_data.action = made
        for frame, value in shape_frames.items():
            shape_keys.key_blocks["puff"].value = value
            shape_keys.key_blocks["puff"].keyframe_insert("value", frame=frame)
        shape_keys.key_blocks["puff"].value = 0
        shape_keys.animation_data.action = None
    rig.animation_data.action = None
    rest(rig)
    return made


def build_actions(rig, shape_keys):
    Z = (0, 0, 0)
    ONE = (1, 1, 1)

    # idle, 2 seconds: he breathes and sways. First and last frame are the same, so it loops.
    action(rig, "idle", {
        1: {"body": {"scale": ONE}, "head": {"rotation_euler": Z}},
        13: {"head": {"rotation_euler": (0, 0, 0.06)}},
        25: {"body": {"scale": (0.97, 1.06, 0.97)}, "head": {"rotation_euler": Z}},
        37: {"head": {"rotation_euler": (0, 0, -0.06)}},
        49: {"body": {"scale": ONE}, "head": {"rotation_euler": Z}},
    })

    # walk, 1 second: two steps, arms swinging against each other.
    swing = 0.7
    action(rig, "walk", {
        1: {"root": {"location": Z, "rotation_euler": Z}, "armL": {"rotation_euler": (swing, 0, 0)}, "armR": {"rotation_euler": (-swing, 0, 0)}},
        7: {"root": {"location": (0, 0.09, 0), "rotation_euler": (0, 0, 0.08)}},
        13: {"root": {"location": Z, "rotation_euler": Z}, "armL": {"rotation_euler": (-swing, 0, 0)}, "armR": {"rotation_euler": (swing, 0, 0)}},
        19: {"root": {"location": (0, 0.09, 0), "rotation_euler": (0, 0, -0.08)}},
        25: {"root": {"location": Z, "rotation_euler": Z}, "armL": {"rotation_euler": (swing, 0, 0)}, "armR": {"rotation_euler": (-swing, 0, 0)}},
    })

    # scold: arms up, head shaking "no".
    up = 1.1
    action(rig, "scold", {
        1: {"head": {"rotation_euler": Z}, "armL": {"rotation_euler": (0, 0, up)}, "armR": {"rotation_euler": (0, 0, -up)}},
        5: {"head": {"rotation_euler": (0, 0.5, 0)}},
        9: {"head": {"rotation_euler": (0, -0.5, 0)}},
        13: {"head": {"rotation_euler": (0, 0.5, 0)}},
        17: {"head": {"rotation_euler": Z}, "armL": {"rotation_euler": (0, 0, up)}, "armR": {"rotation_euler": (0, 0, -up)}},
    })

    # celebrate: a hop with the cheeks puffed out. The puff is the shape key.
    action(rig, "celebrate", {
        1: {"root": {"location": Z}, "body": {"scale": ONE}},
        5: {"body": {"scale": (1.1, 0.85, 1.1)}},
        13: {"root": {"location": (0, 0.3, 0)}, "body": {"scale": (0.94, 1.1, 0.94)}},
        25: {"root": {"location": Z}, "body": {"scale": ONE}},
    }, shape_keys, {1: 0.0, 13: 1.0, 25: 0.0})

    # blink, a one-shot: only the eye bones are keyed.
    shut = (1, 1, 0.08)
    action(rig, "blink", {
        1: {"eyeL": {"scale": ONE}, "eyeR": {"scale": ONE}},
        4: {"eyeL": {"scale": shut}, "eyeR": {"scale": shut}},
        7: {"eyeL": {"scale": ONE}, "eyeR": {"scale": ONE}},
    })

    # A name starting with "_" is left out of the export: work in progress, or a pose library.
    action(rig, "_scratch", {
        1: {"head": {"rotation_euler": (0.3, 0, 0)}},
        10: {"head": {"rotation_euler": Z}},
    })


def main(out_path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS

    obj, owner, heights = build_mesh()
    rig = build_rig()
    skin(obj, rig, owner, heights)
    shape_keys = add_shape_key(obj)
    add_hat(rig)
    build_actions(rig, shape_keys)

    scene.frame_start, scene.frame_end = 1, 49
    scene.frame_set(1)
    bpy.ops.wm.save_as_mainfile(filepath=out_path)
    print("BLOB saved", out_path, "actions:", sorted(a.name for a in bpy.data.actions))


if __name__ == "__main__":
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not arguments:
        raise SystemExit("Say where to save it: ... -P make_test_blob.py -- /path/to/blob.blend")
    main(arguments[0])
