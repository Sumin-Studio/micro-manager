"""Puts the cat on a desk in a small, cosy, low-poly office, to watch his animations in a
place like the one he will live in. For looking only: the office is never exported.

Run it on the cat's file. It saves the office as its own .blend (the cat's file is not
changed) and, with --preview, draws every clip there:

    /Applications/Blender.app/Contents/MacOS/Blender -b cat_blockout.blend \
        -P make_office_scene.py -- office_test.blend --preview export/preview/office

The desk top is the floor he stands on (Z = 0), so his clips play as they are. He is
about one unit tall; the desk is drawn at the size of a real desk around a cat that
small. Flat colours, rounded shapes, warm light.
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_cat_blockout as cat  # noqa: E402
import make_look_check as look  # noqa: E402

COLLECTION = "Office"


def mat(name, colour, rough=0.8, glow=0.0):
    made = cat.material(name, colour, rough)
    if glow and made.node_tree:
        for node in made.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                node.inputs["Emission Color"].default_value = colour
                node.inputs["Emission Strength"].default_value = glow
    return made


def piece(name, shape, colour, location, size, bevel=0.0, rotation=(0, 0, 0), smooth=True, **kw):
    """One office object in the Office collection. `size` is its full width, depth, height."""
    collection = bpy.data.collections[COLLECTION]
    bm = bmesh.new()
    if shape == "box":
        bmesh.ops.create_cube(bm, size=1.0)
    elif shape == "cylinder":
        bmesh.ops.create_cone(bm, cap_ends=True, segments=kw.get("segments", 24), radius1=0.5,
                              radius2=0.5 * kw.get("taper", 1.0), depth=1.0)
    elif shape == "ball":
        bmesh.ops.create_uvsphere(bm, u_segments=kw.get("segments", 16), v_segments=kw.get("rings", 10), radius=0.5)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = smooth
    mesh.materials.append(colour if isinstance(colour, bpy.types.Material) else mat(name, colour))
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    obj.location = location
    obj.rotation_euler = rotation
    if bevel:
        mod = obj.modifiers.new("Round", "BEVEL")
        mod.width = bevel
        mod.segments = 3
        mod.limit_method = "ANGLE"
    return obj


def build_office():
    if COLLECTION in bpy.data.collections:
        raise SystemExit("This file already has an office.")
    bpy.context.scene.collection.children.link(bpy.data.collections.new(COLLECTION))

    wood = mat("desk_wood", (0.78, 0.55, 0.34, 1.0))
    dark = mat("dark", (0.13, 0.13, 0.15, 1.0))
    white = mat("off_white", (0.95, 0.93, 0.88, 1.0))
    floor_y = -5.0

    # The room: a warm floor and a soft green wall.
    piece("floor", "box", (0.66, 0.48, 0.34, 1.0), (0, 2, floor_y - 0.1), (30, 20, 0.2), smooth=False)
    piece("wall", "box", (0.74, 0.84, 0.72, 1.0), (0, 5.2, 2), (30, 0.3, 14.5), smooth=False)
    piece("skirting", "box", white, (0, 5.0, floor_y + 0.2), (30, 0.12, 0.4), smooth=False)

    # A window on the wall, with blue sky in it.
    piece("window_frame", "box", white, (-4.2, 5.0, 2.6), (3.2, 0.2, 2.6), bevel=0.05)
    piece("window_sky", "box", mat("sky", (0.55, 0.8, 0.98, 1.0), glow=0.35), (-4.2, 4.88, 2.6), (2.8, 0.1, 2.2), smooth=False)
    piece("window_bar_v", "box", white, (-4.2, 4.8, 2.6), (0.1, 0.1, 2.2), smooth=False)
    piece("window_bar_h", "box", white, (-4.2, 4.8, 2.6), (2.8, 0.1, 0.1), smooth=False)
    piece("cloud_1", "ball", (1, 1, 1, 1), (-4.8, 4.82, 3.0), (0.7, 0.05, 0.3))
    piece("cloud_2", "ball", (1, 1, 1, 1), (-4.45, 4.82, 3.08), (0.5, 0.05, 0.3))

    # A poster: a chart going up, as offices have.
    piece("poster", "box", (0.98, 0.82, 0.42, 1.0), (4.6, 5.0, 2.8), (1.8, 0.06, 2.3), smooth=False)
    for i, h in enumerate((0.5, 0.8, 1.1, 1.5)):
        piece("poster_bar_%d" % i, "box", (0.9, 0.35, 0.3, 1.0), (4.0 + i * 0.38, 4.95, 1.9 + h / 2), (0.24, 0.04, h), smooth=False)
    piece("clock_face", "cylinder", white, (0.6, 5.0, 4.4), (0.9, 0.9, 0.08), rotation=(math.pi / 2, 0, 0))
    piece("clock_rim", "cylinder", dark, (0.6, 5.03, 4.4), (1.0, 1.0, 0.06), rotation=(math.pi / 2, 0, 0))
    piece("clock_hand", "box", dark, (0.6, 4.94, 4.55), (0.05, 0.02, 0.32), smooth=False)

    # The desk. Its top is the floor he stands on.
    piece("desk_top", "box", wood, (0, 0.6, -0.15), (8.5, 4.2, 0.3), bevel=0.06)
    for x in (-3.9, 3.9):
        for y in (-1.2, 2.4):
            piece("desk_leg", "box", wood, (x, y, (floor_y - 0.3) / 2), (0.3, 0.3, -floor_y - 0.3), bevel=0.04)

    # A monitor and keyboard to one side, so he is never behind them.
    piece("monitor_stand", "box", dark, (2.3, 1.7, 0.5), (0.25, 0.2, 1.0), bevel=0.03)
    piece("monitor_foot", "box", dark, (2.3, 1.7, 0.04), (1.0, 0.7, 0.08), bevel=0.03)
    piece("monitor", "box", dark, (2.3, 1.6, 1.75), (3.0, 0.18, 1.9), bevel=0.08)
    piece("monitor_screen", "box", mat("screen", (0.45, 0.7, 0.95, 1.0), glow=0.45), (2.3, 1.5, 1.78), (2.7, 0.05, 1.6), smooth=False)
    piece("screen_window", "box", mat("screen_window", (0.96, 0.96, 0.98, 1.0), glow=0.3), (2.0, 1.47, 1.85), (1.6, 0.03, 1.0), smooth=False)
    piece("screen_bar", "box", mat("screen_bar", (0.85, 0.3, 0.35, 1.0), glow=0.3), (2.0, 1.46, 2.3), (1.6, 0.03, 0.12), smooth=False)
    piece("keyboard", "box", white, (2.4, -0.6, 0.06), (2.2, 0.75, 0.12), bevel=0.04)
    piece("mouse", "ball", white, (3.9, -0.5, 0.06), (0.28, 0.4, 0.16))

    # A mug, a stack of papers, and a plant on the other side.
    piece("mug", "cylinder", (0.9, 0.36, 0.3, 1.0), (-2.0, 0.4, 0.3), (0.5, 0.5, 0.6), bevel=0.03)
    piece("mug_handle", "cylinder", (0.9, 0.36, 0.3, 1.0), (-1.72, 0.4, 0.3), (0.3, 0.3, 0.08), rotation=(math.pi / 2, 0, 0))
    for i in range(4):
        piece("paper_%d" % i, "box", white, (-1.4 + i * 0.02, 1.6, 0.03 + i * 0.05), (1.1, 1.4, 0.04),
              rotation=(0, 0, 0.05 * (i % 2) - 0.03), smooth=False)
    piece("pot", "cylinder", (0.82, 0.45, 0.3, 1.0), (-3.3, 1.4, 0.4), (0.9, 0.9, 0.8), taper=0.8, bevel=0.03)
    for i, (x, y, z, s) in enumerate(((-3.3, 1.4, 1.2, 0.9), (-3.6, 1.3, 1.7, 0.7), (-3.0, 1.5, 1.8, 0.75), (-3.3, 1.4, 2.2, 0.6))):
        piece("leaf_%d" % i, "ball", (0.38, 0.66, 0.36, 1.0), (x, y, z), (s, s, s * 1.1))

    # His chair, behind the desk, its back showing over it.
    piece("chair_back", "box", (0.3, 0.42, 0.62, 1.0), (-1.0, 3.6, 0.9), (2.6, 0.35, 2.4), bevel=0.25)


def build_stage():
    """Warm light from the window side, a softer fill, and a camera at desk height."""
    scene = bpy.context.scene
    for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            scene.render.engine = engine
            break
        except TypeError:
            continue
    if hasattr(scene, "eevee"):
        scene.eevee.taa_render_samples = 24
        if hasattr(scene.eevee, "use_shadows"):
            scene.eevee.use_shadows = True
    # Standard keeps the flat colours as they are picked.
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    if scene.world is None:
        scene.world = bpy.data.worlds.new("World")
    world = scene.world
    world.use_nodes = True
    background = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    background.inputs["Color"].default_value = (0.95, 0.88, 0.78, 1.0)
    background.inputs["Strength"].default_value = 0.4

    def light(name, kind, energy, colour, location, aim=(0, 0, 0.6), size=1.0):
        data = bpy.data.lights.new(name, kind)
        data.energy = energy
        data.color = colour
        if kind == "AREA":
            data.size = size
        if kind == "SUN":
            data.angle = math.radians(8)
        obj = bpy.data.objects.new(name, data)
        bpy.data.collections[COLLECTION].objects.link(obj)
        obj.location = location
        obj.rotation_euler = (Vector(aim) - Vector(location)).to_track_quat("-Z", "Y").to_euler()
        return obj

    light("sun", "SUN", 1.6, (1.0, 0.9, 0.75), (-6, -3, 8))
    light("key", "AREA", 160, (1.0, 0.92, 0.82), (-2.5, -4, 3.5), size=4)
    light("fill", "AREA", 60, (0.85, 0.9, 1.0), (4, -4, 2), size=5)

    camera_data = bpy.data.cameras.new("OfficeCam")
    camera_data.lens = 50
    camera = bpy.data.objects.new("OfficeCam", camera_data)
    bpy.data.collections[COLLECTION].objects.link(camera)
    camera.location = (0.1, -4.4, 1.05)
    camera.rotation_euler = (Vector((0.2, 0, 0.62)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera
    scene.render.resolution_x, scene.render.resolution_y = 800, 600
    scene.render.resolution_percentage = 100
    return camera


def main():
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    paths = [a for a in arguments if not a.startswith("--")]
    if not paths:
        raise SystemExit("Say where to save the office: ... -P make_office_scene.py -- office_test.blend")
    out_path = os.path.abspath(paths[0])
    build_office()
    camera = build_stage()
    rig = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
    # The real cat is drawn as the app draws him, not by the office's lights: his flat
    # colours, with the two-tone light from the top left of the screen (here, of the office
    # camera) when cat.tuning.json turns it on.
    flat = [mat for mat in bpy.data.materials if mat.get("flat_look")]
    for mat in flat:
        look.toon(mat)
    look.light(flat, camera, look.read_tuning())
    rig.hide_render = True
    rig.hide_viewport = False
    bpy.ops.wm.save_as_mainfile(filepath=out_path, copy=True)
    print("OFFICE saved", out_path)
    if "--preview" in arguments:
        folder = arguments[arguments.index("--preview") + 1]
        text = cat.add_label(camera, size=0.028, at=(-0.34, 0.235, -1.0), colour=(0.12, 0.12, 0.14, 1.0))
        cat.render_clips(os.path.abspath(folder), text)


if __name__ == "__main__":
    main()
