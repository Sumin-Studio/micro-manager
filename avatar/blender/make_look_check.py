"""Draws the real cat the way the app shows him (no light on him, only his own colours),
front on, in a T-pose and in his idle pose, beside Simon's picture, to check the look.
Beside it (`<name>_faces.png`), his face in each expression, close up.

    /Applications/Blender.app/Contents/MacOS/Blender -b cat_real.blend -P make_look_check.py -- \
        export/preview/real/look_check.png --reference "/Users/weng/Downloads/Front-facing T-pose suit cat.png"

Without --reference the picture is left out. The file is not changed.
"""

import math
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import flat_texture as ft  # noqa: E402
import make_cat_blockout as cat  # noqa: E402

SIZE = 1000
BACKDROP = "235F40"         # the green of Simon's picture
ARMS_DOWN = math.radians(58)  # as make_cat_real.py brought them down from the T
# The expressions, as (clip, frame): resting, notice's gasp, scold (eyes narrowed, then the
# mouth open on a tap), present's squint, and a blink.
FACES = [("idle", 1), ("notice", 8), ("scold", 5), ("scold", 13), ("present", 20), ("blink", 3)]


def linear(code):
    c = [int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c]


def unlit(mat):
    """The material shows its base colour as it is, whatever the light: as in the app.
    make_office_scene.py uses this too, on the materials marked "unlit"."""
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
    out = next((n for n in nodes if n.type == "OUTPUT_MATERIAL"), None)
    if bsdf is None or out is None:
        return
    glow = nodes.new("ShaderNodeEmission")
    base = bsdf.inputs["Base Color"]
    if base.links:
        links.new(base.links[0].from_socket, glow.inputs["Color"])
    else:
        glow.inputs["Color"].default_value = base.default_value
    links.new(glow.outputs["Emission"], out.inputs["Surface"])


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


def main():
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = os.path.abspath(arguments[0])
    reference = arguments[arguments.index("--reference") + 1] if "--reference" in arguments else None
    scene = bpy.context.scene
    stage(scene)
    rig = next(o for o in scene.objects if o.type == "ARMATURE")
    for obj in scene.objects:
        if obj.type == "MESH":
            for mat in obj.data.materials:
                if mat:
                    unlit(mat)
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


if __name__ == "__main__":
    main()
