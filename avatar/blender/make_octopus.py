"""Builds the octopus: his rig, a stand-in body, and every animation the app asks for.

The rig and the animations are the point. The body is a stand-in: delete it, put your own
mesh on the same rig, and the animations stay. They live on the bones, not on the mesh.

Make the file from nothing, without opening Blender:

    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        -P make_octopus.py -- /path/to/octopus.blend

Make the animations again in a .blend that already has the rig, for example after you
have put your own mesh on it and changed some numbers below. Your mesh is left alone:

    /Applications/Blender.app/Contents/MacOS/Blender -b your.blend \
        -P make_octopus.py -- --actions              every clip
        -P make_octopus.py -- --actions walk scold   only these

That replaces the named actions and saves the file (Blender keeps the one before as
your.blend1). An action you changed by hand is lost if you make it again, so name only
the ones you want back from the numbers.

The numbers can be changed without touching this script. A file next to the .blend,
called after it (octopus.blend has octopus.numbers.json), lists the ones that differ:

    {"walk": {"step": 30.0, "seconds": 1.2}, "blink": {"at": [1, 5, 9]}}

The Studio page in the app writes that file and runs --actions for you. A number in the
file is held inside the range the page shows for it. To see every number, its plain
value, its range and what it is for, as the page does:

    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        -P make_octopus.py -- --numbers /path/to/out.json /path/to/octopus.blend

Then export with export_avatar.py, the same script every model uses.

Putting your own mesh on the rig, in Blender:

    1. Open octopus.blend and delete OctopusStandIn.
    2. Bring in your mesh: standing on the floor, facing the front view, about one unit
       tall, scale and rotation applied (Ctrl+A). Keep the two eyes as their own objects
       for now.
    3. If the joints do not sit inside your mesh, select Octopus, go into Edit Mode and
       move them until they do, with X-mirror on. Put eyeL and eyeR in the middle of the
       eyeballs. Do not rename, add or delete bones.
    4. In the Bone properties, untick Deform on eyeL and eyeR, so the face is not given
       to them. Select the body, then shift-select Octopus, and Ctrl+P > With Automatic
       Weights. Tick Deform back on.
    5. Give each eye one vertex group, named eyeL or eyeR, and assign all of its
       vertices to it at weight 1. Then select both eyes, the body last, and Ctrl+J.
    6. If you moved joints in step 3, make the animations again with --actions (above).
       The poses are measured off the rig, so they follow it. Look for arms that now
       dip under the floor and lift them with the numbers in CLIPS.
    7. Export.

Where to change things:

    SHAPE   where his joints are, how many bones an arm has and how thick the stand-in is
    CLIPS   the numbers that shape each animation: how long, how far, how fast
    the functions named clip_... and once_...   what each animation does with its numbers

How he stands: he faces Blender's front view (he looks along -Y), Z is up, the floor is
Z = 0, he is one unit tall, and his left is +X.

The bones:

    root                     everything; move it up for a hop
    body                     the lower mantle, where the arms join
    head                     the upper mantle
    eyeL, eyeR               each pivots in the middle of its eyeball
    arm1_1.L ... arm1_8.L    front left arm, from the body out to the tip
    arm2_, arm3_, arm4_      the next arms round to the back; .R is his right side

An arm has SHAPE["arm_joints"] bones: 8, which makes 69 bones in all. Change that one
number and make the file from nothing: the rig, the skin and every pose follow it. The
poses still speak of an arm as the bone at the body and then four values for the rest of
it (curl=[a, b, c, d]). The four are spread over however many bones there are, so the
numbers in CLIPS mean what they did. --actions keeps the rig it finds and makes the
clips for as many bones as that rig has.

Every bone turns in XYZ Euler. On an arm bone, X lifts it (more is up), Z swings it
round (more is anticlockwise seen from above) and Y twists it. A pose that is the same
on both sides has the same X and the opposite Y and Z, so Blender's X-mirror works.

There are no shape keys, no IK, no constraints and no drivers. Keys on bones only.

How a hit is drawn (close, scold, march, notice, annoyed, surprised): a wind-up that is
held, the strike in a frame or two, the hit, a spring back past the pose, and a hold.
Those clips are lists of poses, and each pose says how it is reached: Pose("settle") is
fast out and slow in, "straight" is at one speed, "gather" is slow out and fast in,
"jump" holds and then is there, "smooth" is the usual. On the frame between the wind-up
and the hit the arm is drawn out long and thin (arm(long=...)): the smear. That is a
scale on the arm's first bone, for that frame only. The arm tips come late, swing past
and settle ("trail" and "past" in CLIPS, worked out in `trailing`). Around a hit there
is a key on every frame, whatever "every" says.

The frame something lands on has a pose marker on its action, named "hit" for a big one
(the slam in close, the landing in notice, the thump in annoyed) or "tap" for a light one
(each stomp in march, each jab in scold). export_avatar.py writes them into the clip
list, and the app puts its screen effects on them. In a clip's function it is
pose.land("hit"). To add one by hand: in the Dope Sheet, switch to the Action Editor,
pick the action and tick Marker > Show Pose Markers. Put the playhead on the frame,
Marker > Add Marker (M), then Marker > Rename Marker (F2) and call it hit or tap. Making
that action again with --actions loses it, as it does anything else changed by hand.
"""

import copy
import json
import math
import os
import re
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

FPS = 24
TAU = 2 * math.pi
RIG = "Octopus"
STAND_IN = "OctopusStandIn"

# --- his shape ----------------------------------------------------------------------

SHAPE = {
    # The mantle is one egg. Its lower part follows `body`, its upper part `head`.
    "mantle_middle": 0.58,              # height of the middle of the egg
    "mantle_size": (0.36, 0.34, 0.42),  # half its width, depth and height
    "body_joint": 0.15,                 # where `root` ends and `body` starts
    "head_joint": 0.42,                 # where `body` ends and `head` starts
    "top": 1.0,                         # the top of his head

    # The arms. Each leaves the body, drops to the floor and lies along it.
    "arm_joints": 8,        # how many bones an arm has: the rig, the skin and every pose follow it
    "arm_start": 0.19,      # how far from the middle an arm starts
    "arm_reach": 0.66,      # how far from the middle its tip rests
    "arm_height": 0.26,     # how high it leaves the body
    "arm_lands": 0.62,      # how far along (0 to 1) it has reached the floor
    "arm_thick": 0.085,     # half its thickness at the body
    "arm_thin": 0.036,      # and at the tip
    "arm_taper": 1.25,      # how soon it thins: 1 is evenly, more is sooner
    "arm_blend": 0.45,      # how far the skin is shared across the joints (0 is not at all, 0.5 is most)
    "arm_rings": 4,         # rings of the stand-in's skin for each bone: more bends smoother
    "suckers": 0.42,        # how big a sucker is, against half the arm's thickness there (0 leaves them out)

    # The eyes. The eye bone starts in the middle of the eyeball.
    "eye": (0.15, -0.295, 0.50),  # the left one; the right is mirrored
    "eye_size": 0.085,
}

# Arm 1 is the front pair and arm 4 the back pair. Degrees round from straight ahead.
AZIMUTH = {1: 22.5, 2: 67.5, 3: 112.5, 4: 157.5}
ARMS = [(k, side) for k in (1, 2, 3, 4) for side in ("L", "R")]

AMBER = (0.96, 0.62, 0.11, 1.0)
PALE = (0.99, 0.86, 0.62, 1.0)
WHITE = (0.93, 0.93, 0.93, 1.0)
DARK = (0.02, 0.02, 0.03, 1.0)

# --- the numbers that shape each animation ----------------------------------------------
#
# Angles are in degrees, distances in his own height, times in seconds.
# "every" is how many frames apart the keys are: fewer keys are easier to move by hand.
# Where a number is said to be in frames, there are 24 of them to a second.
# "trail" and "past" make the arms drag: the tips come after the rest of the arm, swing
# past where they are going and settle. Leave them out, or at 0, and the arm moves as one.
# "strike" and "smear" are for a hit: how few frames it takes, and how long the arm is
# drawn out on the way.
# The loops come first, then the ones that play once.

CLIPS = {
    # Nothing is going on. Slow breathing, a lazy sway of the arms.
    "idle": {
        "seconds": 2.0, "every": 4,
        "breath": 0.035,     # how much the mantle swells
        "head_sway": 2.5,    # how far the head tips from side to side
        "arm_sway": 7.0,     # how far the arms drift from side to side
        "lag": 0.12,         # how late the sway is for each fifth of the way down the arm (in loops)
        "tip_lift": 10.0,    # how far the tips curl up off the floor
    },
    # Asleep. Slumped, eyes shut, slow.
    "sleep": {
        "seconds": 2.5, "every": 5,
        "sink": 0.17,        # how far the mantle sags
        "breath": 0.04,
        "droop": 12.0,       # how far the head hangs forward
        "tilt": 7.0,         # and to his left
        "eyes": 0.08,        # how open the eyes are (1 is open)
        "sprawl": 16.0,      # how far the arms lie out of place
        "drift": 3.0,        # how much the tips still move
    },
    # An agent is working. Leaning in, the front four arms tapping away.
    "work": {
        "seconds": 1.0, "every": 2,
        "lean": 7.0,
        "hold": 17.0,        # how high the working arms are held, above the floor
        "tap": 9.0,          # how far each one bobs
        "taps": 2,           # taps in one loop, for each arm
        "droop": 22.0,       # how far the tips hang down to the keys
        "reach": 24.0,       # how far the second pair comes round to the front
        "nod": 3.0,
        "sway": 4.0,         # the arms that are not working
    },
    # Thinking. One arm curled up to the chin, tapping it.
    "think": {
        "seconds": 2.0, "every": 4,
        "lift": -16.0,                         # the thinking arm, at the body: out low in front
        "curl": (47.0, 46.0, 40.0, 38.0),      # and each bone after it: up to the chin
        "across": 34.0,                        # how far it comes in toward the middle
        "tap": 9.0, "taps": 2,                 # the tip tapping the chin
        "tilt": 9.0,                           # the head, toward the arm
        "look_up": 5.0,
        "sway": 4.0,                           # the other arms
    },
    # Something needs your answer. Front arms up and waving, bouncing.
    "alert": {
        "seconds": 1.0, "every": 2,
        "hops": 2, "hop": 0.09,
        "stretch": 0.07,     # how much the mantle stretches in the air
        "up": 50.0,          # how high the waving arms point, above the floor
        "tips": 14.0,        # how far their tips curl in
        "wave": 15.0, "waves": 2,
        "hang": 6.0,         # how far the back arms hang as he leaves the floor
    },
    # Something went wrong. A flail.
    "error": {
        "seconds": 1.0, "every": 2,
        "lift": 34.0,        # how high the arms are while they flail
        "flail": 26.0,       # how far they thrash
        "shakes": 3, "shake": 11.0,   # the head shaking "no"
        "rattle": 0.025,     # the whole of him, side to side
    },
    # A job is done. Arms thrown up and a hop.
    "celebrate": {
        "seconds": 1.0, "every": 2,
        "hop": 0.2,
        "stretch": 0.08,
        "up": 52.0,          # how high the arms are thrown, above the floor
        "low": 0.0,          # how much of that they keep on the ground (0 to 1)
        "tips": 16.0,
        "lag": 0.06,         # how late the arms are behind the body (in loops)
        "wiggle": 12.0,
        "trail": 2.5,        # frames the arm tips are behind the rest of the arm
        "past": 0.25,        # how far past they swing before they settle (0 to 1)
    },
    # Slapped three times. A wobble.
    "dizzy": {
        "seconds": 2.0, "every": 3,
        "wobble": 13.0,      # how far the head rolls round
        "body": 4.0,         # and the body under it
        "drift": 0.025,      # how far the whole of him circles
        "swirl": 20.0,       # the arms, swept round one after another
        "lift": 14.0,
        "eyes": 0.25,        # one eye big while the other is small
    },
    # Walking across the desk. The arms step in a wave. The app turns him to face the way he goes.
    "walk": {
        "seconds": 1.0, "every": 2,
        "step": 24.0,        # how high a stepping arm lifts
        "swing": 16.0,       # how far it swings forward and back
        "wave": 0.125,       # how late each pair is behind the pair in front (in loops)
        "drag": 10.0,        # how far the tip trails
        "bob": 0.025, "rock": 3.0,
        "trail": 2.0,        # frames the arm tips are behind the rest of the arm
        "past": 0.2,         # how far past they swing before they settle (0 to 1)
    },
    # Carrying a file. The front arms held up, the rest walking heavily.
    "carry": {
        "seconds": 1.25, "every": 3,
        "hold": 56.0,        # how high the carrying arms point, above the floor
        "tips": 20.0,        # how far their tips curl in over the load
        "sag": 5.0,          # how far the load dips on each step
        "step": 15.0, "swing": 12.0, "wave": 0.17, "drag": 6.0,
        "bob": 0.02, "squash": 0.05, "rock": 4.0,
    },
    # A focus session is on. Upright and still, the arms planted, eyes wide.
    "watch": {
        "seconds": 2.0, "every": 4,
        "tall": 0.05,        # how far he raises himself
        "plant": 5.5,        # how far the arms come down to stay on the floor: goes with "tall"
        "stretch": 1.05,     # the mantle, drawn up
        "breath": 0.015,
        "eyes": 1.14,        # how big the eyes are
        "tap": 16.0, "taps": 2,   # one tip, tapping the floor
    },
    # You have drifted. A lean, the arms drawn in, the eyes narrowed.
    "suspicious": {
        "seconds": 2.0, "every": 4,
        "lean": 11.0,        # toward you
        "side": 6.0,         # and to his left
        "tilt": 8.0,         # the head, the other way
        "peer": 7.0,         # the head turning slowly from side to side
        "squint": 0.5,       # how open the eyes are
        "lift": 10.0, "curl": 46.0,   # the arms rolled in toward the body
        "apart": 16.0,       # how far the front pair is held apart, clear of his eyes
        "stir": 3.0,
    },
    # Telling you off. The two front arms cocked beside his face, bent at the elbow, and
    # jabbing straight out at you, one after the other.
    "scold": {
        "seconds": 1.0, "every": 1,
        "lean": 9.0,
        "cocked": 58.0,      # how high the end of a jabbing arm points before the jab, above the floor
        "jabbed": 22.0,      # and how high the whole arm points at the end of it
        "jabs": 2,           # jabs in one loop, for each arm; they take turns
        "whip": 26.0,        # how far the tip snaps over
        "nod": 6.0,
        "brace": 7.0,        # the other arms, pushed out
        "apart": 40.0,       # how far out to his side a cocked arm is held, clear of his face
        "aim": 22.0,         # how far to the side of straight ahead a jab points, clear of his eye
        "pull": 3,           # frames an arm draws back before it jabs
        "back": 14.0,        # how much further it bends as it draws back
        "strike": 2,         # frames the jab takes: with 2, the one between is the smear
        "smear": 1.5,        # how long the arm is drawn out in the smear (1 is not at all)
        "stick": 2,          # frames it is held out at the end of the jab
        "knock": 0.05,       # how far he squashes on each jab
        "flinch": 8.0,       # the other arms jump on each jab
        "trail": 2.0,        # frames the arm tips are behind the rest of the arm
        "past": 0.3,         # how far past they swing before they settle (0 to 1)
    },
    # Walking over to the window. Stomping: half the arms at a time, up slowly and down hard.
    "march": {
        "seconds": 1.0, "every": 1,
        "lean": 10.0,
        "stomp": 40.0,       # how high a stomping arm lifts
        "swing": 13.0,
        "drag": 14.0,
        "bob": 0.035, "squash": 0.07, "rock": 4.0,
        "rise": 6,           # frames a stomping arm takes to go up
        "hang": 2,           # frames it is held up there
        "strike": 2,         # frames it takes to come down: with 2, the one between is the smear
        "smear": 1.4,        # how long the arm is drawn out in the smear (1 is not at all)
        "flinch": 5.0,       # the arms on the floor jump when the others land
        "trail": 2.0,        # frames the arm tips are behind the rest of the arm
        "past": 0.25,        # how far past they swing before they settle (0 to 1)
    },
    # Shutting the tab. A crouch, the arms go up and hang there, then slam down in two frames.
    "close": {
        "seconds": 1.0, "every": 1,
        "arms": 3,           # how many pairs slam, counted from the front
        "up": 54.0,          # how high they go, above the floor
        "tips": 12.0,
        "rear": 7.0,         # how far he leans back as they go up
        "lunge": 10.0,       # and forward as they land
        "stretch": 0.08, "squash": 0.2,
        "jolt": 14.0,        # the back arms jump when the others land
        "dip": 2,            # frames of crouch before the arms go up
        "crouch": 0.06,      # how far he squashes in that crouch
        "wind": 5,           # frames the arms take to go up
        "fan": 14.0,         # how much lower each pair is held than the pair in front: a wing each side
        "open": 0.8,         # how far round to his sides they are held up, clear of his face (0 to 1)
        "hang": 4,           # frames they are held up there, still drawing back
        "draw": 0.25,        # how much further back he leans and stretches while they hang (0 to 1)
        "strike": 2,         # frames they take to come down: with 2, the one between is the smear
        "smear": 1.5,        # how long the arms are drawn out in the smear (1 is not at all)
        "glare": 0.6,        # how open his eyes are as he strikes and holds it shut (1 is open)
        "recoil": 2,         # frames from the hit to the top of his spring back up
        "rebound": 0.4,      # how far he springs up past himself, against the squash (0 to 1)
        "press": 0.5,        # how much of the lunge and the squash he keeps while he holds it shut (0 to 1)
        "stay": 5,           # frames he holds it shut
        "trail": 2.5,        # frames the arm tips are behind the rest of the arm
        "past": 0.3,         # how far past they swing before they settle (0 to 1)
    },

    # --- the ones that play once. "at" is the frame of each pose; the last one ends it. ---

    # A file is dropped on him. A swallow.
    "gulp": {
        "at": (1, 4, 9, 13, 17),
        "squash": 0.24, "stretch": 0.12, "settle": 0.04,
        "flick": 24.0,       # how far the arm tips flick up
    },
    # Works by making the two eye bones flat. Only the eyes are keyed.
    "blink": {
        "at": (1, 4, 7),
        "shut": 0.08,
    },
    # The app starts. He waves.
    "greet": {
        "at": (1, 5, 9, 13, 17, 23),
        "arm": (2, "L"),     # which arm waves
        "up": 40.0,          # how high it points, above the floor
        "wave": 26.0,        # how far the end of it waves, each way
        "tilt": 8.0,         # the head, toward the wave
        "trail": 2.0,        # frames the arm tip is behind the rest of the arm
        "past": 0.25,        # how far past it swings before it settles (0 to 1)
    },
    # Pleased. A small bounce with the tips curled up.
    "happy": {
        "at": (1, 4, 8, 12, 15, 19),
        "hop": 0.08,
        "squash": 0.1, "stretch": 0.08,
        "curl": 34.0,        # how far the tips curl up
        "lift": 10.0,
        "wiggle": 6.0,       # the head, from side to side
    },
    # Surprised. A duck, then he shoots up tall in one frame, eyes wide, arms stiff. No jump.
    # The poses: at rest, ducked, shot up, held, still held, coming down, at rest.
    "surprised": {
        "at": (1, 3, 4, 6, 10, 13, 16),
        "stretch": 0.2,
        "back": 8.0,         # how far the head tips back
        "eyes": 1.3,
        "lift": 24.0,        # the arms, off the floor
        "stiff": 0.5,        # how straight they go (0 to 1)
        "duck": 0.08,        # how far he squashes before he shoots up
        "over": 0.3,         # how much taller than he ends up he goes at first (0 to 1)
        "trail": 2.0,        # frames the arm tips are behind the rest of the arm
        "past": 0.3,         # how far past they swing before they settle (0 to 1)
    },
    # Poked or slapped. The front arms come up, hang, and thump down as his head whips round.
    # The poses: at rest, arms up, still up, the thump, three shakes of the head, easing, at rest.
    "annoyed": {
        "at": (1, 3, 5, 7, 9, 11, 13, 15, 18),
        "shake": 22.0,
        "squint": 0.45,
        "squash": 0.08,
        "bristle": 16.0,     # how far every tip curls up
        "thump": 30.0,       # how high the front arms come up before they thump down
        "apart": 26.0,       # how far apart they are held up there, clear of his eyes
        "smear": 1.5,        # how long they are drawn out on the way down (1 is not at all)
        "jolt": 10.0,        # the other arms jump when they land
        "fade": 0.55,        # how much of each shake of the head is left in the next (0 to 1)
        "trail": 2.0,        # frames the arm tips are behind the rest of the arm
        "past": 0.25,        # how far past they swing before they settle (0 to 1)
    },
    # He starts listening. He perks up, tilts his head and cups an arm to it.
    "listening": {
        "at": (1, 6, 12, 19),
        "arm": (2, "R"),
        "lift": 74.0, "curl": 16.0,   # up beside his head, curled in to it
        "tilt": 10.0,        # the head, toward that arm
        "toward": 7.0,       # and toward you
        "stretch": 0.07,
        "eyes": 1.12,
    },
    # Turning into the box that swallows a file. He rolls his arms in and goes flat and square.
    "box": {
        "at": (1, 5, 8, 14, 18, 23),
        "flat": 0.48,        # how flat the mantle goes
        "wide": 0.28,        # and how much wider
        "lift": 10.0, "curl": 54.0,   # the arms rolled in
        "eyes": 0.3,
        "pop": 0.1,          # how far he overshoots coming back
    },
    # The moment he catches you drifting. A crouch, a jump straight up with every arm flung
    # out, a beat hung in the air, and down hard.
    # The poses: at rest, crouched, still crouched, up, two shivers, landed, sprung back, at rest.
    "notice": {
        "at": (1, 3, 5, 7, 9, 11, 13, 15, 20),
        "crouch": 0.16,      # the squash before the jump
        "jump": 0.27,
        "stretch": 0.2,
        "eyes": 1.35,
        "out": 26.0,         # how high the flung arms point, above the floor
        "shiver": 5.0,       # how much they shake in the air
        "land": 0.14,        # the squash as he lands
        "tuck": 12.0,        # how far the arm tips curl in while he crouches
        "smear": 1.3,        # how long the arms are drawn out as he drops (1 is not at all)
        "trail": 2.5,        # frames the arm tips are behind the rest of the arm
        "past": 0.3,         # how far past they swing before they settle (0 to 1)
    },
}

LOOPS = ("idle", "sleep", "work", "think", "alert", "error", "celebrate", "dizzy",
         "walk", "carry", "watch", "suspicious", "scold", "march", "close")
ONCE = ("gulp", "blink", "greet", "happy", "surprised", "annoyed", "listening", "box", "notice")

# The numbers as they are written above, before the numbers file is laid over them.
PLAIN = copy.deepcopy(CLIPS)

# A range to drag each number in. Most are worked out from the number itself (see
# `limits`). The ones here would break something outside these.
LIMITS = {
    ("close", "arms"): (1, 4),      # he has four pairs
    ("close", "dip"): (0, 6),
    ("close", "hang"): (0, 10),
    ("close", "stay"): (0, 12),
    ("close", "rebound"): (0.0, 1.0),
    ("close", "press"): (0.0, 1.0),
    ("close", "open"): (0.0, 1.0),
    ("close", "glare"): (0.05, 1.0),
    ("scold", "pull"): (0, 6),
    ("scold", "stick"): (0, 6),
    ("march", "hang"): (0, 6),
    ("surprised", "over"): (0.0, 1.0),
    ("annoyed", "fade"): (0.0, 1.0),
}

# The same, for a number that means one thing in every clip that has it.
LIMITS_FOR = {
    "trail": (0.0, 8.0),            # frames
    "past": (0.0, 0.8),             # all the way to 1 would never settle
    "smear": (1.0, 3.0),            # under 1 the arm would shrink
    "strike": (1, 3),               # more than 3 frames is not a hit
}

# When the body leans, the arms on the low side lift by this much of the lean, so they
# stay on the floor instead of going through it. The arms on the high side come down.
LEAN_LOW = 1.6
LEAN_HIGH = 1.0

# A raised arm swings this far away from the front, so the front pairs do not cover his
# eyes. Degrees, for each pair. It comes in between RAISED_FROM and RAISED_TO degrees
# above the floor: an arm held low stays where it is.
FACE_CLEAR = {1: 32.0, 2: 12.0, 3: 0.0, 4: 0.0}
RAISED_FROM, RAISED_TO = 20.0, 45.0


# --- small tools ---------------------------------------------------------------------

def smooth(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def wave(t, cycles=1.0, shift=0.0):
    """A sine that comes round `cycles` times in a loop. `shift` is in loops."""
    return math.sin(TAU * (cycles * t + shift))


def bump(t, cycles=1.0, shift=0.0, sharp=1.0):
    """The top half of a wave: up for half the time, flat for the other half."""
    return max(0.0, wave(t, cycles, shift)) ** sharp


def four(value):
    return list(value) if isinstance(value, (list, tuple)) else [value] * 4


# The poses speak of an arm as it was first made, with five bones: the bone at the body,
# then four values for the bones after it. The arm has more bones now (SHAPE["arm_joints"]),
# so the four are spread over however many there are. The numbers in CLIPS mean what they
# always did.

def joints():
    return SHAPE["arm_joints"]


def places():
    """Where each bone after the first starts, counted in the bones of an arm with five:
    0 is where its second bone started and 3 where its last did."""
    return [5.0 * i / joints() - 1.0 for i in range(1, joints())]


class Each(list):
    """One value for every bone after the first, already spread: `spread` leaves it alone."""


SHARES = {}     # how the four are handed out, for each number of bones asked for so far


def shares():
    """How much of each of the four values each bone after the first takes.

    Each of the four is handed out whole, so the arm bends as far in all as it did. It goes
    to the bones nearest where it was, so the arm bends in the same places, only smoother.
    """
    if joints() not in SHARES:
        where = places()
        near = [[max(0.0, 1.0 - abs(min(max(x, 0.0), 3.0) - i)) for i in range(4)] for x in where]
        for i in range(4):
            total = sum(row[i] for row in near)
            if total <= 0.0 and near:   # too few bones for one to be near: the nearest takes it all
                nearest = min(range(len(near)), key=lambda at: abs(where[at] - i))
                near[nearest][i] = total = 1.0
            for row in near:
                row[i] /= total
        SHARES[joints()] = near
    return SHARES[joints()]


def spread(value):
    """One number or four, as one value for every bone after the first."""
    if isinstance(value, Each):
        return list(value)
    given = four(value)
    return [sum(share * part for share, part in zip(row, given)) for row in shares()]


def ripple(t, amount, cycles=1.0, shift=0.0, lag=0.1, grow=0.25):
    """A wave that runs down an arm: one value for every bone after the first.

    `lag` and `grow` are for each fifth of the arm, as when it had five bones. With more
    bones each one turns less, so the arm bends as far in all.
    """
    where = places()
    part = 4.0 / max(len(where), 1)
    return Each(part * amount * (1 + grow * x) * wave(t, cycles, shift - lag * (x + 1)) for x in where)


def stops(first, last, *lengths):
    """The frame each part ends on, when parts this many frames long follow one another
    from `first`. None of them runs past `last`."""
    made, now = [], first
    for length in lengths:
        now = min(now + max(int(length), 0), last)
        made.append(now)
    return made


def turn(frame, frames, count, shift=0.0):
    """A loop of `frames` is cut into `count` turns, each starting on a whole frame and
    `shift` of a turn late. Returns how far into its turn `frame` is, and how long that
    turn is, in frames."""
    count = max(int(count), 1)
    starts = sorted({int(round((i + shift) * frames / count)) % frames for i in range(count)})
    for start, after in zip(starts, starts[1:] + [starts[0] + frames]):
        into = (frame - start) % frames
        if into < after - start:
            return into, after - start
    return frame % frames, frames


def arm_bone(k, j, side):
    return "arm%d_%d.%s" % (k, j, side)


def scatter(k, side):
    """A different moment for every arm, so they never move as one. In loops."""
    return ((k * 2 + (1 if side == "R" else 0)) * 0.618) % 1.0


def around(k, side):
    """Where the arm is round the body, from the front by his left: 0 to 1."""
    turn = AZIMUTH[k] / 360.0
    return turn if side == "L" else 1.0 - turn


# A swing is anticlockwise seen from above. Times this, it is toward the front, or away.
FRONT = {"L": -1.0, "R": 1.0}
AWAY = {"L": 1.0, "R": -1.0}
AHEAD = {k: math.cos(math.radians(a)) for k, a in AZIMUTH.items()}   # how much an arm points forward
ASIDE = {k: math.sin(math.radians(a)) for k, a in AZIMUTH.items()}   # and out to the side


# --- where the joints are -------------------------------------------------------------

def arm_thickness(u):
    """Half the arm's thickness, `u` of the way along (0 to 1)."""
    left = (1 - min(max(u, 0.0), 1.0)) ** SHAPE["arm_taper"]
    return SHAPE["arm_thin"] + (SHAPE["arm_thick"] - SHAPE["arm_thin"]) * left


def sucker_size(u):
    """How far across half a sucker is there, and how far it stands out from the arm."""
    across = SHAPE["suckers"] * arm_thickness(u)
    return across, 0.4 * across


def arm_profile(u):
    """How far out and how high the middle of an arm is, `u` of the way along (0 to 1)."""
    out = SHAPE["arm_start"] + (SHAPE["arm_reach"] - SHAPE["arm_start"]) * u
    # Lying down, it rests on its suckers.
    on_floor = arm_thickness(u) + sucker_size(u)[1] + 0.002
    at_body = arm_thickness(0.0) + sucker_size(0.0)[1] + 0.002
    fall = 1 - smooth(u / SHAPE["arm_lands"])
    return out, on_floor + (SHAPE["arm_height"] - at_body) * fall


def arm_direction(k, side):
    angle = math.radians(AZIMUTH[k])
    return Vector(((1 if side == "L" else -1) * math.sin(angle), -math.cos(angle), 0.0))


def arm_point(k, side, u):
    out, height = arm_profile(u)
    return arm_direction(k, side) * out + Vector((0, 0, height))


# The arms' rest shape, read off the rig itself (see measure): the poses then fit the rig
# even after its joints have been moved to fit another mesh.
ARM_REST = {}   # (k, side): how far above the floor each of the arm's bones points, in degrees
ARM_UP = {}     # (k, side): straight up, as the arm's first bone sees it


def joints_of(rig):
    """How many bones the arms of this rig have."""
    count = 0
    while arm_bone(1, count + 1, "L") in rig.data.bones:
        count += 1
    return count


def measure(rig):
    for k, side in ARMS:
        angles = []
        for j in range(1, joints() + 1):
            bone = rig.data.bones[arm_bone(k, j, side)]
            along = bone.tail_local - bone.head_local
            angles.append(math.degrees(math.atan2(along.z, math.hypot(along.x, along.y))))
        ARM_REST[(k, side)] = angles
        # The first bone points down a little, so "up" is tipped back from its own Z axis.
        # Swinging an arm round this keeps it at one height.
        first = rig.data.bones[arm_bone(k, 1, side)]
        ARM_UP[(k, side)] = first.matrix_local.to_3x3().inverted() @ Vector((0.0, 0.0, 1.0))


def bone_table():
    """Every bone: (name, head, tail, parent, connected, where its Z axis points, deforms)."""
    s = SHAPE
    forward, up = Vector((0, -1, 0)), Vector((0, 0, 1))
    bones = [
        ("root", (0, 0, 0), (0, 0, s["body_joint"]), None, False, forward, False),
        ("body", (0, 0, s["body_joint"]), (0, 0, s["head_joint"]), "root", True, forward, True),
        ("head", (0, 0, s["head_joint"]), (0, 0, s["top"]), "body", True, forward, True),
    ]
    for side, sign in (("L", 1), ("R", -1)):
        middle = Vector((sign * s["eye"][0], s["eye"][1], s["eye"][2]))
        bones.append(("eye" + side, middle, middle + Vector((0, -0.12, 0)), "head", False, up, True))
    for k, side in ARMS:
        across = up.cross(arm_direction(k, side)).normalized()
        for j in range(1, joints() + 1):
            head, tail = arm_point(k, side, (j - 1) / joints()), arm_point(k, side, j / joints())
            above = (tail - head).cross(across)
            if above.z < 0:
                above = -above
            parent = "body" if j == 1 else arm_bone(k, j - 1, side)
            bones.append((arm_bone(k, j, side), head, tail, parent, j > 1, above, True))
    return bones


# --- the stand-in body ----------------------------------------------------------------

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


def arm_weights(k, side, u):
    """Which bones a point `u` of the way along an arm follows: its own, and the ones either
    side, each less the further off its middle is. So the skin bends as a curve, not at the
    joints. Never more than four bones, which is all the app's renderer skins with."""
    count = joints()
    at = min(max(u, 0.0), 1.0) * count          # counted in bones
    reach = 0.5 + 2.0 * SHAPE["arm_blend"]      # how far from its middle a bone still has a say
    found = {}
    for index in range(-1, count):              # the one before the first is the body
        off = abs(at - (index + 0.5)) / reach
        if off < 1.0:
            found["body" if index < 0 else arm_bone(k, index + 1, side)] = (1 - off * off) ** 2
    if not found:
        return {arm_bone(k, min(int(at), count - 1) + 1, side): 1.0}
    most = sorted(found.items(), key=lambda item: -item[1])[:4]
    total = sum(share for _, share in most)
    return {bone: share / total for bone, share in most}


def build_mesh():
    """One mesh: the mantle, eight arms, two eyes. Returns it and each vertex's weights."""
    s = SHAPE
    bm = bmesh.new()
    weights = {}
    faced = set()   # faces already turned the right way out: an open shape is not left to Blender
    SKIN, UNDER, EYE, PUPIL = 0, 1, 2, 3

    def ball(centre, size, slot, weigh, segments=24, rings=14):
        made = bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=1.0)
        faces = set()
        for v in made["verts"]:
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(centre)
            weights[v] = weigh(v.co)
            faces.update(v.link_faces)
        for f in faces:
            f.material_index = slot
            f.smooth = True

    def mantle(co):
        upper = smooth((co.z - 0.30) / 0.28)
        return {"body": 1 - upper, "head": upper}

    ball((0, 0, s["mantle_middle"]), s["mantle_size"], SKIN, mantle, 32, 20)

    def frame_at(k, side, u):
        """The middle of an arm at `u`, and which way is along it, across it and above it."""
        across = Vector((0, 0, 1)).cross(arm_direction(k, side)).normalized()
        ahead = (arm_point(k, side, min(u + 0.01, 1.0)) - arm_point(k, side, max(u - 0.01, 0.0))).normalized()
        above = ahead.cross(across)
        if above.z < 0:
            above = -above
        return arm_point(k, side, u), ahead, across, above

    def tube(k, side, around_count=14, cap=4):
        stations = joints() * s["arm_rings"]
        rings = []

        def ring(centre, across, above, size, shares):
            made = []
            for step in range(around_count):
                angle = TAU * step / around_count
                v = bm.verts.new(centre + size * (math.cos(angle) * across + math.sin(angle) * above))
                weights[v] = shares
                made.append(v)
            rings.append(made)

        for i in range(stations + 1):
            u = i / stations
            centre, ahead, across, above = frame_at(k, side, u)
            ring(centre, across, above, arm_thickness(u), arm_weights(k, side, u))
        # A round end, past the last joint.
        end, last = arm_thickness(1.0), arm_weights(k, side, 1.0)
        for i in range(1, cap):
            angle = 0.25 * TAU * i / cap
            ring(centre + ahead * end * math.sin(angle), across, above, end * math.cos(angle), last)
        tip = bm.verts.new(centre + ahead * end)
        weights[tip] = last
        for i in range(len(rings) - 1):
            for step in range(around_count):
                after = (step + 1) % around_count
                face = bm.faces.new((rings[i][step], rings[i][after], rings[i + 1][after], rings[i + 1][step]))
                # The underside is paler, so a lifted or curled arm shows up against the body.
                under = math.sin(TAU * (step + 0.5) / around_count) < -0.6
                face.material_index = UNDER if under else SKIN
                face.smooth = True
        for step in range(around_count):
            face = bm.faces.new((rings[-1][step], rings[-1][(step + 1) % around_count], tip))
            face.material_index = SKIN
            face.smooth = True

    def suckers(k, side, first=0.2, last=0.97, gap=2.3, around_count=8):
        """A row of them along the underside, each a low ring with a dip in its middle. A
        sucker follows the bones under its middle whole, so it rides the arm and keeps its
        shape."""
        if s["suckers"] <= 0:
            return
        u = first
        while u < last:
            centre, ahead, across, above = frame_at(k, side, u)
            size, height = sucker_size(u)
            shares = arm_weights(k, side, u)
            foot = centre - above * (arm_thickness(u) - 0.15 * height)   # a little way into the arm
            rim, lip = [], []
            for step in range(around_count):
                angle = TAU * step / around_count
                out = math.cos(angle) * across + math.sin(angle) * ahead
                rim.append(bm.verts.new(foot + size * out))
                lip.append(bm.verts.new(foot + 0.62 * size * out - above * 1.15 * height))
            cup = bm.verts.new(foot - above * 0.45 * height)
            for v in rim + lip + [cup]:
                weights[v] = shares
            for step in range(around_count):
                after = (step + 1) % around_count
                side_face = bm.faces.new((rim[step], rim[after], lip[after], lip[step]))
                dip_face = bm.faces.new((lip[step], lip[after], cup))
                for face in (side_face, dip_face):
                    face.material_index = UNDER
                    face.smooth = True
                    face.normal_update()
                    if face.normal.dot(above) > 0:      # it is seen from under the arm
                        face.normal_flip()
                    faced.add(face)
            # The next one sits a little more than its own width further along.
            here = (arm_point(k, side, min(u + 0.01, 1.0)) - arm_point(k, side, u - 0.01)).length / 0.02
            u += gap * size / here

    for k, side in ARMS:
        tube(k, side)
        suckers(k, side)

    for side, sign in (("L", 1), ("R", -1)):
        bone = "eye" + side
        middle = Vector((sign * s["eye"][0], s["eye"][1], s["eye"][2]))
        size = s["eye_size"]
        only = lambda co, bone=bone: {bone: 1.0}
        ball(middle, (size, size, size), EYE, only, 20, 12)
        # The pupil and its glint sit on the front of the ball, so a turned eye can be seen.
        ball(middle + Vector((0, -size * 0.8, 0)), (size * 0.58, size * 0.36, size * 0.64), PUPIL, only, 16, 10)
        ball(middle + Vector((sign * size * 0.22, -size * 1.12, size * 0.26)),
             (size * 0.17, size * 0.1, size * 0.17), EYE, only, 10, 6)

    bmesh.ops.recalc_face_normals(bm, faces=[face for face in bm.faces if face not in faced])
    bm.verts.index_update()
    by_index = {v.index: shares for v, shares in weights.items()}

    mesh = bpy.data.meshes.new(STAND_IN)
    bm.to_mesh(mesh)
    bm.free()
    for name, colour in (("skin", AMBER), ("underside", PALE), ("eye", WHITE), ("pupil", DARK)):
        mesh.materials.append(material(name, colour))
    obj = bpy.data.objects.new(STAND_IN, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj, by_index


def build_rig():
    data = bpy.data.armatures.new(RIG)
    rig = bpy.data.objects.new(RIG, data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}
    for name, head, tail, parent, connected, z_axis, deforms in bone_table():
        bone = data.edit_bones.new(name)
        bone.head, bone.tail = head, tail
        bone.align_roll(z_axis)
        bone.use_deform = deforms
        if parent:
            bone.parent = made[parent]
            bone.use_connect = connected
        made[name] = bone
    bpy.ops.object.mode_set(mode="OBJECT")
    for bone in rig.pose.bones:
        bone.rotation_mode = "XYZ"
    return rig


def skin(obj, rig, weights):
    groups = {}
    for index, shares in weights.items():
        for bone, share in shares.items():
            if share <= 0:
                continue
            if bone not in groups:
                groups[bone] = obj.vertex_groups.new(name=bone)
            groups[bone].add([index], share, "REPLACE")
    obj.parent = rig
    modifier = obj.modifiers.new("Armature", "ARMATURE")
    modifier.object = rig


# --- a pose ----------------------------------------------------------------------------

REST = {"location": (0.0, 0.0, 0.0), "rotation_euler": (0.0, 0.0, 0.0), "scale": (1.0, 1.0, 1.0)}


def arm_at_rest():
    # "floor" is how far the arm is lifted only to stay on the floor while the body leans.
    return {"lift": 0.0, "sweep": 0.0, "twist": 0.0, "long": 1.0, "firm": 0.0, "floor": 0.0,
            "curl": [0.0] * (joints() - 1), "wag": [0.0] * (joints() - 1)}


class Pose:
    """What some of the bones do at one moment. A bone that is not named is at rest.

    Everything adds up: lean him, then lift an arm, and the arm has both.

    `how` is how he gets into this pose from the one before, where poses follow one
    another (see `between`): "smooth", "straight", "settle", "gather" or "jump".
    """

    def __init__(self, how="smooth"):
        self.bones = {}   # the upright bones and the eyes: {bone: {channel: (x, y, z)}}
        self.arms = {}    # the arms, in the words of arm() below, until they are keyed
        self.how = how
        self.lands = None   # "hit" or "tap", when something lands in this pose (see land)

    def land(self, kind):
        """Says that something lands in this pose: "hit" for a big one, "tap" for a light
        one. The frame gets a pose marker of that name, and the app puts its screen
        effects on it. Where both land on one frame, it is a hit."""
        if kind == "hit" or self.lands is None:
            self.lands = kind

    def take(self, other):
        """Adds another pose to this one."""
        for bone, channels in other.bones.items():
            for path, values in channels.items():
                self.add(bone, path, values)
        for (k, side), arm in other.arms.items():
            self.arm(k, side, lift=arm["lift"], sweep=arm["sweep"], twist=arm["twist"], long=arm["long"],
                     firm=arm["firm"], curl=Each(arm["curl"]), wag=Each(arm["wag"]))
            self.arms[(k, side)]["floor"] += arm["floor"]
        if other.lands:
            self.land(other.lands)

    def add(self, bone, path, values):
        channels = self.bones.setdefault(bone, {})
        if path == "scale":
            now = channels.get(path, (1.0, 1.0, 1.0))
            channels[path] = tuple(a * b for a, b in zip(now, values))
        else:
            now = channels.get(path, (0.0, 0.0, 0.0))
            channels[path] = tuple(a + b for a, b in zip(now, values))

    # The upright bones: root, body, head.

    def move(self, left=0.0, up=0.0, forward=0.0, bone="root"):
        self.add(bone, "location", (left, up, forward))

    def turn(self, bone, forward=0.0, left=0.0, around=0.0):
        """Tips the bone toward you, or to his left, or turns it round to his left. Degrees."""
        self.add(bone, "rotation_euler", (math.radians(forward), math.radians(around), math.radians(-left)))

    def size(self, bone, wide=1.0, tall=1.0):
        self.add(bone, "scale", (wide, tall, wide))

    def lean(self, forward=0.0, left=0.0):
        """Tips the body, and moves the arms so they stay on the floor."""
        self.turn("body", forward=forward, left=left)
        for k, side in ARMS:
            drop = forward * AHEAD[k] + left * ASIDE[k] * (1 if side == "L" else -1)
            self.arm(k, side, lift=drop * (LEAN_LOW if drop > 0 else LEAN_HIGH))
            self.arms[(k, side)]["floor"] += drop * (LEAN_LOW if drop > 0 else LEAN_HIGH)

    def eyes(self, open=1.0, big=1.0, left=1.0, right=1.0):
        """`open` flattens them (0 is shut), `big` grows them. `left` and `right` grow one alone."""
        for bone, own in (("eyeL", left), ("eyeR", right)):
            self.add(bone, "scale", (big * own, 1.0, big * own * open))

    # The arms.

    def arm(self, k, side, lift=0.0, curl=0.0, sweep=0.0, wag=0.0, twist=0.0, long=1.0, firm=0.0):
        """Adds to one arm. Degrees.

        lift   the bone at the body, up
        curl   the bones after it, up: one number, or four (see `spread`)
        sweep  the whole arm round the body, wherever it is lifted to (anticlockwise seen from above)
        wag    the bones after the first, from side to side: one number, or four
        twist  the bone at the body, about its own length
        long   draws the whole arm out along its length, and thins it to match: a smear.
               1 is not at all. Best on an arm held straight, for a frame or two.
        firm   1 when the arm is to be exactly here, with no trailing: a strike, and the hit
        """
        now = self.arms.setdefault((k, side), arm_at_rest())
        now["lift"] += lift
        now["sweep"] += sweep
        now["twist"] += twist
        now["long"] *= long
        now["firm"] = max(now["firm"], firm)
        now["curl"] = [a + b for a, b in zip(now["curl"], spread(curl))]
        now["wag"] = [a + b for a, b in zip(now["wag"], spread(wag))]

    def point(self, k, side, up, amount=1.0, tips=0.0, sweep=0.0):
        """Holds an arm out straight, pointing `up` degrees above the floor. Raised high, a
        front arm also swings clear of his face (FACE_CLEAR).

        amount  0 leaves it at rest, 1 is all the way
        tips    how far the end of it curls up past straight: one number, or four
        """
        extra = four(tips) if isinstance(tips, (list, tuple)) else [0.0, 0.0, tips, tips]
        clear = AWAY[side] * FACE_CLEAR[k] * smooth((up - RAISED_FROM) / (RAISED_TO - RAISED_FROM))
        self.arm(k, side, lift=amount * (up - ARM_REST[(k, side)][0]), curl=[amount * value for value in extra],
                 sweep=amount * (sweep + clear))
        self.straighten(k, side, amount)

    def straighten(self, k, side, amount=1.0):
        """Takes the arm's own curve out of it: 0 leaves it, 1 makes it straight."""
        rest = ARM_REST[(k, side)]
        self.arm(k, side, curl=Each(amount * (rest[i] - rest[i + 1]) for i in range(len(rest) - 1)))

    def channels(self):
        """Every bone's keys for this pose: {bone: {channel: (x, y, z)}}."""
        made = {bone: dict(channels) for bone, channels in self.bones.items()}
        for (k, side), arm in self.arms.items():
            # The bone at the body: twist, then lift, then swing round the upright. Blender
            # wants that as one XYZ Euler, so it is worked out as a matrix and read back.
            turn = (Matrix.Rotation(math.radians(arm["sweep"]), 3, ARM_UP[(k, side)])
                    @ Matrix.Rotation(math.radians(arm["lift"]), 3, "X")
                    @ Matrix.Rotation(math.radians(arm["twist"]), 3, "Y")).to_euler("XYZ")
            made[arm_bone(k, 1, side)] = {"rotation_euler": tuple(turn)}
            if abs(arm["long"] - 1.0) > 1e-6:
                # The bones after it take their size from it, so the whole arm is drawn out.
                thin = 1.0 / math.sqrt(max(arm["long"], 0.05))
                made[arm_bone(k, 1, side)]["scale"] = (thin, arm["long"], thin)
            for i in range(joints() - 1):
                made[arm_bone(k, i + 2, side)] = {
                    "rotation_euler": (math.radians(arm["curl"][i]), 0.0, math.radians(arm["wag"][i]))}
        return made


# --- poses that follow one another -------------------------------------------------------
#
# A hit is drawn pose to pose: a wind-up that is held, the strike in a frame or two, the
# hit, a spring back past the pose, and a hold. `between` gives the pose at any moment
# from such a list, and each pose says how it is reached.

EASE = {
    "smooth": smooth,                           # slow out of the last pose and slow into this one
    "straight": lambda x: x,                    # at one speed all the way: a snap, when it is a frame or two
    "settle": lambda x: 1 - (1 - x) ** 3,       # fast out of the last pose and slow into this one
    "gather": lambda x: x ** 3,                 # slow out of the last pose and fast into this one
    "jump": lambda x: 1.0 if x >= 1 else 0.0,   # the last pose is held, then this one is there
}


def mixed(a, b, share):
    """The pose `share` of the way from one pose to another."""
    made = Pose(b.how)
    for bone in set(a.bones) | set(b.bones):
        for path in set(a.bones.get(bone, {})) | set(b.bones.get(bone, {})):
            start, end = a.bones.get(bone, {}).get(path, REST[path]), b.bones.get(bone, {}).get(path, REST[path])
            made.bones.setdefault(bone, {})[path] = tuple(x + (y - x) * share for x, y in zip(start, end))
    for arm in set(a.arms) | set(b.arms):
        start, end = a.arms.get(arm) or arm_at_rest(), b.arms.get(arm) or arm_at_rest()
        now = {key: start[key] + (end[key] - start[key]) * share
               for key in ("lift", "sweep", "twist", "long", "floor")}
        now["curl"] = [x + (y - x) * share for x, y in zip(start["curl"], end["curl"])]
        now["wag"] = [x + (y - x) * share for x, y in zip(start["wag"], end["wag"])]
        now["firm"] = end["firm"]       # an arm on its way into a firm pose is firm all the way there
        made.arms[arm] = now
    return made


def between(keys, frame):
    """The pose at `frame`, which need not be a whole one, from {frame: Pose}. On a frame
    that has a pose it is that pose itself, so do not change what comes back."""
    frame = round(frame, 6)
    frames = sorted(keys)
    if frame <= frames[0]:
        return keys[frames[0]]
    for before, after in zip(frames, frames[1:]):
        if frame < after:
            if frame == before:
                return keys[before]
            return mixed(keys[before], keys[after], EASE[keys[after].how]((frame - before) / (after - before)))
    return keys[frames[-1]]


# How the dragging is worked out (see `trailing`). A bone follows where it should point
# on a spring. With CATCH_UP at 2.5 a spring `trail` frames slow has all but caught up
# after `trail` frames. The springs are stepped SPRING_STEPS times a frame, so a strike
# that takes one frame is still followed.
CATCH_UP = 2.5
SPRING_STEPS = 4


def trailing(poses, trail, past, loops):
    """Makes the arms drag. `poses` is the pose on every frame, one after another. The same
    come back, with the bones after the first of each arm arriving late, the tip latest
    (about `trail` frames), swinging `past` of the way beyond and settling.

    Each bone is held to where it points, not to how its joint is bent. So when an arm is
    thrown up its end is left behind and whips after it. A bone cannot swing under where
    it lies on the floor, or under where the pose wants it if that is lower: it bounces
    off the floor instead. An arm that is `firm` in a pose is exactly there, and leaves it
    at the speed it came in at: that is what makes the tips bounce after a hit.

    A loop is run round three times so that it joins up. A clip that plays once is eased
    onto its last pose over its last `trail` frames.
    """
    count = joints() - 1
    if trail <= 0 or count < 1 or len(poses) < 2:
        return poses
    past = min(max(past, 0.0), 0.95)
    damp = 1.0 if past < 0.01 else -math.log(past) / math.hypot(math.pi, math.log(past))
    parts = SPRING_STEPS
    h = 1.0 / parts
    springs = []                                # for each bone: how its spring steps on by `h`
    for i in range(count):
        quick = CATCH_UP / (trail * (i + 1) / count)    # the tip is the slowest
        if damp < 1.0:
            ring = quick * math.sqrt(1 - damp * damp)
            fade, c, s = math.exp(-damp * quick * h), math.cos(ring * h), math.sin(ring * h)
            lean = damp * quick / ring
            springs.append((fade * (c + lean * s), fade * s / ring,
                            -fade * quick * quick / ring * s, fade * (c - lean * s)))
        else:
            fade = math.exp(-quick * h)
            springs.append((fade * (1 + quick * h), fade * h, -fade * quick * quick * h, fade * (1 - quick * h)))

    def aims(pose, arm):
        """Where each bone after the first points: up from its rest, and round from it."""
        now = pose.arms.get(arm) or arm_at_rest()
        up, across, ups, rounds = now["lift"], now["sweep"], [], []
        for curl, wag in zip(now["curl"], now["wag"]):
            up, across = up + curl, across + wag
            ups.append(up)
            rounds.append(across)
        return ups, rounds, now["firm"], now["floor"]

    made = [copy.deepcopy(pose) for pose in poses]
    total = len(poses)
    for arm in sorted({arm for pose in poses for arm in pose.arms}):
        aim = [aims(pose, arm) for pose in poses]
        where, speeds = [list(aim[0][0]), list(aim[0][1])], [[0.0] * count, [0.0] * count]
        for lap in range(3 if loops else 1):
            for frame in range(total):
                if lap == (2 if loops else 0):
                    ups, rounds = list(where[0]), list(where[1])
                    if not loops and frame > total - 1 - trail:      # eased onto the last pose
                        home = smooth((frame - (total - 1 - trail)) / trail)
                        ups = [x + (goal - x) * home for x, goal in zip(ups, aim[frame][0])]
                        rounds = [x + (goal - x) * home for x, goal in zip(rounds, aim[frame][1])]
                    now = made[frame].arms.setdefault(arm, arm_at_rest())
                    now["curl"] = [ups[i] - (ups[i - 1] if i else now["lift"]) for i in range(count)]
                    now["wag"] = [rounds[i] - (rounds[i - 1] if i else now["sweep"]) for i in range(count)]
                here = aim[frame]
                there = aim[(frame + 1) % total] if loops else aim[min(frame + 1, total - 1)]
                firm = there[2]
                for part in range(1, parts + 1):
                    for way in (0, 1):
                        place, speed = where[way], speeds[way]
                        for i in range(count):
                            goal = here[way][i] + (there[way][i] - here[way][i]) * part / parts
                            a, b, c, d = springs[i]
                            off = place[i] - goal
                            place[i], speed[i] = goal + a * off + b * speed[i], c * off + d * speed[i]
                            if firm > 0:
                                place[i] += firm * (goal - place[i])
                                speed[i] += firm * (there[way][i] - here[way][i] - speed[i])
                            floor = min(here[3] + (there[3] - here[3]) * part / parts, goal)
                            if way == 0 and place[i] < floor:
                                place[i] = floor
                                if speed[i] < 0:
                                    speed[i] = -past * speed[i]
    return made


# --- the loops: each says what the pose is, `t` of the way through (0 to 1) ----------------

def clip_idle(t, n):
    p = Pose()
    puff = n["breath"] * wave(t)
    p.size("head", wide=1 + puff, tall=1 - puff)
    p.turn("head", left=n["head_sway"] * wave(t, shift=0.15))
    for k, side in ARMS:
        own = scatter(k, side)
        tips = [n["tip_lift"] * (0.5 + 0.5 * wave(t, shift=own + 0.3 - 0.1 * i)) for i in range(2)]
        p.arm(k, side,
              sweep=0.5 * n["arm_sway"] * wave(t, shift=own),
              wag=ripple(t, n["arm_sway"], shift=own, lag=n["lag"]),
              curl=[0.0, 0.0] + tips)
    return p


def clip_sleep(t, n):
    p = Pose()
    puff = n["breath"] * wave(t)
    p.size("head", wide=1 + 0.6 * n["sink"] + puff, tall=1 - n["sink"] - puff)
    p.turn("head", forward=n["droop"], left=n["tilt"])
    p.eyes(open=n["eyes"])
    for k, side in ARMS:
        own = scatter(k, side)
        way = 1.0 if own > 0.5 else -1.0
        p.arm(k, side, sweep=way * n["sprawl"] * (0.4 + own), wag=way * 5.0)
        p.arm(k, side, wag=ripple(t, n["drift"], shift=own, lag=0.08))
    return p


def clip_work(t, n):
    p = Pose()
    p.lean(forward=n["lean"])
    p.turn("head", forward=n["nod"] * wave(t, n["taps"]))
    turn = {(1, "L"): 0.0, (1, "R"): 0.5, (2, "L"): 0.25, (2, "R"): 0.75}
    for k, side in ARMS:
        if k <= 2:
            beat = wave(t, n["taps"], turn[(k, side)])
            late = wave(t, n["taps"], turn[(k, side)] - 0.1)
            sweep = FRONT[side] * n["reach"] if k == 2 else 0.0
            p.point(k, side, up=n["hold"] + n["tap"] * beat, sweep=sweep,
                    tips=[0.0, -0.3 * n["droop"], -n["droop"], -n["droop"] - n["tap"] * late])
        else:
            p.arm(k, side, wag=ripple(t, n["sway"], shift=scatter(k, side)))
    return p


def clip_think(t, n):
    p = Pose()
    p.turn("head", left=n["tilt"] + 1.5 * wave(t), forward=-n["look_up"])
    beat = wave(t, n["taps"])
    curl = [value + (n["tap"] * beat if i >= 2 else 0.0) for i, value in enumerate(n["curl"])]
    p.arm(1, "L", lift=n["lift"], curl=curl, sweep=FRONT["L"] * n["across"])
    for k, side in ARMS:
        if (k, side) != (1, "L"):
            p.arm(k, side, wag=ripple(t, n["sway"], shift=scatter(k, side)))
    return p


def clip_alert(t, n):
    p = Pose()
    air = abs(wave(t, n["hops"] / 2))   # 0 on the floor, 1 at the top
    p.move(up=n["hop"] * air)
    p.size("head", tall=1 + n["stretch"] * (air - 0.4), wide=1 - 0.5 * n["stretch"] * (air - 0.4))
    for k, side in ARMS:
        if k <= 2:
            own = 0.25 * k + (0.5 if side == "R" else 0.0)
            p.point(k, side, up=n["up"], tips=n["tips"])
            swing = n["wave"] * wave(t, n["waves"], own)
            if k == 1:
                # The front pair waves outward only, so it never crosses his eyes.
                swing = AWAY[side] * n["wave"] * (1 + wave(t, n["waves"], own))
            p.arm(k, side, sweep=swing, wag=ripple(t, 0.5 * n["wave"], n["waves"], own, lag=0.12))
        else:
            p.arm(k, side, lift=-n["hang"] * air)
    return p


def clip_error(t, n):
    p = Pose()
    p.move(left=n["rattle"] * wave(t, n["shakes"]))
    p.turn("head", around=n["shake"] * wave(t, n["shakes"], 0.1), forward=-4.0)
    for k, side in ARMS:
        own = scatter(k, side)
        beats = 2 if (k + (1 if side == "R" else 0)) % 2 else 3
        p.arm(k, side,
              lift=n["lift"] * (0.75 + 0.25 * wave(t, beats, own)),
              sweep=0.5 * n["flail"] * wave(t, beats, own + 0.2),
              wag=ripple(t, n["flail"], beats, own, lag=0.14),
              curl=ripple(t, 0.5 * n["flail"], beats, own + 0.25, lag=0.14))
    return p


def clip_celebrate(t, n):
    p = Pose()
    air = 0.5 - 0.5 * math.cos(TAU * t)                    # 0 on the floor, 1 at the top
    late = 0.5 - 0.5 * math.cos(TAU * (t - n["lag"]))      # the arms follow the body
    p.move(up=n["hop"] * air)
    p.size("head", tall=1 + n["stretch"] * (2 * air - 1), wide=1 - 0.5 * n["stretch"] * (2 * air - 1))
    for k, side in ARMS:
        p.point(k, side, up=n["up"], amount=n["low"] + (1 - n["low"]) * late, tips=n["tips"])
        p.arm(k, side, wag=ripple(t, n["wiggle"], 3, scatter(k, side), lag=0.15))
    return p


def clip_dizzy(t, n):
    p = Pose()
    p.move(left=n["drift"] * wave(t, shift=0.25), forward=n["drift"] * wave(t))
    p.lean(forward=n["body"] * wave(t, shift=0.25), left=n["body"] * wave(t))
    p.turn("head", forward=n["wobble"] * wave(t, shift=0.15), left=n["wobble"] * wave(t, shift=-0.1))
    p.eyes(left=1 + n["eyes"] * wave(t, 2), right=1 - n["eyes"] * wave(t, 2))
    for k, side in ARMS:
        own = -around(k, side)
        p.arm(k, side,
              lift=n["lift"] * (0.5 + 0.5 * wave(t, shift=own + 0.25)),
              sweep=0.6 * n["swirl"] * wave(t, shift=own),
              wag=ripple(t, n["swirl"], shift=own, lag=0.1))
    return p


def stepping(p, t, n, arms, lift, sharp=1.0):
    """The arms step one after another: up and forward, then down and back."""
    for k, side in arms:
        own = -(k - 1) * n["wave"] + (0.5 if side == "R" else 0.0)
        up = bump(t, 1, own, sharp)
        reach = -math.cos(TAU * (t + own))        # -1 behind, 1 in front
        p.arm(k, side,
              lift=lift * up,
              sweep=FRONT[side] * n["swing"] * (0.4 + 0.6 * ASIDE[k]) * reach,
              curl=[0.0, 0.0, -0.5 * n["drag"] * up, -n["drag"] * up])


def clip_walk(t, n):
    p = Pose()
    p.move(up=n["bob"] * (0.5 + 0.5 * wave(t, 2)))
    p.lean(left=n["rock"] * wave(t))
    stepping(p, t, n, ARMS, n["step"])
    return p


def clip_carry(t, n):
    p = Pose()
    dip = 0.5 + 0.5 * wave(t, 2)
    p.move(up=n["bob"] * (1 - dip))
    p.size("head", tall=1 - n["squash"] * dip, wide=1 + 0.5 * n["squash"] * dip)
    p.lean(left=n["rock"] * wave(t))
    for side in ("L", "R"):
        p.point(1, side, up=n["hold"] - n["sag"] * dip, tips=n["tips"])
    stepping(p, t, n, [arm for arm in ARMS if arm[0] > 1], n["step"])
    return p


def clip_watch(t, n):
    p = Pose()
    puff = n["breath"] * wave(t)
    p.move(up=n["tall"])
    p.size("head", tall=n["stretch"] + puff, wide=1 - 0.4 * (n["stretch"] - 1) - puff)
    p.eyes(big=n["eyes"])
    for k, side in ARMS:
        p.arm(k, side, lift=-n["plant"])
    tap = n["tap"] * bump(t, n["taps"], sharp=2.0)
    p.arm(2, "R", curl=[0.0, 0.0, tap, tap])
    return p


def clip_suspicious(t, n):
    p = Pose()
    # No need to hold the arms to the floor here: rolled in, they are clear of it.
    p.turn("body", forward=n["lean"] + 1.5 * wave(t), left=n["side"])
    p.turn("head", left=-n["tilt"], around=n["peer"] * wave(t, shift=0.25))
    p.eyes(open=n["squint"])
    for k, side in ARMS:
        p.arm(k, side, lift=n["lift"], curl=n["curl"] + n["stir"] * wave(t, shift=scatter(k, side)),
              sweep=AWAY[side] * n["apart"] if k == 1 else 0.0)
    return p


def smears(keys, start, end, arms, long):
    """Puts a pose on every frame between two of `keys`, on the straight way from the one
    to the other, with these arms drawn out and firm: the smear before a hit. A strike of
    one frame has no frame between, and so no smear."""
    for frame in range(start + 1, end):
        pose = mixed(keys[start], keys[end], (frame - start) / (end - start))
        pose.how = "straight"
        for k, side in arms:
            pose.arm(k, side, long=long, firm=1.0)
        keys[frame] = pose


def jab(n, side, length):
    """One jab of one front arm, from cocked round to cocked again: {frame: Pose}, with the
    frames counted from 0. He nods into it, and the arms that are not jabbing jump.

    Cocked, the arm is bent at the elbow: it leaves the body low, clear of his face, and
    its end points up. The jab straightens it out at you.
    """
    pulled, landed, stuck = stops(0, length - 1, n["pull"], n["strike"], n["stick"])
    elbow = n["cocked"] - n["jabbed"]

    def pose(how, bend, tips, out, nod=0.0, knock=0.0, firm=0.0):
        p = Pose(how)
        p.point(1, side, up=n["jabbed"], sweep=AWAY[side] * out,
                tips=[0.0, bend, n["whip"] * tips[0], n["whip"] * tips[1]])
        p.arm(1, side, firm=firm)
        p.turn("head", forward=n["nod"] * nod)
        p.size("head", tall=1 - n["knock"] * knock, wide=1 + 0.6 * n["knock"] * knock)
        for k, other in ARMS:
            if k > 1:
                p.arm(k, other, lift=n["flinch"] * knock)
        return p

    back, over = (0.6, 0.8), (-0.4, -0.8)       # the tip curled back, and snapped over
    keys = {    # where two fall on one frame the later one here wins: the start, then the hit
        pulled: pose("settle", elbow + n["back"], back, n["apart"], nod=-1.0),
        stuck: pose("settle", 0.0, over, n["aim"], nod=1.0),
        length: pose("smooth", elbow, back, n["apart"]),
        0: pose("smooth", elbow, back, n["apart"]),
        landed: pose("straight", 0.0, over, n["aim"], nod=1.0, knock=1.0, firm=1.0),
    }
    smears(keys, pulled, landed, [(1, side)], n["smear"])
    keys[landed].land("tap")
    return keys


def clip_scold(t, n):
    frames = int(round(n["seconds"] * FPS))
    p = Pose()
    p.lean(forward=n["lean"])
    for side, own in (("L", 0.0), ("R", 0.5)):
        into, length = turn(t * frames, frames, n["jabs"], own)
        p.take(between(jab(n, side, length), into))
    for k, side in ARMS:
        if k > 1:
            p.arm(k, side, sweep=AWAY[side] * n["brace"] * (1 if k == 2 else -1))
    return p


def stomp(n, group, length):
    """One stomp of half the arms, from planted round to planted again: {frame: Pose}, with
    the frames counted from 0. He rises with them and comes down with them, and the arms
    that are on the floor jump."""
    risen, hung, landed = stops(0, length - 1, n["rise"], n["hang"], n["strike"])
    even = max(min(landed + 1, length - 1), length // 2)    # when he is over the knock

    def pose(how, lift=0.0, reach=0.0, knock=0.0, firm=0.0):
        p = Pose(how)
        p.move(up=n["bob"] * lift)
        p.size("head", tall=1 - n["squash"] * knock, wide=1 + 0.5 * n["squash"] * knock)
        for k, side in ARMS:
            if (k + (1 if side == "R" else 0)) % 2 == group:
                # Lifted, a front arm swings clear of his face, as one held out does.
                swing = FRONT[side] * n["swing"] * (0.4 + 0.6 * ASIDE[k]) * reach
                p.arm(k, side, lift=n["stomp"] * lift, firm=firm,
                      sweep=swing + AWAY[side] * FACE_CLEAR[k] * lift,
                      curl=[0.0, 0.0, -0.5 * n["drag"] * lift, -n["drag"] * lift])
            else:
                p.arm(k, side, lift=n["flinch"] * knock)
        return p

    # It swings forward in the air and is dragged back along the floor: -1 behind, 1 in front.
    keys = {    # where two fall on one frame the later one here wins: the start, then the hit
        risen: pose("settle", lift=1.0, reach=2.0 * risen / max(hung, 1) - 1.0),
        hung: pose("smooth", lift=1.0, reach=1.0),
        even: pose("settle", reach=1.0 - 2.0 * (even - landed) / max(length - landed, 1)),
        length: pose("straight", reach=-1.0),
        0: pose("straight", reach=-1.0),
        landed: pose("straight", reach=1.0, knock=1.0, firm=1.0),
    }
    smears(keys, hung, landed, [arm for arm in ARMS if (arm[0] + (1 if arm[1] == "R" else 0)) % 2 == group],
           n["smear"])
    keys[landed].land("tap")
    return keys


def clip_march(t, n):
    frames = int(round(n["seconds"] * FPS))
    p = Pose()
    p.lean(forward=n["lean"], left=n["rock"] * wave(t))
    # Two groups, taking turns: every other arm round the body.
    for group, own in ((1, 0.0), (0, 0.5)):
        into, length = turn(t * frames, frames, 1, own)
        p.take(between(stomp(n, group, length), into))
    return p


def clip_close(t, n):
    frames = int(round(n["seconds"] * FPS))
    crouched, up, drawn, hit, sprung, pressed, held = stops(
        1, frames, n["dip"], n["wind"], n["hang"], n["strike"], n["recoil"], n["recoil"], n["stay"])
    slamming = [arm for arm in ARMS if arm[0] <= n["arms"]]

    def pose(how, raised=0.0, tall=0.0, lean=0.0, jolt=0.0, firm=0.0, eyes=1.0):
        """`raised` is how far up the arms are: 1 is all the way.
        `tall` is how much taller he is drawn: under 0 is a squash."""
        p = Pose(how)
        p.lean(forward=lean)
        p.size("head", tall=1 + tall, wide=1 - (0.4 if tall > 0 else 0.6) * tall)
        p.eyes(open=eyes)
        for k, side in ARMS:
            if (k, side) in slamming:
                # The front pair highest, each pair behind it lower, and all of them round
                # at his sides: from the front they spread like a wing, clear of his face.
                high = n["up"] - n["fan"] * (k - 1)
                clear = FACE_CLEAR[k] * smooth((high - RAISED_FROM) / (RAISED_TO - RAISED_FROM))
                p.point(k, side, up=high, amount=raised, tips=n["tips"],
                        sweep=AWAY[side] * n["open"] * (90.0 - AZIMUTH[k] - clear))
                p.arm(k, side, firm=firm)
            else:
                p.arm(k, side, lift=jolt)
        return p

    more = 1 + n["draw"]
    shut = dict(tall=-n["press"] * n["squash"], lean=n["press"] * n["lunge"], eyes=n["glare"])
    keys = {    # where two fall on one frame the later one here wins: the start, then the hit
        crouched: pose("smooth", tall=-n["crouch"]),
        up: pose("settle", raised=1.0, tall=n["stretch"], lean=-n["rear"]),
        drawn: pose("straight", raised=1.0, tall=n["stretch"] * more, lean=-n["rear"] * more),
        sprung: pose("settle", tall=n["rebound"] * n["squash"], lean=n["press"] * n["lunge"], eyes=n["glare"]),
        pressed: pose("smooth", **shut),
        held: pose("smooth", **shut),
        frames + 1: pose("smooth"),
        1: pose("smooth"),
        hit: pose("straight", tall=-n["squash"], lean=n["lunge"], jolt=n["jolt"], firm=1.0, eyes=n["glare"]),
    }
    smears(keys, drawn, hit, slamming, n["smear"])
    keys[hit].land("hit")
    return between(keys, 1 + t * frames)


# --- the ones that play once: each gives its poses, frame by frame ---------------------------
#
# They key only the bones they move, and begin and end at rest: an empty Pose() is rest.

def once_gulp(n):
    a, b, c, d, e = n["at"]
    down, up, settle = Pose(), Pose(), Pose()
    down.size("head", tall=1 - n["squash"], wide=1 + 0.6 * n["squash"])
    up.size("head", tall=1 + n["stretch"], wide=1 - 0.5 * n["stretch"])
    settle.size("head", tall=1 - n["settle"], wide=1 + 0.6 * n["settle"])
    for k, side in ARMS:
        down.arm(k, side, curl=[0.0, 0.0, 0.6 * n["flick"], n["flick"]])
        up.arm(k, side, curl=[0.0, 0.0, 0.2 * n["flick"], 0.3 * n["flick"]])
    return {a: Pose(), b: down, c: up, d: settle, e: Pose()}


def once_blink(n):
    a, b, c = n["at"]
    shut = Pose()
    shut.eyes(open=n["shut"])
    return {a: Pose(), b: shut, c: Pose()}


def once_greet(n):
    frames = n["at"]
    k, side = n["arm"]
    keys = {frames[0]: Pose(), frames[-1]: Pose()}
    for index, frame in enumerate(frames[1:-1]):
        way = 1.0 if index % 2 == 0 else -1.0
        p = Pose()
        p.point(k, side, up=n["up"])
        # The end of the arm waves up and down in the arm's own plane. For a side arm that
        # is from side to side as you see him.
        p.arm(k, side, lift=0.25 * way * n["wave"],
              curl=[0.0, 0.5 * way * n["wave"], way * n["wave"], 0.6 * way * n["wave"]])
        p.turn("head", left=n["tilt"] * (1 if side == "L" else -1))
        keys[frame] = p
    return keys


def once_happy(n):
    a, b, c, d, e, f = n["at"]
    crouch, top, land, ease = Pose(), Pose(), Pose(), Pose()
    crouch.size("head", tall=1 - n["squash"], wide=1 + 0.6 * n["squash"])
    top.move(up=n["hop"])
    top.size("head", tall=1 + n["stretch"], wide=1 - 0.5 * n["stretch"])
    top.turn("head", left=n["wiggle"])
    land.size("head", tall=1 - 0.6 * n["squash"], wide=1 + 0.4 * n["squash"])
    land.turn("head", left=-n["wiggle"])
    ease.size("head", tall=1.03, wide=0.985)
    for k, side in ARMS:
        top.arm(k, side, lift=n["lift"], curl=[0.0, 0.25 * n["curl"], 0.7 * n["curl"], n["curl"]])
        land.arm(k, side, lift=0.3 * n["lift"], curl=[0.0, 0.1 * n["curl"], 0.9 * n["curl"], 0.6 * n["curl"]])
        ease.arm(k, side, curl=[0.0, 0.0, 0.3 * n["curl"], 0.35 * n["curl"]])
    return {a: Pose(), b: crouch, c: top, d: land, e: ease, f: Pose()}


def once_surprised(n):
    a, b, c, d, e, f, g = n["at"]

    def tall(how, amount, arms):
        p = Pose(how)
        p.size("head", tall=1 + amount * n["stretch"], wide=1 - 0.5 * amount * n["stretch"])
        p.turn("head", forward=-amount * n["back"])
        p.eyes(big=n["eyes"])
        for k, side in ARMS:
            p.arm(k, side, lift=arms * n["lift"])
            p.straighten(k, side, n["stiff"])
        return p

    ducked, down = Pose(), Pose()
    ducked.size("head", tall=1 - n["duck"], wide=1 + 0.6 * n["duck"])
    down.size("head", tall=0.97, wide=1.02)
    down.eyes(big=1 + 0.3 * (n["eyes"] - 1))
    for k, side in ARMS:
        down.arm(k, side, lift=0.15 * n["lift"])
    return {
        a: Pose(),
        b: ducked,
        c: tall("straight", 1 + n["over"], 1 + n["over"]),      # all the way and more, in the one frame
        d: tall("settle", 1.0, 1.0),
        e: tall("smooth", 0.7, 0.85),
        f: down,
        g: Pose(),
    }


def once_annoyed(n):
    a, b, c, d, e, f, g, h, i = n["at"]
    front = [arm for arm in ARMS if arm[0] == 1]

    def pose(how, left, way, up=0.0, jolt=0.0, firm=0.0):
        """`left` is how much of it is left (1 at the thump), `way` is which way his head
        is turned and whether he is squashed (1) or sprung back up (-1)."""
        p = Pose(how)
        p.turn("head", around=way * left * n["shake"])
        p.size("head", tall=1 - way * left * n["squash"], wide=1 + 0.6 * way * left * n["squash"])
        p.eyes(open=n["squint"] + (1 - n["squint"]) * (1 - left))
        for k, side in ARMS:
            p.arm(k, side, curl=[0.0, 0.0, left * n["bristle"], left * n["bristle"]])
            if (k, side) in front:
                p.point(k, side, up=n["thump"], amount=up, sweep=AWAY[side] * n["apart"])
                p.arm(k, side, firm=firm)
            else:
                p.arm(k, side, lift=jolt)
        return p

    keys = {
        a: Pose(),
        b: pose("settle", 1.0, -1.0, up=1.0),       # the arms up, his head turned away from the blow
        c: pose("smooth", 1.0, -1.0, up=1.0),
        d: pose("straight", 1.0, 1.0, jolt=n["jolt"], firm=1.0),
        e: pose("settle", n["fade"], -1.0),
        f: pose("smooth", n["fade"] ** 2, 1.0),
        g: pose("smooth", n["fade"] ** 3, -1.0),
        h: pose("smooth", n["fade"] ** 4, 1.0),
        i: Pose(),
    }
    smears(keys, c, d, front, n["smear"])
    keys[d].land("hit")
    return keys


def once_listening(n):
    a, b, c, d = n["at"]
    k, side = n["arm"]
    toward = 1 if side == "L" else -1
    keys = {a: Pose(), d: Pose()}
    for frame, more in ((b, 1.0), (c, 1.15)):
        p = Pose()
        p.turn("head", left=toward * n["tilt"] * more, forward=n["toward"])
        p.size("head", tall=1 + n["stretch"], wide=1 - 0.5 * n["stretch"])
        p.eyes(big=n["eyes"])
        p.arm(k, side, lift=n["lift"], curl=n["curl"] * more)
        keys[frame] = p
    return keys


def once_box(n):
    a, b, c, d, e, f = n["at"]

    def boxed(amount, eyes):
        p = Pose()
        p.size("head", tall=1 - n["flat"] * amount, wide=1 + n["wide"] * amount)
        p.eyes(open=eyes)
        for k, side in ARMS:
            p.arm(k, side, lift=n["lift"] * amount, curl=n["curl"] * amount)
        return p

    back = Pose()
    back.size("head", tall=1 + n["pop"], wide=1 - 0.5 * n["pop"])
    for k, side in ARMS:
        back.arm(k, side, lift=4.0)
    return {a: Pose(), b: boxed(0.8, n["eyes"]), c: boxed(1.0, n["eyes"]), d: boxed(0.96, n["eyes"]), e: back, f: Pose()}


def once_notice(n):
    a, b, c, d, e, f, g, h, i = n["at"]

    def flung(how, height, amount, shake, tall, eyes, firm=0.0):
        p = Pose(how)
        p.move(up=height)
        p.size("head", tall=tall, wide=1 - 0.5 * (tall - 1))
        p.eyes(big=eyes)
        for index, (k, side) in enumerate(ARMS):
            p.point(k, side, up=n["out"], amount=amount)
            p.arm(k, side, sweep=shake * (1 if index % 2 == 0 else -1), firm=firm)
        return p

    def crouch(how):
        p = Pose(how)
        p.size("head", tall=1 - n["crouch"], wide=1 + 0.6 * n["crouch"])
        for k, side in ARMS:
            p.arm(k, side, curl=[0.0, 0.0, 0.5 * n["tuck"], n["tuck"]])
        return p

    stretch = 1 + n["stretch"]
    keys = {
        a: Pose(),
        b: crouch("settle"),
        c: crouch("smooth"),                                    # held: he gathers himself
        d: flung("straight", n["jump"], 1.0, 0.0, stretch, n["eyes"]),
        e: flung("smooth", n["jump"], 1.04, n["shiver"], stretch, n["eyes"]),
        f: flung("smooth", 0.96 * n["jump"], 0.97, -n["shiver"], 1 + 0.8 * n["stretch"], n["eyes"]),
        g: flung("straight", 0.0, 0.12, 0.0, 1 - n["land"], 1 + 0.6 * (n["eyes"] - 1), firm=1.0),
        h: flung("settle", 0.0, 0.0, 0.0, 1.05, 1 + 0.3 * (n["eyes"] - 1)),
        i: Pose(),
    }
    smears(keys, f, g, ARMS, n["smear"])
    keys[g].land("hit")
    return keys


# --- turning poses into actions ---------------------------------------------------------

AROUND_A_HIT = 2    # frames either side of a hit that are keyed whatever "every" is


def landings(poses, first):
    """Where something lands: {"hit": [frames], "tap": [frames]}. `poses` is the pose on
    every frame from `first`."""
    found = {}
    for index, pose in enumerate(poses):
        if pose.lands:
            found.setdefault(pose.lands, []).append(first + index)
    return found


def loop_keys(name):
    """A loop's keys, the frames between on which only its arms are keyed (none: a loop
    is keyed whole) and its marks."""
    n = CLIPS[name]
    make = globals()["clip_" + name]
    frames = max(int(round(n["seconds"] * FPS)), 1)
    poses = [make(frame / frames, n) for frame in range(frames)]
    marks = landings(poses, 1)
    poses = trailing(poses, n.get("trail", 0.0), n.get("past", 0.0), True)
    wanted = set(range(0, frames, n.get("every", 2)))
    for hits in marks.values():
        for hit in hits:
            wanted.update((hit - 1 + step) % frames for step in range(-AROUND_A_HIT, AROUND_A_HIT + 1))
    keys = {1 + frame: poses[frame] for frame in sorted(wanted)}
    keys[1 + frames] = poses[0]     # the last frame is the first pose, so it loops
    for pose in keys.values():
        pose.how = "smooth"         # these are moments of one movement, not poses to go between
    return keys, {}, marks


def once_keys(name):
    """The same for a clip that plays once. Its poses are keyed whole. Where its arms
    trail, they are keyed on every frame between as well."""
    n = CLIPS[name]
    keys = globals()["once_" + name](n)
    first, last = min(keys), max(keys)
    marks = landings([keys.get(frame, Pose()) for frame in range(first, last + 1)], first)
    if n.get("trail", 0.0) <= 0:
        return keys, {}, marks
    every = [between(keys, frame) for frame in range(first, last + 1)]
    poses = trailing(every, n["trail"], n.get("past", 0.0), False)
    return ({frame: poses[frame - first] for frame in keys},
            {frame: poses[frame - first] for frame in range(first, last + 1) if frame not in keys}, marks)


def rest(rig):
    for bone in rig.pose.bones:
        bone.location = (0, 0, 0)
        bone.rotation_euler = (0, 0, 0)
        bone.scale = (1, 1, 1)


# How a curve runs from a key to the next one, for each way a pose can be reached.
CURVES = {
    "smooth": ("BEZIER", "AUTO"),
    "straight": ("LINEAR", "AUTO"),
    "settle": ("CUBIC", "EASE_OUT"),
    "gather": ("CUBIC", "EASE_IN"),
    "jump": ("CONSTANT", "AUTO"),
}


def curves_of(action):
    for layer in action.layers:
        for strip in layer.strips:
            for slot in action.slots:
                bag = strip.channelbag(slot)
                for curve in (bag.fcurves if bag else []):
                    yield curve


def make_action(rig, name, keys, loops, arms=None, marks=None):
    """`keys` is {frame: Pose}. A bone and channel named in any pose is keyed in every one.

    `arms` is more poses, for frames between those: only the arm bones are keyed there.
    `marks` is {"hit": [frames], "tap": [frames]}: each gets a pose marker on the action.

    A curve runs to its next key the way that key's pose says it is reached (`how`). Keys a
    frame apart are joined straight: nothing is rounded off between them.
    """
    how = {frame: pose.how for frame, pose in keys.items()}
    whole = set(keys)
    keys = {frame: pose.channels() for frame, pose in list((arms or {}).items()) + list(keys.items())}
    used = sorted({(bone, path) for pose in keys.values() for bone, channels in pose.items() for path in channels})
    old = bpy.data.actions.get(name)
    if old:
        bpy.data.actions.remove(old)
    rest(rig)
    made = bpy.data.actions.new(name)
    made.use_fake_user = True  # or Blender throws the action away when the file is saved
    rig.animation_data_create()
    rig.animation_data.action = made
    for frame in sorted(keys):
        pose = keys[frame]
        for bone_name, path in used:
            if frame not in whole and not bone_name.startswith("arm"):
                continue
            bone = rig.pose.bones[bone_name]
            setattr(bone, path, pose.get(bone_name, {}).get(path, REST[path]))
            bone.keyframe_insert(path, frame=frame)
    for curve in curves_of(made):
        points = curve.keyframe_points
        for point, after in zip(points, list(points)[1:]):
            close = after.co.x - point.co.x <= 1.0
            reached = "straight" if close else how.get(int(round(after.co.x)), "straight")
            point.interpolation, point.easing = CURVES[reached]
        if loops:
            # Mark every curve as one that comes round. Blender then shapes the first and
            # last keys as one, so the loop does not slow down where it joins.
            curve.modifiers.new("CYCLES")
        curve.update()
    for kind, frames in sorted((marks or {}).items()):
        for frame in frames:
            made.pose_markers.new(kind).frame = frame
    rig.animation_data.action = None
    rest(rig)
    return made


def build_actions(rig, names=None):
    for bone in rig.pose.bones:
        bone.rotation_mode = "XYZ"
    wanted = list(names) if names else list(LOOPS + ONCE)
    unknown = [name for name in wanted if name not in LOOPS + ONCE]
    if unknown:
        raise SystemExit("No such clip: " + ", ".join(unknown))
    marked = []
    for name in wanted:
        loops = name in LOOPS
        keys, arms, marks = loop_keys(name) if loops else once_keys(name)
        make_action(rig, name, keys, loops, arms, marks)
        for kind, frames in sorted(marks.items()):
            marked.append("%s %s %s" % (name, kind, ", ".join(str(frame) for frame in frames)))
    print("OCTOPUS marks:", "; ".join(marked) if marked else "none")
    return wanted


# --- the numbers file --------------------------------------------------------------------

def is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def is_list(value):
    return isinstance(value, (list, tuple)) and len(value) > 0 and all(is_number(v) for v in value)


def limits(clip, key, plain):
    """The lowest and highest a number may go, and whether it is a whole number."""
    whole = isinstance(plain, int)
    if (clip, key) in LIMITS:
        low, high = LIMITS[(clip, key)]
    elif key in LIMITS_FOR:
        low, high = LIMITS_FOR[key]
    elif key == "seconds":
        low, high = 0.2, 6.0
    elif key == "every":
        low, high = 1, 12
    elif whole:
        low, high = 1, max(8, 2 * plain)             # a count: taps, hops, jabs
    elif abs(plain) > 2.0:
        high = max(90.0, 2 * abs(plain))             # degrees
        low = -high if plain < 0 else 0.0
    elif abs(plain) > 0.3:
        low, high = 0.0, max(2.0, 2 * abs(plain))    # a share or a size, round about 1
    elif abs(plain) > 0.0:
        low, high = 0.0, max(0.5, 4 * abs(plain))    # a distance in his own height, or a small share
    else:
        low, high = 0.0, 1.0
    return low, high, whole


def fitted(clip, key, value):
    """A number from the file as this script can use it, or None when it cannot."""
    plain = PLAIN[clip].get(key)
    if is_number(plain) and is_number(value):
        low, high, whole = limits(clip, key, plain)
        held = min(max(value, low), high)
        return int(round(held)) if whole else float(held)
    if is_list(plain) and is_list(value) and len(value) == len(plain):
        made = tuple(int(round(v)) if isinstance(was, int) else float(v) for v, was in zip(value, plain))
        if key == "at" and (made[0] < 1 or any(b <= a for a, b in zip(made, made[1:]))):
            return None     # the frames of a clip that plays once: each after the one before
        return made
    return None


def numbers_file(blend_path):
    return os.path.splitext(blend_path)[0] + ".numbers.json"


def take_numbers(blend_path):
    """Lays the numbers in the file next to the .blend over the ones written in CLIPS."""
    path = numbers_file(blend_path) if blend_path else ""
    if not path or not os.path.exists(path):
        return
    try:
        with open(path, encoding="utf-8") as file:
            changed = json.load(file)
    except ValueError as error:
        raise SystemExit("%s could not be read: %s" % (path, error))
    if not isinstance(changed, dict):
        raise SystemExit("%s should hold the clips by name, each with its numbers." % path)
    for clip, entries in sorted(changed.items()):
        if clip not in PLAIN or not isinstance(entries, dict):
            print("OCTOPUS left alone: %s is not one of the clips" % clip)
            continue
        for key, value in sorted(entries.items()):
            made = fitted(clip, key, value) if key in PLAIN[clip] else None
            if made is None:
                print("OCTOPUS left alone: %s %s = %s does not fit" % (clip, key, json.dumps(value)))
            else:
                CLIPS[clip][key] = made
    print("OCTOPUS numbers from", path)


def read_comments():
    """What this script says about each clip and each number, from its own comments."""
    about, notes = {}, {}
    clip, waiting, inside = None, "", False
    with open(os.path.abspath(__file__), encoding="utf-8") as file:
        for line in file:
            if line.startswith("CLIPS = {"):
                inside = True
                continue
            if not inside:
                continue
            if line.startswith("}"):
                break
            start = re.match(r'    "(\w+)": \{', line)
            if start:
                clip = start.group(1)
                about[clip] = waiting
                waiting = ""
            elif line.startswith("    }"):
                clip, waiting = None, ""
            elif clip is None and line.strip().startswith("#"):
                said = line.strip().lstrip("#").strip()
                waiting = "" if said.startswith("---") else (waiting + " " + said).strip()
            elif clip is not None:
                code, _, said = line.partition("#")
                for key in re.findall(r'"(\w+)":', code):
                    notes[(clip, key)] = said.strip()
    return about, notes


# What the numbers that every clip has are for.
SHARED_NOTES = {
    "seconds": "how long one loop takes",
    "every": "how many frames apart the keys are: fewer are easier to move by hand",
    "at": "the frame of each pose: the last one ends it",
}


def write_numbers(out_path):
    """Every number of every clip: what it is now, what it is in this script, and its range."""
    about, notes = read_comments()
    clips = []
    for name in LOOPS + ONCE:
        rows = []
        for key, plain in PLAIN[name].items():
            row = {"key": key, "note": notes.get((name, key), "") or SHARED_NOTES.get(key, "")}
            if is_number(plain):
                low, high, whole = limits(name, key, plain)
                row.update(value=CLIPS[name][key], plain=plain, low=low, high=high, whole=whole)
            elif is_list(plain):
                row.update(values=list(CLIPS[name][key]), plains=list(plain),
                           whole=all(isinstance(v, int) for v in plain))
            else:
                row.update(fixed=", ".join(str(v) for v in plain) if isinstance(plain, (list, tuple)) else str(plain))
            rows.append(row)
        clips.append({"name": name, "loops": name in LOOPS, "about": about.get(name, ""), "numbers": rows})
    with open(out_path, "w", encoding="utf-8") as file:
        json.dump({"version": 1, "script": os.path.basename(__file__), "fps": FPS, "clips": clips}, file, indent=1)
    print("OCTOPUS numbers written to", out_path)


# --- running it ------------------------------------------------------------------------

def others_in(path):
    """The objects in a .blend on disk that this script did not make."""
    with bpy.data.libraries.load(path) as (found, _):
        return [name for name in found.objects if name not in (RIG, STAND_IN)]


def build(out_path):
    if os.path.exists(out_path):
        own = others_in(out_path)
        if own:
            raise SystemExit(
                "%s has things of your own in it (%s), and making it from nothing would lose them.\n"
                "To make only the animations again, open that file instead and end the command with: -- --actions\n"
                "To start over, move the file away first." % (out_path, ", ".join(own[:6])))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS

    obj, weights = build_mesh()
    rig = build_rig()
    skin(obj, rig, weights)
    measure(rig)
    build_actions(rig)

    scene.frame_start, scene.frame_end = 1, 49
    scene.frame_set(1)
    bpy.ops.wm.save_as_mainfile(filepath=out_path)
    print("OCTOPUS saved", out_path)
    print("OCTOPUS bones:", len(rig.data.bones), "actions:", ", ".join(sorted(a.name for a in bpy.data.actions)))
    print("OCTOPUS stand-in: %d points, %d bones to an arm" % (len(obj.data.vertices), joints()))


def again(names):
    rig = bpy.data.objects.get(RIG)
    if rig is None or rig.type != "ARMATURE":
        raise SystemExit('There is no armature called "%s" in this file.' % RIG)
    # The poses follow the rig that is there: one made when an arm had five bones still works.
    found = joints_of(rig)
    if found and found != joints():
        print("OCTOPUS this rig has %d bones to an arm, not %d: the clips are made for %d" % (found, joints(), found))
        SHAPE["arm_joints"] = found
    missing = [name for name, *_ in bone_table() if name not in rig.pose.bones]
    if missing:
        raise SystemExit("The rig has lost some bones: " + ", ".join(missing))
    measure(rig)
    made = build_actions(rig, names)
    print("OCTOPUS made again:", ", ".join(made))
    if bpy.app.background and bpy.data.filepath:
        bpy.ops.wm.save_mainfile()
        print("OCTOPUS saved", bpy.data.filepath)


if __name__ == "__main__":
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if arguments and arguments[0] == "--numbers":
        if len(arguments) < 2:
            raise SystemExit("Say where to write them: ... -- --numbers /path/to/out.json [/path/to/octopus.blend]")
        take_numbers(arguments[2] if len(arguments) > 2 else bpy.data.filepath)
        write_numbers(arguments[1])
    elif arguments and arguments[0] == "--actions":
        take_numbers(bpy.data.filepath)
        again(arguments[1:])
    elif arguments:
        take_numbers(arguments[0])
        build(arguments[0])
    elif bpy.data.objects.get(RIG):
        take_numbers(bpy.data.filepath)
        again([])   # run from Blender's Scripting tab in a file that has the rig
    else:
        raise SystemExit("Say where to save it: ... -P make_octopus.py -- /path/to/octopus.blend")
