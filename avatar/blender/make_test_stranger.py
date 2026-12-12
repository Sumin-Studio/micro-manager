"""Builds a throwaway model the way somebody else would have made it, to test borrowing.

It is a small person standing with its arms straight out. Its bones have the names a
Mixamo download has ("mixamorig:LeftUpLeg"), not ours, some of them are rolled so that
their own axes point another way, and it has no animation and no clip list. The app has
to work out which bone is which and play the built-in clips on it (AvatarKit's Borrow).

Run it without opening Blender. It writes the .usdz straight out, with nothing next to it:

    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        -P make_test_stranger.py -- /path/to/stranger.usdz
"""

import math
import os
import shutil
import sys
import tempfile

import bmesh
import bpy
from mathutils import Vector
from pxr import UsdUtils

P = "mixamorig:"

# It faces Blender's front view (it looks along -Y) and stands on the floor. Its left is +X.
# name: (head, tail, parent, roll in degrees)
SPINE = {
    "Hips": ((0, 0, 0.95), (0, 0, 1.05), None, 0),
    "Spine": ((0, 0, 1.05), (0, 0, 1.18), "Hips", 0),
    "Spine1": ((0, 0, 1.18), (0, 0, 1.30), "Spine", 0),
    "Spine2": ((0, 0, 1.30), (0, 0, 1.42), "Spine1", 0),
    "Neck": ((0, 0, 1.42), (0, 0, 1.52), "Spine2", 0),
    "Head": ((0, 0, 1.52), (0, 0, 1.75), "Neck", 35),
    "HeadTop_End": ((0, 0, 1.75), (0, 0, 1.80), "Head", 0),
}
LEFT = {
    "Eye": ((0.04, -0.10, 1.64), (0.04, -0.14, 1.64), "Head", 0),
    "Shoulder": ((0.03, 0, 1.40), (0.16, 0, 1.40), "Spine2", 0),
    "Arm": ((0.16, 0, 1.40), (0.42, 0, 1.40), "LeftShoulder", 90),
    "ForeArm": ((0.42, 0, 1.40), (0.68, 0, 1.40), "LeftArm", 90),
    "Hand": ((0.68, 0, 1.40), (0.78, 0, 1.40), "LeftForeArm", 90),
    "UpLeg": ((0.09, 0, 0.95), (0.09, 0, 0.52), "Hips", 20),
    "Leg": ((0.09, 0, 0.52), (0.09, 0, 0.10), "LeftUpLeg", 20),
    "Foot": ((0.09, 0, 0.10), (0.09, -0.14, 0.02), "LeftLeg", 0),
    "ToeBase": ((0.09, -0.14, 0.02), (0.09, -0.22, 0.02), "LeftFoot", 0),
}

SKIN = (0.35, 0.55, 0.85, 1.0)
DARK = (0.02, 0.02, 0.03, 1.0)


def bones():
    """Every bone, with the right side made from the left."""
    made = dict(SPINE)
    for name, (head, tail, parent, roll) in LEFT.items():
        made["Left" + name] = (head, tail, parent, roll)
        other = parent.replace("Left", "Right")
        made["Right" + name] = ((-head[0], head[1], head[2]), (-tail[0], tail[1], tail[2]), other, -roll)
    return made


def material(name, colour):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = colour
    if mat.node_tree is None:
        mat.use_nodes = True
    if mat.node_tree:
        for node in mat.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                node.inputs["Base Color"].default_value = colour
                node.inputs["Roughness"].default_value = 0.5
    return mat


def build_mesh(all_bones):
    """One mesh: a lump round every bone, owned by that bone alone."""
    bm = bmesh.new()
    owner = {}
    for name, (head, tail, _parent, _roll) in all_bones.items():
        if name.endswith("_End") or name.endswith("ToeBase"):
            continue
        head, tail = Vector(head), Vector(tail)
        middle, reach = (head + tail) / 2, (tail - head)
        eye = name.endswith("Eye")
        thick = 0.03 if eye else 0.13 if name == "Head" else 0.11 if "Spine" in name or name == "Hips" else 0.05
        size = Vector((max(abs(reach.x) / 2, thick), max(abs(reach.y) / 2, thick), max(abs(reach.z) / 2, thick)))
        made = bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=1.0)
        faces = set()
        for v in made["verts"]:
            v.co = Vector((v.co.x * size.x, v.co.y * size.y, v.co.z * size.z)) + middle
            owner[v] = name
            faces.update(v.link_faces)
        for f in faces:
            f.material_index = 1 if eye else 0
            f.smooth = True
    bm.verts.index_update()
    by_index = {v.index: name for v, name in owner.items()}
    mesh = bpy.data.meshes.new("Body")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(material("skin", SKIN))
    mesh.materials.append(material("dark", DARK))
    obj = bpy.data.objects.new("Body", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj, by_index


def build_rig(all_bones):
    data = bpy.data.armatures.new("Armature")
    rig = bpy.data.objects.new("Armature", data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}
    for name, (head, tail, parent, roll) in all_bones.items():
        bone = data.edit_bones.new(P + name)
        bone.head, bone.tail = head, tail
        bone.roll = math.radians(roll)
        if parent:
            bone.parent = made[parent]
        made[name] = bone
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def skin(obj, rig, owner, all_bones):
    groups = {name: obj.vertex_groups.new(name=P + name) for name in all_bones}
    for index, name in owner.items():
        groups[name].add([index], 1.0, "REPLACE")
    obj.parent = rig
    modifier = obj.modifiers.new("Armature", "ARMATURE")
    modifier.object = rig


def main(out_path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    all_bones = bones()
    obj, owner = build_mesh(all_bones)
    rig = build_rig(all_bones)
    skin(obj, rig, owner, all_bones)

    work = tempfile.mkdtemp(prefix="micromanager-stranger-")
    draft = os.path.join(work, "stranger.usdc")
    try:
        bpy.ops.wm.usd_export(
            filepath=draft,
            check_existing=False,
            selected_objects_only=False,
            export_animation=False,
            export_armatures=True,
            only_deform_bones=False,
            export_meshes=True,
            export_materials=True,
            generate_preview_surface=True,
            export_lights=False,
            export_cameras=False,
            evaluation_mode="RENDER",
            root_prim_path="/root",
            convert_orientation=True,
            export_global_forward_selection="NEGATIVE_Z",
            export_global_up_selection="Y",
        )
        if os.path.exists(out_path):
            os.remove(out_path)
        if not UsdUtils.CreateNewUsdzPackage(draft, out_path):
            raise RuntimeError("Could not pack " + out_path)
    finally:
        shutil.rmtree(work, ignore_errors=True)
    print("STRANGER saved", out_path, "bones:", len(all_bones))


if __name__ == "__main__":
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not arguments:
        raise SystemExit("Say where to save it: ... -P make_test_stranger.py -- /path/to/stranger.usdz")
    main(arguments[0])
