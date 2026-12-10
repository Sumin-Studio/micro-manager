"""Exports the open .blend as one GLB with every clip as its own named animation, for
looking at in a browser (export/preview/real/viewer.html). The app does not use it: the
app reads the USDZ that export_avatar.py makes.

    /Applications/Blender.app/Contents/MacOS/Blender -b cat_real.blend \
        -P export_glb.py -- export/preview/real/cat.glb

Actions whose names start with "_" or "." are left out, as in export_avatar.py.
"""

import os
import sys

import bpy


def export(path):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    hidden = [a for a in bpy.data.actions if a.name.startswith(("_", "."))]
    for action in hidden:
        action.use_fake_user = False
        bpy.data.actions.remove(action)
    rig = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
    if rig.animation_data:
        rig.animation_data.action = None
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_force_sampling=True,
        export_frame_step=1,
        export_def_bones=False,
        export_skins=True,
        export_morph=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_yup=True,
        export_apply=False,
    )
    print("GLB", path, os.path.getsize(path), "bytes,", len(bpy.data.actions), "clips")


if __name__ == "__main__":
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not arguments:
        raise SystemExit("Say where to write it: ... -P export_glb.py -- export/preview/real/cat.glb")
    export(arguments[0])
