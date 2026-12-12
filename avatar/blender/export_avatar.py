"""Exports the open .blend for Micro Manager.

It makes two files, side by side:

    avatar.usdz         the model, with every animation laid end to end on one timeline
    avatar.clips.json   where each animation starts and ends on that timeline, and the
                        frames in it where something lands (see the marks, below)

Why two: a USD file holds one animation for a skeleton, not a list of named ones. So the
animations go in one after another, and the app cuts them apart again with the list.

In Blender: Scripting tab, Open this file, Run Script. The files land in a folder called
`export` next to the .blend. Nothing in your .blend is changed, and it is not saved.

Without opening Blender:

    /Applications/Blender.app/Contents/MacOS/Blender -b octopus.blend \
        -P export_avatar.py -- /folder/for/the/files avatar

What it does with your animations:

  - Every action becomes a clip, named exactly as the action is named.
  - An action whose name starts with "_" or "." is left out (work in progress, pose libraries).
  - A clip runs from the action's first key to its last. Tick Manual Frame Range on the
    action to set it yourself.
  - A bone the action does not key is at its rest pose in that clip. A shape key it does
    not key is at 0.

Marking the frame where something lands:

  - The app puts its screen effects (a shake, a flash) on the frame a hit lands. It knows
    the frame from a pose marker on the action. Name the marker "hit" for a big one (a
    slam, a landing) and "tap" for a light one (a footstep, a jab). An action can have as
    many as it needs.
  - To add one: in the Dope Sheet, switch to the Action Editor, tick Marker > Show Pose
    Markers, put the playhead on the frame, Marker > Add Marker (M), then Marker > Rename
    Marker (F2). Without Show Pose Markers the marker goes on the scene, not the action,
    and is not exported.
  - A marker's kind is its name up to the first dot, in small letters: "hit.001" is a hit.
    Any other name is passed on as it is, and the app takes no notice of it.
  - The list says where each mark is on the same timeline as the clip's start and end:

        "close": { "start": 142, "end": 166, "marks": { "hit": [155] } }

    A clip with no markers has no "marks". A marker outside the clip's frames is left out.
"""

import datetime
import json
import os
import re
import shutil
import sys
import tempfile

import bpy
from pxr import Gf, Usd, UsdGeom, UsdSkel, UsdUtils, Vt

GAP = 2          # empty frames between two clips, so one can never bleed into the next
TRACK = "__micromanager"
REST = "__micromanager_rest"


def log(*words):
    print("EXPORT", *words)


# --- finding things ---------------------------------------------------------------

def scene_targets():
    """Everything in the scene an action can drive: the objects, and the shape keys of meshes."""
    found = []
    for obj in bpy.context.scene.objects:
        found.append(obj)
        keys = getattr(obj.data, "shape_keys", None) if obj.data else None
        if keys and keys not in found:
            found.append(keys)
    return found


def slot_paths(action, slot):
    paths = []
    for layer in action.layers:
        for strip in layer.strips:
            bag = strip.channelbag(slot)
            if bag:
                paths.extend(curve.data_path for curve in bag.fcurves)
    return paths


def target_for(action, slot, targets):
    """Which thing in the scene this slot of the action is meant to move."""
    kind = slot.target_id_type
    same_kind = [t for t in targets if t.id_type == kind]
    for target in same_kind:
        if target.name == slot.name_display:
            return target
    paths = slot_paths(action, slot)
    if any(path.startswith("pose.bones") for path in paths):
        rigs = [t for t in targets if t.id_type == "OBJECT" and t.type == "ARMATURE"]
        if len(rigs) == 1:
            return rigs[0]
    if len(same_kind) == 1:
        return same_kind[0]
    return None


def clip_actions():
    return sorted(
        (a for a in bpy.data.actions if not a.name.startswith(("_", ".")) and len(a.slots) > 0),
        key=lambda a: a.name,
    )


def clip_marks(action, first, start, stop):
    """The action's pose markers, by kind, moved onto the timeline as its frames are.

    `first` is the action's own first frame, which lands on `start`. The kind is the
    marker's name up to the first dot, in small letters. One outside the clip is dropped.
    """
    found = {}
    for marker in getattr(action, "pose_markers", []):
        kind = marker.name.split(".")[0].strip().lower()
        frame = start + int(round(marker.frame)) - first
        if kind and start <= frame <= stop:
            found.setdefault(kind, set()).add(frame)
    return {kind: sorted(frames) for kind, frames in sorted(found.items())}


# --- the rest pose underneath -------------------------------------------------------

def rest_action(rigs, shape_keys):
    """An action that holds every bone at rest and every shape key at 0.

    It sits under the clips, so whatever a clip does not key falls back to it.
    """
    made = bpy.data.actions.new(REST)
    slots = {}
    for rig in rigs:
        data = rig.animation_data or rig.animation_data_create()
        data.action = made
        posed = [(b, b.location.copy(), b.rotation_quaternion.copy(), b.rotation_euler.copy(),
                  tuple(b.rotation_axis_angle), b.scale.copy()) for b in rig.pose.bones]
        for bone in rig.pose.bones:
            bone.location = (0, 0, 0)
            bone.scale = (1, 1, 1)
            bone.keyframe_insert("location", frame=0)
            bone.keyframe_insert("scale", frame=0)
            if bone.rotation_mode == "QUATERNION":
                bone.rotation_quaternion = (1, 0, 0, 0)
                bone.keyframe_insert("rotation_quaternion", frame=0)
            elif bone.rotation_mode == "AXIS_ANGLE":
                bone.rotation_axis_angle = (0, 0, 1, 0)
                bone.keyframe_insert("rotation_axis_angle", frame=0)
            else:
                bone.rotation_euler = (0, 0, 0)
                bone.keyframe_insert("rotation_euler", frame=0)
        slots[rig] = data.action_slot
        for bone, location, quaternion, euler, axis_angle, scale in posed:
            bone.location, bone.rotation_quaternion, bone.rotation_euler = location, quaternion, euler
            bone.rotation_axis_angle, bone.scale = axis_angle, scale
        data.action = None
    for keys in shape_keys:
        data = keys.animation_data or keys.animation_data_create()
        data.action = made
        for block in list(keys.key_blocks)[1:]:
            was = block.value
            block.value = 0
            block.keyframe_insert("value", frame=0)
            block.value = was
        slots[keys] = data.action_slot
        data.action = None
    return made, slots


# --- laying the clips out -----------------------------------------------------------

def add_strip(target, name, start, action, slot, hold_until=None):
    data = target.animation_data or target.animation_data_create()
    track = next((t for t in data.nla_tracks if t.name == (REST if hold_until else TRACK)), None)
    if track is None:
        track = data.nla_tracks.new()
        track.name = REST if hold_until else TRACK
    strip = track.strips.new(name, int(start), action)
    if slot is not None and hasattr(strip, "action_slot"):
        strip.action_slot = slot
    strip.blend_type = "REPLACE"
    strip.influence = 1.0
    if hold_until:
        strip.extrapolation = "HOLD"
        strip.frame_end = hold_until
    else:
        strip.extrapolation = "NOTHING"
    return strip


def lay_out(actions, targets):
    """Put every action on one timeline. Returns the clip list and what was skipped."""
    rigs = [t for t in targets if t.id_type == "OBJECT" and t.type == "ARMATURE"]
    shape_keys = [t for t in targets if t.id_type == "KEY"]

    placed = []     # (action, [(target, slot)], first, last)
    skipped = []
    cursor = 1
    for action in actions:
        uses = []
        for slot in action.slots:
            target = target_for(action, slot, targets)
            if target is not None and slot_paths(action, slot):
                uses.append((target, slot))
        if not uses:
            skipped.append(action.name)
            continue
        first, last = (int(round(f)) for f in action.frame_range)
        length = max(last - first, 1)
        placed.append((action, uses, first, cursor, cursor + length))
        cursor += length + GAP + 1
    end = cursor - GAP - 1 if placed else 1

    # Remember what is there now, and put it aside.
    before = []
    for target in targets:
        data = target.animation_data
        if data is None:
            before.append((target, None))
            continue
        before.append((target, (data.action, getattr(data, "action_slot", None),
                                [(track, track.mute) for track in data.nla_tracks])))
        data.action = None
        for track in data.nla_tracks:
            track.mute = True

    rest, rest_slots = rest_action(rigs, shape_keys)
    for target, slot in rest_slots.items():
        add_strip(target, REST, 0, rest, slot, hold_until=end + 1)
    for action, uses, first, start, stop in placed:
        for target, slot in uses:
            # The strip starts where the action's own first frame is, so shift it to `start`.
            strip = add_strip(target, action.name, start, action, slot)
            strip.action_frame_start, strip.action_frame_end = first, first + (stop - start)
            strip.frame_start, strip.frame_end = start, stop

    clips = {}
    for action, _, first, start, stop in placed:
        clips[action.name] = {"start": start, "end": stop}
        marks = clip_marks(action, first, start, stop)
        if marks:
            clips[action.name]["marks"] = marks
    return clips, skipped, end, before, rest


def put_back(before, rest):
    for target, state in before:
        data = target.animation_data
        if data is None:
            continue
        for track in [t for t in data.nla_tracks if t.name in (TRACK, REST)]:
            data.nla_tracks.remove(track)
        if state is None:
            target.animation_data_clear()
            continue
        action, slot, tracks = state
        for track, muted in tracks:
            track.mute = muted
        data.action = action
        if action is not None and slot is not None and hasattr(data, "action_slot"):
            try:
                data.action_slot = slot
            except Exception:
                pass
    bpy.data.actions.remove(rest)


# --- making the file one the app can read -------------------------------------------

def write_every_frame(path, first, last):
    """Give every animated value a sample on every frame.

    Blender leaves a sample out when the value has not changed. That is fine by the USD
    rules, but SceneKit then starts each channel at its own first sample instead of at
    frame 0, and the clips slide apart. With a sample on every frame there is nothing to
    get wrong.
    """
    stage = Usd.Stage.Open(path)
    frames = [float(f) for f in range(first, last + 1)]
    count = 0
    for prim in stage.Traverse():
        for attribute in prim.GetAttributes():
            if attribute.GetNumTimeSamples() == 0:
                continue
            values = [attribute.Get(Usd.TimeCode(f)) for f in frames]
            for frame, value in zip(frames, values):
                if value is not None:
                    attribute.Set(value, Usd.TimeCode(frame))
            count += 1
    stage.SetStartTimeCode(first)
    stage.SetEndTimeCode(last)
    stage.GetRootLayer().Save()
    return count, UsdGeom.GetStageUpAxis(stage)


def usd_name(name):
    """A bone's name as Blender's USD export writes it: anything but letters, digits and
    _ becomes _ (ear.L is ear_L)."""
    safe = re.sub(r"[^A-Za-z0-9_]", "_", name)
    return "_" + safe if safe[:1].isdigit() else safe


def read_scales(first, last):
    """Every bone's scale on every frame, as Blender has it, for `write_scales`."""
    scene = bpy.context.scene
    rigs = [o for o in scene.objects if o.type == "ARMATURE"]
    seen = {}
    for frame in range(first, last + 1):
        scene.frame_set(frame)
        depsgraph = bpy.context.evaluated_depsgraph_get()
        for rig in rigs:
            posed = rig.evaluated_get(depsgraph).pose
            for bone in posed.bones:
                seen.setdefault((rig.name, usd_name(bone.name)), {})[frame] = tuple(bone.scale)
    return seen


def write_scales(path, seen, first, last):
    """Puts each bone's exact scale on every frame.

    USD keeps a skeleton's scales in half floats, and Blender's export leaves a frame's
    scale out while it has hardly changed. Filled in, a slow squash (his breathing) went in
    steps: held for up to 11 frames, then a jump. It looked laggy. A half float near 1 is
    good to 0.001, a tenth of a point at the desk's size, so written on every frame it is
    smooth.
    """
    stage = Usd.Stage.Open(path)
    fixed = 0
    for prim in stage.Traverse():
        if not prim.IsA(UsdSkel.Animation):
            continue
        animation = UsdSkel.Animation(prim)
        joints = [str(j).split("/")[-1] for j in animation.GetJointsAttr().Get() or []]
        by_name = {}
        for (rig, name), frames in seen.items():
            by_name.setdefault(name, []).append(frames)
        columns = [by_name.get(j, [None])[0] if len(by_name.get(j, [])) == 1 else None for j in joints]
        if not joints or any(c is None for c in columns):
            log("Scales left as exported: the bones of %s are not all found." % prim.GetPath())
            continue
        attribute = animation.GetScalesAttr()
        for frame in range(first, last + 1):
            attribute.Set(Vt.Vec3hArray([Gf.Vec3h(*c[frame]) for c in columns]), Usd.TimeCode(frame))
        fixed += 1
    stage.GetRootLayer().Save()
    return fixed


# --- the export ---------------------------------------------------------------------

def export(folder, name="avatar"):
    scene = bpy.context.scene
    os.makedirs(folder, exist_ok=True)
    model = os.path.join(folder, name + ".usdz")
    sheet = os.path.join(folder, name + ".clips.json")

    targets = scene_targets()
    actions = clip_actions()
    if not any(t.id_type == "OBJECT" and t.type == "ARMATURE" for t in targets):
        log("There is no armature in this scene, so there is nothing to animate.")
    was = (scene.frame_start, scene.frame_end, scene.frame_current)

    work = tempfile.mkdtemp(prefix="micromanager-export-")
    draft = os.path.join(work, name + ".usdc")
    clips, skipped, end, before, rest = lay_out(actions, targets)
    try:
        scene.frame_start, scene.frame_end = 0, end
        scene.frame_set(0)
        bpy.ops.wm.usd_export(
            filepath=draft,
            check_existing=False,
            selected_objects_only=False,
            export_animation=True,
            export_armatures=True,
            only_deform_bones=False,
            export_shapekeys=True,
            export_meshes=True,
            export_materials=True,
            generate_preview_surface=True,
            export_textures_mode="NEW",
            overwrite_textures=True,
            export_lights=False,
            export_cameras=False,
            export_hair=False,
            export_curves=False,
            export_points=False,
            export_volumes=False,
            convert_world_material=False,
            evaluation_mode="RENDER",
            root_prim_path="/root",
            # Blender is Z up. The app, like most things that read USD, wants Y up.
            # A character who faces Blender's front view ends up facing the camera.
            convert_orientation=True,
            export_global_forward_selection="NEGATIVE_Z",
            export_global_up_selection="Y",
        )
        scales = read_scales(0, end)
    finally:
        put_back(before, rest)
        scene.frame_start, scene.frame_end = was[0], was[1]
        scene.frame_set(was[2])

    try:
        channels, up = write_every_frame(draft, 0, end)
        write_scales(draft, scales, 0, end)
        if os.path.exists(model):
            os.remove(model)
        if not UsdUtils.CreateNewUsdzPackage(draft, model):
            raise RuntimeError("Could not pack " + model)
    finally:
        shutil.rmtree(work, ignore_errors=True)

    fps = scene.render.fps / scene.render.fps_base
    with open(sheet, "w") as out:
        json.dump({
            "version": 1,
            "fps": fps,
            "first": 0,
            "last": end,
            "clips": clips,
            "source": os.path.basename(bpy.data.filepath) or "unsaved",
            "blender": bpy.app.version_string,
            "exported": datetime.datetime.now().astimezone().isoformat(timespec="seconds"),
        }, out, indent=2, sort_keys=True)
        out.write("\n")

    lines = ["%d clips: %s" % (len(clips), ", ".join(sorted(clips)) or "none")]
    marked = ["%s %s %s" % (name, kind, ", ".join(str(frame) for frame in frames))
              for name in sorted(clips) for kind, frames in clips[name].get("marks", {}).items()]
    lines.append("Marks: " + ("; ".join(marked) if marked else "none"))
    left_out = sorted(a.name for a in bpy.data.actions if a.name.startswith(("_", ".")) and a.name != REST)
    if left_out:
        lines.append("Left out (name starts with _ or .): " + ", ".join(left_out))
    if skipped:
        lines.append("Skipped, nothing in the scene uses them: " + ", ".join(sorted(skipped)))
    lines.append("Model: " + model)
    lines.append("Clip list: " + sheet)
    for line in lines:
        log(line)
    return lines


def main():
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if arguments:
        folder = arguments[0]
    elif bpy.data.filepath:
        folder = os.path.join(os.path.dirname(bpy.data.filepath), "export")
    else:
        raise SystemExit("Save the .blend first, so the export has somewhere to go.")
    name = arguments[1] if len(arguments) > 1 else "avatar"
    lines = export(folder, name)

    if not bpy.app.background:
        def draw(menu, _context):
            for line in lines:
                menu.layout.label(text=line)
        bpy.context.window_manager.popup_menu(draw, title="Exported for Micro Manager", icon="INFO")


if __name__ == "__main__":
    main()
