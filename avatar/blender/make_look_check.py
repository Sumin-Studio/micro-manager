"""Draws the real cat the way the app shows him (his own flat colours, and the two-tone
light if cat.tuning.json turns it on), front on, in a T-pose and in his idle pose, beside
Simon's picture, to check the look. Beside it (`<name>_faces.png`), his face in each
expression, close up. And in the same folder, the lighting check: `light_check.png`, a few
poses with no light (top) and with the light (below), and `light_walk.gif`, him walking
and turning under it, the light staying put.

    /Applications/Blender.app/Contents/MacOS/Blender -b cat_real.blend -P make_look_check.py -- \
        export/preview/real/look_check.png --reference "/Users/weng/Downloads/Front-facing T-pose suit cat.png"

Without --reference the picture is left out. The file is not changed.
"""

import json
import math
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import flat_texture as ft  # noqa: E402
import make_cat_blockout as cat  # noqa: E402
import make_preview_gifs as gifs  # noqa: E402

TUNING = os.path.join(os.path.dirname(os.path.abspath(__file__)), "export", "cat.tuning.json")

SIZE = 1000
BACKDROP = "235F40"         # the green of Simon's picture
ARMS_DOWN = math.radians(58)  # as make_cat_real.py brought them down from the T
# The expressions, as (clip, frame): resting, notice's gasp, scold (eyes narrowed, then the
# mouth open on a tap), present's squint, and a blink.
FACES = [("idle", 1), ("notice", 8), ("scold", 5), ("scold", 13), ("present", 20), ("blink", 3)]
# The lighting check: (clip, frame, turn in degrees), turned as the app turns him to walk.
LIGHT_POSES = [("idle", 1, 0), ("walk", 6, 52), ("walk", 18, -52), ("scold", 13, 0), ("close", 12, 0)]


def linear(code):
    c = [int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c]


def read_tuning(path=TUNING):
    """The light settings from the tuning file, with the app's own values for any left out."""
    tuning = {"toon": False, "lightAcross": 28.65, "lightDown": 34.38,
              "toonShadow": "DCCCC0", "toonEdge": 0.0, "toonSoft": 0.04}
    try:
        with open(path) as f:
            tuning.update(json.load(f))
    except OSError:
        pass
    return tuning


def toon(mat):
    """The app's two-tone light (AvatarKit's Toon.swift) as nodes: the base colour as it is
    where the surface faces the light, times the shadow colour where it turns away, a
    smooth step between. `light` aims it and sets it, for each camera. Until then it is
    plain base colour, with no light at all. make_office_scene.py uses this too."""
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
    out = next((n for n in nodes if n.type == "OUTPUT_MATERIAL"), None)
    if bsdf is None or out is None or "toonLight" in nodes:
        return
    facing = nodes.new("ShaderNodeNewGeometry")
    toward = nodes.new("ShaderNodeCombineXYZ")
    toward.name = "toonLight"
    dot = nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    links.new(facing.outputs["Normal"], dot.inputs[0])
    links.new(toward.outputs[0], dot.inputs[1])
    step = nodes.new("ShaderNodeMapRange")
    step.name = "toonStep"
    step.interpolation_type = "SMOOTHSTEP"
    step.clamp = True
    links.new(dot.outputs["Value"], step.inputs["Value"])
    # shadow + (1 - shadow) * lit: plain vector maths, so no socket is taken for another.
    tint = nodes.new("ShaderNodeVectorMath")
    tint.name = "toonTint"
    tint.operation = "MULTIPLY_ADD"
    links.new(step.outputs["Result"], tint.inputs[1])
    tint.inputs[0].default_value = (0, 0, 0)
    tint.inputs[2].default_value = (1, 1, 1)
    times = nodes.new("ShaderNodeVectorMath")
    times.operation = "MULTIPLY"
    base = bsdf.inputs["Base Color"]
    if base.links:
        links.new(base.links[0].from_socket, times.inputs[0])
    else:
        times.inputs[0].default_value = base.default_value[:3]
    links.new(tint.outputs[0], times.inputs[1])
    glow = nodes.new("ShaderNodeEmission")
    links.new(times.outputs[0], glow.inputs["Color"])
    links.new(glow.outputs["Emission"], out.inputs["Surface"])


def light(materials, camera, tuning, on=None):
    """Aims the two-tone light for this camera: from lightAcross and lightDown as seen from
    it, as the app has it from the screen. `on` False (or the tuning's toon off) is no light."""
    on = tuning["toon"] if on is None else on
    across, down = math.radians(tuning["lightAcross"]), math.radians(tuning["lightDown"])
    seen = Vector((math.sin(across), math.cos(across) * math.sin(down), math.cos(across) * math.cos(down)))
    toward = (camera.matrix_world.to_3x3() @ seen).normalized()
    shadow = linear(tuning["toonShadow"].lstrip("#")) if on else [1.0, 1.0, 1.0]
    for mat in materials:
        nodes = mat.node_tree.nodes if mat.node_tree else {}
        if "toonLight" not in nodes:
            continue
        for i in range(3):
            nodes["toonLight"].inputs[i].default_value = toward[i]
        nodes["toonStep"].inputs["From Min"].default_value = tuning["toonEdge"] - tuning["toonSoft"]
        nodes["toonStep"].inputs["From Max"].default_value = tuning["toonEdge"] + tuning["toonSoft"]
        nodes["toonTint"].inputs[0].default_value = [1 - c for c in shadow]
        nodes["toonTint"].inputs[2].default_value = shadow


def stage(scene):
    for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            scene.render.engine = engine
            break
        except TypeError:
            continue
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0
    scene.view_settings.gamma = 1
    scene.render.film_transparent = False
    scene.render.resolution_x = scene.render.resolution_y = SIZE
    scene.render.resolution_percentage = 100
    scene.world = scene.world or bpy.data.worlds.new("World")
    scene.world.use_nodes = True
    background = next(n for n in scene.world.node_tree.nodes if n.type == "BACKGROUND")
    background.inputs["Color"].default_value = linear(BACKDROP) + [1.0]
    background.inputs["Strength"].default_value = 1.0
    data = bpy.data.cameras.new("LookCamera")
    data.type = "ORTHO"
    # Simon's picture: his ear tips about 9% from the top, his feet about 11% from the bottom.
    data.ortho_scale = 0.98 / 0.80
    camera = bpy.data.objects.new("LookCamera", data)
    scene.collection.objects.link(camera)
    camera.location = (0, -5, 0.49)
    camera.rotation_euler = (math.radians(90), 0, 0)
    scene.camera = camera


def shot(scene, path):
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(path)
    w, h = image.size
    px = np.array(image.pixels[:], dtype=np.float32).reshape(h, w, 4)[:, :, :3]
    bpy.data.images.remove(image)
    return px


def t_pose(rig):
    rig.animation_data.action = None
    cat.rest(rig)
    for bone in rig.pose.bones:
        bone.rotation_mode = "QUATERNION"
    for side, sign in (("LeftArm", -1), ("RightArm", 1)):
        bone = rig.pose.bones[side]
        m = bone.bone.matrix_local.to_3x3()
        bone.rotation_quaternion = (m.inverted() @ Matrix.Rotation(sign * ARMS_DOWN, 3, "Y") @ m).to_quaternion()


def sheet_of(pictures):
    gap = np.ones((pictures[0].shape[0], 12, 3), np.float32) * 0.1
    sheet = pictures[0]
    for p in pictures[1:]:
        sheet = np.concatenate([sheet, gap, p], 1)
    return sheet


def save(sheet, out):
    h, w = sheet.shape[:2]
    image = bpy.data.images.new(os.path.basename(out), w, h, alpha=False)
    image.pixels.foreach_set(np.concatenate([sheet, np.ones((h, w, 1), np.float32)], -1).ravel())
    image.filepath_raw = out
    image.file_format = "PNG"
    image.save()


def faces(scene, rig, work):
    """His face close up in each of FACES, each clip from rest as the app plays it."""
    camera = scene.camera
    camera.data.ortho_scale = 0.62
    scene.render.resolution_x = scene.render.resolution_y = SIZE // 2
    head = rig.pose.bones["Head"]
    pictures = []
    for name, frame in FACES:
        cat.rest(rig)
        rig.animation_data.action = bpy.data.actions[name]
        scene.frame_set(frame)
        at = rig.matrix_world @ head.head
        camera.location = (at.x, -5, at.z + 0.2)
        pictures.append(shot(scene, os.path.join(work, "%s_%d.png" % (name, frame))))
    return pictures


def turned(scene, rig, name, frame, turn):
    cat.rest(rig)
    rig.animation_data.action = bpy.data.actions[name]
    rig.rotation_mode = "XYZ"
    rig.rotation_euler = (0, 0, math.radians(turn))
    scene.frame_set(frame)


def light_check(scene, rig, materials, tuning, folder, work):
    """light_check.png: LIGHT_POSES with no light (top) and with the light (below).
    light_walk.gif: him walking and turning from side to side, no light and the light."""
    camera = scene.camera
    camera.data.ortho_scale = 0.98 / 0.80
    camera.location = (0, -5, 0.49)
    size = 500
    scene.render.resolution_x = scene.render.resolution_y = size
    rows = []
    for on in (False, True):
        light(materials, camera, tuning, on)
        row = []
        for name, frame, turn in LIGHT_POSES:
            turned(scene, rig, name, frame, turn)
            row.append(shot(scene, os.path.join(work, "light.png")))
        rows.append(sheet_of(row))
    gap = np.ones((12, rows[0].shape[1], 3), np.float32) * 0.1
    out = os.path.join(folder, "light_check.png")
    save(np.concatenate([rows[1], gap, rows[0]], 0), out)
    print("LOOK saved", out, "(top: no light, below: the light)")

    scene.render.resolution_x = scene.render.resolution_y = 320
    frames = []
    for i in range(0, 48, 2):
        turn = 52 * math.cos(math.pi * i / 24)
        pair = []
        for on in (False, True):
            light(materials, camera, tuning, on)
            turned(scene, rig, "walk", 1 + i % 24, turn)
            pair.append(shot(scene, os.path.join(work, "walk.png")))
        frames.append(gifs.bins(sheet_of(pair)[::-1]))
    out = os.path.join(folder, "light_walk.gif")
    gifs.write_gif(out, frames, round(100 / 12))
    print("LOOK saved", out, len(frames), "frames (left: no light, right: the light)")
    rig.rotation_euler = (0, 0, 0)
    light(materials, camera, tuning)


def main():
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = os.path.abspath(arguments[0])
    reference = arguments[arguments.index("--reference") + 1] if "--reference" in arguments else None
    tuning = read_tuning(arguments[arguments.index("--tuning") + 1] if "--tuning" in arguments else TUNING)
    scene = bpy.context.scene
    stage(scene)
    rig = next(o for o in scene.objects if o.type == "ARMATURE")
    materials = {m for o in scene.objects if o.type == "MESH" for m in o.data.materials if m}
    for mat in materials:
        toon(mat)
    light(materials, scene.camera, tuning)
    work = tempfile.mkdtemp()
    t_pose(rig)
    scene.frame_set(1)
    pictures = [shot(scene, os.path.join(work, "t.png"))]
    cat.rest(rig)
    rig.animation_data.action = bpy.data.actions["idle"]
    scene.frame_set(1)
    pictures.append(shot(scene, os.path.join(work, "idle.png")))
    if reference:
        image = bpy.data.images.load(reference)
        w, h = image.size
        px = np.array(image.pixels[:], dtype=np.float32).reshape(h, w, 4)[:, :, :3]
        pictures.insert(0, ft.resize(px, SIZE))
    save(sheet_of(pictures), out)
    print("LOOK saved", out, "(%s)" % ", ".join((["Simon's picture"] if reference else []) + ["T-pose", "idle"]))
    out_faces = os.path.splitext(out)[0] + "_faces.png"
    save(sheet_of(faces(scene, rig, work)), out_faces)
    print("LOOK saved", out_faces, "(%s)" % ", ".join("%s %d" % f for f in FACES))
    light_check(scene, rig, materials, tuning, os.path.dirname(out), work)


if __name__ == "__main__":
    main()
