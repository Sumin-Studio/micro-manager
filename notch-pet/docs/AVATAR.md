# The avatar boundary

Micro Manager draws its character through one protocol, `AvatarRenderer`
(`NotchBuddy/Sources/App/Avatar/AvatarRenderer.swift`). Nothing outside `Sources/App/Avatar/`
talks to Mochi's `BotEngine`. The island, the desk pet, the desktop companion, the agent pills,
the drop sequence, the Flow pill, the hub scene and the weekly share image all get a renderer
from `AvatarRegistry` and feed it the inputs below.

Three renderers exist:

| Kind (`avatarKind`) | File | What it is |
|---|---|---|
| `placeholder` (default) | `PlaceholderAvatar.swift` | The stand-in: an amber capsule with a dark visor and two eyes, drawn in code, expressive through springs. |
| `scene` | `SceneAvatar.swift` | The slot for the 3D octopus: SceneKit, showing the model exported from Blender. Reading the model and cutting it into clips is the `avatar/` package (AvatarKit), which has its own tests. Until a model is picked, a lit sphere stands in. |
| `legacyMochi` | `LegacyMochiAvatar.swift` | Upstream Coucou's Mochi, wrapped. Reference only: Mochi is © Louis Raillé and is not shipped as a default. |

Switch at runtime from Settings → Avatar, or:

```bash
defaults write studio.sumin.micromanager avatarKind placeholder   # or scene, legacyMochi
```

## States

`BotState` (CoucouKit/IslandTypes.swift) is the state machine. The island sets it from
`AppState.effectiveState = stateOverride ?? focusTask?.state ?? .idle`; agent hooks drive the task
state (HookServer.swift).

| State | Triggered by | Placeholder shows | 3D clip name |
|---|---|---|---|
| `idle` | nothing running | amber, slow breath, blinks, eyes follow the pointer | `idle` |
| `sleeping` | desktop companion after inactivity | eyes closed, breath slower | `sleep` |
| `working` | PreToolUse / PostToolUse | blue tint, breath off | `work` |
| `thinking` | UserPromptSubmit, chat in progress | violet tint | `think` |
| `searching` | web search tool | blue tint | `work` |
| `approval` | PermissionRequest hook | red tint, hop + shake | `alert` |
| `question` | AskUserQuestion hook | red tint, hop + shake | `alert` |
| `error` | StopFailure | red tint, shake | `error` |
| `finished` | Stop | green flash, hop | `celebrate` |
| `ratelimit` | Notification (rate limit) | red tint | `alert` |
| `dizzy` | three slaps | spiral eyes, wobble | `dizzy` |

### On the desk

Set by the desk pet while he tidies (`Sources/App/Desk/DeskAvatarCharacter.swift`).

| State | Triggered by | Placeholder shows | 3D clip name |
|---|---|---|---|
| `walking` | going to a file, coming home | amber, bounces and rocks as he steps, looks where he is going | `walk` |
| `carrying` | picking a file up and taking it to its folder | blue, slower and heavier steps, two arms up | `carry` |

The desk pet's other poses use states that already exist: called or waiting is `idle`, hearing
you is `idle` with the listening ring, planning is `thinking`, the bow at the end is `finished`.
Picking up adds `squash()` and putting down adds `blink()`.

### The manager

Set by the manager during a focus session (`Sources/App/Manager/`). To see one without a
session, play it from the hub (Avatar, click a state) or with a link:
`open micromanager://avatar/scolding`.

| State | Meant for | Placeholder shows | 3D clip name |
|---|---|---|---|
| `watching` | a focus session is on and all is well | amber, held still, wide eyes that sweep side to side, no blinking, a small red light blinking on his shoulder | `watch` |
| `suspicious` | you have drifted, not yet told off | orange, narrowed eyes, one brow low and one high, leans toward what he is looking at | `suspicious` |
| `scolding` | telling you off | red, angry brows, a hop and a shake every 0.75 s, a `!` above him | `scold` |
| `marching` | walking over to the window | red, angry brows, fast heavy steps, leans into the walk | `march` |
| `closing` | shutting the tab | red, angry brows, slams flat every 0.95 s, a `×` above him | `close` |
| `strolling` | walking the floor on the desk in a calm session | amber, an easy amble, small steps | `stroll` |
| `waiting` | arms crossed by your window after a close | orange, held still, no blinking | `wait` |

In `suspicious` and the three angry states his own colour shows even in the notch, where the
pill's colour normally covers the state's colour.

## The animation list

Everything the 3D character has to be able to play. Loops run for as long as the state lasts.

| Clip | Loop | Plays for | If the model has no such clip |
|---|---|---|---|
| `idle` | yes | `idle` | nothing plays |
| `sleep` | yes | `sleeping` | `idle` |
| `work` | yes | `working`, `searching` | `idle` |
| `think` | yes | `thinking` | `idle` |
| `alert` | yes | `approval`, `question`, `ratelimit` | `idle` |
| `error` | yes | `error` | `idle` |
| `celebrate` | yes | `finished` | `idle` |
| `dizzy` | yes | `dizzy` | `idle` |
| `walk` | yes | `walking` | `work` |
| `carry` | yes | `carrying` | `walk` |
| `watch` | yes | `watching` | `idle` |
| `suspicious` | yes | `suspicious` | `watch` |
| `scold` | yes | `scolding` | `alert` |
| `march` | yes | `marching` | `walk` |
| `close` | yes | `closing` | `alert` |
| `stroll` | yes | `strolling` | `walk` |
| `wait` | yes | `waiting` | `suspicious` |
| `gulp` | no | a file is dropped on him | the app squashes him |
| `blink` | no | every few seconds, and when asked | he does not blink |
| `greet` | no | the app starts | the app hops him |
| `happy` | no | the `happy`, `proud` and `love` emotes | the app hops him |
| `surprised` | no | the `surprised` emote | the app stretches him |
| `annoyed` | no | the `annoyed` emote, and a slap | the app shakes him |
| `listening` | no | he starts listening | the app leans him forward |
| `box` | no | turning into the box that swallows a file | nothing extra plays |
| `notice` | no | the manager catches you, just before he speaks | the app gives him a small jump |
| `emerge` | no | dropping out of the notch onto the desk. Made in place: the app moves him. A `hit` mark on the landing, and the fall takes that long | the app stretches him as he falls and squashes him as he lands |
| `retreat` | no | springing back up into the notch. Made in place. A `hit` mark on the take-off: he crouches that long before he goes. It can end off-screen, as the app hides him at the end | the app squashes him in the crouch and stretches him as he goes |
| `point` | no | "I'm watching you", at the start of a session. A `hit` mark on the point | the app winks him |
| `present` | no | holding up the report card at the end of a session. The card is a prop on his arm, scaled to 0 when not in use. A `hit` mark when it is up | the app hops him |

The same list is `ClipList` in `avatar/Sources/AvatarKit/ClipList.swift`. The Avatar page in
the hub shows, for the model in use, which of these it has and what plays for the rest.

**The app's own motion stands in, and then gets out of the way.** A hop, a shake or a squash
of the whole model is what the app does for a state or a gesture the model has no clip for.
As soon as the model has a clip of exactly that name, the app's motion for it stops and only
the clip plays. So `celebrate` in the model replaces the hop, it is not added to it. Two
things the app always does itself: the squash when he is poked, and the wider, flatter shape
he holds while he is the box (the `box` clip plays once on top of that, as he turns into it).

**His size on the desk.** A 160-point view, his body 96 of it (Simon chose 160 over 80 and
120). Try another without saving it with a launch argument, `-deskSize 120`. The gap he
leaves under a file and beside a folder grows with him, and so do his speeds.

**How fast he walks, and the bounce.** 420 points a second walking and 610 marching at 160
points, with no hop from the app: the bounce is in the walk clips, one per step, landing
with each foot. Simon found the first pace (520 and 760, and the app hopping him 7 points
about 11 times a second on top of the clip's own bob) too fast and bouncy, then 160 and 288
with no hop and a soft bob too slow and flat. Of three side by side (the first, 320 and 460
with 60% of the bounce, and the calm one) he picked between the first two: about 80% of
the first speed and bounce. Try others
with launch arguments, which are not saved: `-deskWalkSpeed`, `-deskMarchSpeed` (points a
second at 160) and `-deskHop` (points; the app's hop every 48 points). The clips' bounce
is `WALKS` in `make_cat_real.py` (build another with `--walk original` or `--walk calm`). He
goes at one steady pace with 0.2 s to speed up and slow down (`Show.along`). His legs are
short: for his feet not to glide at all he would go about 12 points a second, too slow to
cross a screen.

**Going to the close button.** When he marches to a window he is cross about, he goes to
its red close button (Simon: the idea is that he hits it). With Accessibility allowed, the
manager asks for the front window's close button (`ActivityWatcher.closeButton`); without,
it guesses 20 points in and 16 down from the window's top left. For a browser tab he still
bonks the window's button, and the tab is what goes. He stands so that his right paw, where
it comes down at `close`'s `hit`, lands on the button (`DeskAvatarCharacter.slamSpot`: 0.30
across and 0.35 up his view, measured from the model; `Show.march`). A window at the very
top or off the side of the screen: he keeps his body on screen and stands as near as he
can. A practice run has no window, so he goes to the middle of the screen.

**Facing left and right.** In `walk`, `carry` and `march` the app turns the whole model about
50 degrees toward where he is going, and back to face you when he stops. How far is "Turn
to walk" on the Studio page. So animate those
three facing the front, like every other clip. He is never mirrored.

**His eyes.** The app turns the two eye bones toward the pointer all the time. A clip that
keys an eye bone's rotation takes the eyes over for as long as it plays, so leave the eye
bones' rotation unkeyed unless that is what you want. In `watch` the app sweeps his eyes
from side to side itself.

## Emotes (layered on top of the state, time-limited)

`BotEmote`: `love`, `surprised`, `proud`, `wink`, `yawn`, `happy`, `annoyed`, `listening`.
Posted as `.triggerEmote` notifications (hover, drop, chat replies, update hints) or called
directly on the renderer by the desktop companion. Default duration 1.8 s.

## Gestures (one-shot)

| Call | When | Placeholder |
|---|---|---|
| `gulp()` | file dropped (`.botGulp`) | suck in: scaleX 1.14 / scaleY 0.82, mouth closes, two chews |
| `blink()` | hover, state changes | 0.16 s eyelid |
| `squash()` | poke | squash and stretch |
| `slap()` | click on the body | shake, annoyed; three in a row → dizzy |
| `greet()` | launch (`.botGreet`) | hop + blink |
| `doRoll(duration:turns:)` | hub scene, finished | hop |
| `enterListening()` / `exitListening(hadCommand:)` | voice | violet ring, lean in |

## Continuous inputs (set every frame by `AvatarHost.feedInputs`)

| Input | Meaning |
|---|---|
| `lookX`, `lookY` | pointer direction in −1…1, eyes and lean follow |
| `setMouthOpen(fraction)` | 0.20 while a file hovers over the island, else 0 |
| `animateMorph(to:duration:)` | 0 = creature, 1 = the box that swallows a file |
| `bodyColor` | integration pill colour or plan-usage colour, overrides the state tint (not in `suspicious`, `scolding`, `marching`, `closing`) |
| `setDancing(on)` | music playing |
| `setMood(MochiMood)` | how the Mac feels (CPU, memory); placeholder ignores it |
| `setListening(level:hasWords:)` | mic level 0…1 while listening |
| `setVoiceSubState` | none / listening / thinking / speaking |
| `setOutfit` | Mochi only (`supportsOutfits`) |

## Stills

Two canvases animate on their own timeline and ask the renderer for one pose per frame via
`drawStill(context:pose:)`: the drop sequence (`UploadCanvasView`) and, for Mochi only, the
launch greeting (`GreetingCanvasView`). `AvatarPose` carries position, radius, morph, mouth,
eye shape, look, scale, tilt and hop. For the 3D renderer the host overlays a native view
(`makeNativeView()`) and the still is skipped.

The 3D model itself shows in two places only: the notch and the desk. Everywhere small (the
agent pills, the state tiles on the Avatar page, the share image) the 3D renderer draws a
disc in the state's colour, so the model is never read for those.

## Making the 3D octopus

Everything here was run end to end: Blender 5.1, then the export script, then the app.
First on a throwaway test model (`avatar/blender/blob.blend`), then on the octopus's own
rig. What has not been tried is listed at the end.

### The rig that is already there

`avatar/blender/octopus.blend` holds the octopus's rig, a stand-in body and a first pass of
all 24 animations. A script makes it, `avatar/blender/make_octopus.py`, so it can be made
again from nothing. The rig and the animations are the point. The body is there to be
thrown away: the animations are on the bones, not on the mesh, so your own mesh on the
same rig moves the same way.

The rig is called `Octopus` and the stand-in mesh `OctopusStandIn`. There are 69 bones:

| Bone | What it is |
|---|---|
| `root` | everything. Move it up for a hop. It does not bend the mesh |
| `body` | the lower mantle, where the arms join |
| `head` | the upper mantle |
| `eyeL`, `eyeR` | each pivots in the middle of its eyeball |
| `arm1_1.L` to `arm1_8.L` | his front left arm, from the body out to the tip |
| `arm2_`, `arm3_`, `arm4_` | the next arms round to the back. `.R` is his right side |

- **Eight arms, eight bones each.** Arm 1 is the front pair and arm 4 the back pair. How
  many bones an arm has is one number, `SHAPE["arm_joints"]` in `make_octopus.py`. Change it
  and make the file from nothing: the rig, the stand-in's skin and every pose follow it.
  Eight was run through the export and the app. Other counts were not.
- **The stand-in's arms** are one smooth skin each, with eight suckers on the underside,
  so a bend can be judged. They are still there to be thrown away.
- **He faces the front view**, stands on the floor (Z = 0), is one unit tall, and his left
  is +X.
- **Every bone turns in XYZ Euler.** On an arm bone, X lifts it, Z swings it round and Y
  twists it. A pose that is the same on both sides has the same X and the opposite Y and
  Z, so Blender's X-mirror works.
- **Keys on bones only.** No shape keys, no IK, no constraints and no drivers, so there is
  nothing to bake. A blink is the eye bones scaling, and a smear is an arm's first bone
  scaled long and thin for one frame.
- **24 frames a second**, and every action has Fake User ticked.
- In the exported file the dots in bone names become underscores (`arm1_1_L`). The app
  does not mind.

**Changing an animation, two ways:**

- **By hand.** Open `octopus.blend`, pick the action, move its keys, export.
- **By its numbers.** Near the top of `make_octopus.py` is one table, `CLIPS`, with the
  numbers that shape each clip: how long, how far, how fast. Change a number, then make
  that clip again:

  ```bash
  /Applications/Blender.app/Contents/MacOS/Blender -b avatar/blender/octopus.blend -P avatar/blender/make_octopus.py -- --actions walk
  ```

  That replaces only `walk`, leaves the mesh alone and saves the file. Blender keeps the
  file as it was as `octopus.blend1`. With no name after `--actions`, every clip is made
  again.

**An action changed by hand is lost if it is made again from its numbers.** So name only
the clips you want back from the numbers, and once you animate by hand, stay by hand for
that clip.

**How the hits are animated.** Six clips are timed the way hand-drawn animation and
fighting games time a hit: `close`, `scold`, `march`, `notice`, `annoyed` and `surprised`.

| Part | What he does | Its numbers in `CLIPS` |
|---|---|---|
| Wind-up | crouches, then the arms go up fast and are held, still drawing back | `dip`, `crouch`, `wind`, `hang`, `draw`, `pull`, `back`, `rise` |
| Strike | the arms come down in a frame or two | `strike` |
| Smear | on the frame between, the arm is drawn out long and thin | `smear` (1 is none) |
| Hit | he squashes, lunges, and the other arms jump | `knock`, `flinch`, `jolt` |
| Spring back | he goes past his pose and comes back to it | `recoil`, `rebound`, `over` |
| Hold | he stays on it before he lets go | `stay`, `stick`, `press` |
| Follow-through | the arm tips come late, swing past and settle | `trail` (frames late), `past` (how far past) |

`walk`, `celebrate` and `greet` have `trail` and `past` too. The calm loops have neither.
In `close` the slam is on the 14th frame of 25: crouch, arms up by the 8th, held to the
12th, the smear on the 13th. Around a hit there is a key on every frame.

To make the whole file from nothing:

```bash
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup -P avatar/blender/make_octopus.py -- /path/to/octopus.blend
```

It will not write over a file that has a mesh of your own in it. It says so and stops.

### Putting your own model on the rig

1. Open `octopus.blend` and delete `OctopusStandIn`.
2. Bring in your mesh: standing on the floor, facing the front view, about one unit tall,
   with scale and rotation applied (Ctrl+A). Keep the two eyes as their own objects for
   now.
3. If the joints do not sit inside your mesh, select `Octopus`, go into Edit Mode and move
   them until they do, with X-mirror on. Put `eyeL` and `eyeR` in the middle of the
   eyeballs. Do not rename, add or delete bones.
4. In the Bone properties, untick Deform on `eyeL` and `eyeR`, so the face is not given to
   them. Select the body, then shift-select `Octopus`, and Ctrl+P, With Automatic Weights.
   Tick Deform back on.
5. Give each eye one vertex group, named `eyeL` or `eyeR`, with all of its vertices in it
   at weight 1. Then select both eyes, the body last, and Ctrl+J.
6. If you moved joints in step 3, make the animations again with `--actions` (above). The
   poses are measured off the rig, so they follow it. Look for arms that now dip under the
   floor and lift them with the numbers in `CLIPS`.
7. Export.

**This was run once, by script, not by hand.** The test mesh was simple shapes joined
together (4,980 points), nothing like a sculpted model. Automatic weights gave every point
a weight, all 24 clips played on the new mesh, the arms bent and the eyes blinked and
turned. With the joints moved first (arms a quarter longer, a taller head) and the clips
made again, all 24 still played, and six loops (`idle`, `sleep`, `error`, `dizzy`, `march`,
`close`) then dipped a little under the floor, by 1 to 3 hundredths of his height.

**What is rough in this first pass of the animations:**

- **A `blink` over a loop that holds the eyes narrowed, shut or wide** (`sleep`,
  `suspicious`, `watch`) pops for a frame at each end.
- **A clip that plays once starts from rest**, so his arms pop if it plays over a loop
  that holds them up.
- **Hop heights and the `watch` numbers are in his own height**, and the arm that goes to
  his chin in `think` was worked out for this rig. A very different shape needs those
  looked at.
- **He has mostly been looked at from the front.** `walk`, `carry` and `march` were not
  looked at closely from the side.
- **`march` dips a hundredth of his height under the floor** on the frames its arms land.
- **In `notice` the tips of his front arms sit just under his eyes** while he is in the air.
- **`scold` jabs four times a second**, and each jab is a light hit: a short freeze, a
  faint flash and a shake. If that reads as a flicker, turn "A light one" down on the
  Studio page.

### The model

- **He faces Blender's front view.** Press 1 on the number pad: you should be looking at his
  face. Up is Z. His left arm is on +X.
- **Any size.** The app scales him so the longer of his width and height fills the space the
  placeholder's body fills, and centres him. Size and centre are taken from the model as it
  stands at rest, so a clip can move him outside that.
- **One armature.** Bones can have any names, with two exceptions.
- **Two eye bones called `eyeL` and `eyeR`**, each with its pivot in the middle of the
  eyeball, and the eyeball (and anything on it, like a glint) weighted to that bone. These
  are what follows the pointer. Without them he works, but his eyes do not follow. `eye.L`
  and `Eye_L` are found too.
- **Shape keys work**, and so does an object parented to a bone (a hat).

### The animations

- **One action per clip, named exactly as in the animation list.** `walk`, not `Walk` or
  `walk_cycle`. A name the app does not know is still exported, and the Avatar page points
  it out so a spelling slip is easy to see.
- **Start a name with `_` to leave an action out** of the export (`_scratch`, `_wip_walk`).
- **Tick Fake User (the shield) on every action**, or Blender drops the ones not in use when
  you save.
- **A loop's last frame is the same pose as its first.** A clip runs from the action's first
  key to its last. Any frame rate works: it is written into the clip list.
- **Key only what moves.** A bone a clip does not key sits at its rest pose in that clip. So
  the rest pose should be a good neutral stand.
- **The clips that play once sit on top of the loop** that is running. They do not fade in
  or out (a blink is too short for that), so each should start and end with its bones at
  rest, and should move things the loops leave alone where it can.
- **One loop takes 0.2 seconds to give way to the next.** That is "Fade" on the Studio page.
- **A clip plays at the speed it was animated**, unless the Studio page says otherwise for
  that clip. So timing can be tried in the app before going back to Blender to fix it.

### Exporting, every time

1. In Blender: Scripting tab, Open `avatar/blender/export_avatar.py`, Run Script. It writes
   `export/<name>.usdz` and `export/<name>.clips.json` next to the .blend, named after the
   .blend: `octopus.blend` gives `export/octopus.usdz`. Nothing in the .blend is changed.
2. The first time only: in the hub, Avatar, choose 3D model, then Choose USDZ and pick
   that `.usdz`. Keep the two files together: the `.clips.json` is how the app tells one
   clip from the next.
3. After that, just run the script again. The app reads the files again by itself within a
   few seconds, in the notch, on the desk and on the Studio page. The Avatar page shows
   where the model came from, when, and its clip list.

To look at a model without the app, from the repo:

```bash
cd avatar && swift run avatar-check /path/to/export/avatar.usdz /folder/for/pictures
```

It prints the same list the Avatar page shows and draws four moments of every clip into
`clips.png`.

### A model somebody else made

Any GLB or USDZ can be the pet, not only one made with our export: "Upload your own"
on the call's Settings tab (`PetPicker`), which copies the file into
`Application Support/NotchBuddy/Pets` and never writes next to yours. A
model with no `.clips.json` next to it has no clips the app knows, so it borrows the
built-in model's: every clip is played on the other model's own bones.

- **A GLB is read by the app itself**, since SceneKit cannot open one (`GLB` in
  `AvatarKit`). It takes the shapes, the bones and the pictures. Animation inside the
  GLB is not read: the model borrows ours. Export it as one plain `.glb` with its
  pictures inside and no compression (no Draco, no meshopt). FBX and VRM are not read:
  export those as GLB first.

- **Bones are matched by name.** `BoneMatch` reads the words in each bone's name and works
  out which of 23 parts it is (root, hips, spine, chest, neck, head, two eyes, two ears,
  three tail bones, and for each side an upper arm, a paw, a thigh, a shin and a foot).
  It knows the names Mixamo, VRM, Unreal, 3ds Max Biped and plain Blender rigs use
  ("mixamorig_LeftUpLeg", "J_Bip_L_UpperArm", "calf_l", "Arm.L.001"). Finger, twist and
  helper bones are never picked. A four-legged animal's front legs take the arms' part.
- **A turn is carried over as a turn in his own space**, so it does not matter which way
  a bone's axes point or how it is rolled. An arm, a leg or a tail is first lined up with
  ours: a model that stands with its arms straight out drops them the way ours does.
- **Only his hips are moved**, by a share of his size. Every other bone only turns, so
  the model keeps its own proportions.
- **A part the model lacks** hands its turn to the next one down where that makes sense
  (no neck: the head takes it). Otherwise it is left out, and nothing breaks.
- **A model with no bone for his hips, or no bones at all, moves in one piece**: it hops,
  leans and squashes about the middle of its feet. A clip that would move nothing it has
  is left out, and the app's own motion plays for it.
- **His eyes and head** are found by the same match, so the eyes follow the pointer.
- **A model that faces away** is turned round once, as it is picked, when the bones named
  left are on its right. After that which way he faces is the Studio page's to say.

To see how many parts were matched and which had no bone, without the app, give
`avatar-check` the built-in model to borrow from. It draws a picture of every clip:

```bash
cd avatar && swift run avatar-check /someone/elses.glb /folder/for/pictures --borrow blender/export/cat.usdz
```

To have the app itself take a model as "Upload your own" would, with nothing on screen
and nothing saved (the log gets a `pet:` line with what it read):

```bash
MicroManager.app/Contents/MacOS/MicroManager -petTry /someone/elses.glb -petFolder /a/scratch/folder
```

It is a best guess, not a retargeting tool: feet are not pinned to the floor, and fingers
and faces do not move. A borrowed pet has the clips the built-in cat has (15 of the 30 on
12 Dec 2026), and the app's own motion stands in for the rest. `.fbx` and `.vrm` are not
read.

**The model built into the app** is whatever is in `avatar/blender/export/octopus.usdz`
and `octopus.clips.json` when the app is built: `project.yml` copies those two in. With no
file picked on the Avatar page, that is the model the 3D avatar shows. So exporting
`avatar/blender/octopus.blend` and building the app is all it takes to put a new octopus in
for good. While working, pick the exported file on the Avatar page instead: then each
export shows within seconds, with no build.

### The Studio: tuning without going back to Blender

Hub, Studio. The model stands on a small platform, one clip at a time. Everything he can
be tuned by is on this one page, from top to bottom:

- **On the platform.** Play, pause, drag through a clip, or step a frame at a time. The
  line under the slider says the time and the frame, to carry back to Blender, and where
  anything lands in the clip. Turn him as he turns to walk, send his eyes somewhere, look
  from above or straight on as the notch shows him. Drag in the picture to walk round him.
- **Animations.** Any of the 30 clips. A greyed one is not in the model: the line under
  the list says what plays in its place. A clip that plays once can be shown over any
  loop. Speed of this clip is how fast that one clip plays, from a tenth to four times.
- **What shapes this animation.** The clip's own numbers, as sliders (below).
- **Everywhere he shows.** His size, how far he is lifted, how far he turns to walk, how
  far his eyes go, and how long one loop takes to give way to the next.
- **When something lands.** The hit-stop, the shake and the white flash on a hit, and how
  many times a second he is drawn (see "Hits" below).
- **How he moves by himself.** Blinking, how far his head and the whole of him follow the
  pointer, the sweep of his eyes on duty, and how quickly he turns to walk.
- **The light on him.** The main light, the soft light, and where the main one stands.
- **His rig.** For a model that was not made on the octopus's rig (below).
- **His effects.** See [EFFECTS.md](EFFECTS.md).

Every change is saved at once and shows on him in the notch and on the desk at once. A
change to the rig reads the model again, which takes a few seconds.

**Where the numbers are kept:** in `<name>.tuning.json` next to the model, so
`octopus.usdz` has `octopus.tuning.json`. It can be edited by hand, and the app picks that
up too. A number left out of the file has its plain value, and one outside its range is
held inside it. The model built into the app cannot be written next to, so its tuning is
in `~/Library/Application Support/NotchBuddy/octopus.tuning.json`. To build tuned numbers
into the app, tune with the file in `avatar/blender/export/` picked on the Avatar page,
then add `octopus.tuning.json` to `project.yml` next to the other two.

Every number there is, with its plain value:

```json
{
  "blinkEvery": 4.25,
  "blinks": true,
  "fade": 0.2,
  "frames": 0,
  "headAcross": 0,
  "headUp": 0,
  "hitFlash": 0.85,
  "hitShake": 0.55,
  "hitStop": 0.1,
  "leanAcross": 0,
  "leanUp": 0,
  "lift": 0,
  "light": 900,
  "lightAcross": 28.65,
  "lightDown": 34.38,
  "lookAcross": 26,
  "lookUp": 17,
  "rig": { "faces": 0, "uses": {} },
  "size": 0.6,
  "softLight": 350,
  "speeds": { "walk": 1.3 },
  "sweep": 0.5,
  "sweepTime": 7,
  "tapShare": 0.3,
  "toon": false,
  "toonEdge": 0,
  "toonShadow": "DCCCC0",
  "toonSoft": 0.04,
  "turn": 52,
  "turnQuick": 0.2,
  "version": 1
}
```

`toon` turns on the two-tone light, the way a drawing is shaded: where he faces the main
light his colours are as they are, where he turns away each colour is multiplied by
`toonShadow` (six hex digits: the colour white takes on in the shadow), with a clean line
between. The light comes from `lightAcross` and `lightDown` as seen from the front of the
screen, so it stays put as he turns. `toonEdge` is where the shadow starts, from -1 (only
what faces straight away) through 0 (what is side on) to 1 (all but what faces the light
head on); `toonSoft` is how soft the line is. It is a few lines of shader on each of his
materials (`avatar/Sources/AvatarKit/Toon.swift`); the app's two lights still apply under
it. It needs a model whose normals are smooth, simple shapes: on a lumpy model every bump
gets a speck of shadow. There is no slider for it in the Studio yet: edit the file.

A speed set here is for trying a timing out. Once it is right, the cleaner fix is the
clip's own length in Blender, with the speed back at 1.

#### What shapes this animation: the clip's own numbers

The octopus's clips are made from a table of numbers in `make_octopus.py` (`CLIPS`): how
long, how far, how fast. The Studio shows the picked clip's numbers as sliders, each with
its range, a box to type in, and what it is for.

- **Read the numbers** asks Blender for them. It takes about a second.
- Move a slider, then **Make (clip) again**. The app writes the numbers, has Blender make
  that one clip again and export, and reads the model again. About two seconds.
- **Back to the script's numbers** puts a clip back as it came.

The numbers that differ from the script are kept next to the .blend, in a file named after
it: `octopus.blend` has `octopus.numbers.json`. It holds only what was changed, and can be
edited by hand:

```json
{ "walk": { "step": 30.0, "seconds": 1.2 }, "blink": { "at": [1, 5, 9] } }
```

Three things to know:

- **It needs the .blend.** The app finds it from the model picked on the Avatar page:
  `…/export/octopus.usdz` means `…/octopus.blend`, `…/make_octopus.py` and
  `…/export_avatar.py`. The model built into the app has none, and the page says to pick
  `avatar/blender/export/octopus.usdz`.
- **It runs Blender only when a button is pressed**, never by itself. Blender is looked
  for at `/Applications/Blender.app`; another place can be given with
  `defaults write studio.sumin.micromanager blenderPath /path/to/Blender`.
- **Making a clip again throws away what was done to that clip by hand in Blender.** The
  page says so by the button. Blender keeps the file as it was as `octopus.blend1`.

To see every number without the app:

```bash
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup -P avatar/blender/make_octopus.py -- --numbers /tmp/numbers.json avatar/blender/octopus.blend
```

#### His rig: a model that was not made on the octopus's rig

The app goes by names: bones called `eyeL`, `eyeR` and `head`, and clips called as in the
animation list. A model from somewhere else can be told apart here, with no code and no
renaming in Blender:

- **Left eye, Right eye, Head.** Pick the bone from the model's own list.
- **Faces.** Turn a model that looks the wrong way: a quarter turn either way, or half.
- **Animations.** For each of the app's 30 clips, pick which of the model's own clips to
  play. A clip handed over this way no longer shows as a name the app does not know.

These are kept in the same tuning file, under `rig`:

```json
"rig": { "eyeL": "Eye_L", "eyeR": "Eye_R", "head": "Head", "faces": 180,
         "uses": { "scold": "Angry_Loop", "idle": "Breathe" } }
```

### Hits: where something lands

A clip can mark the frames where something lands: his arms on the tab, a stomp, a jab. The
app uses the marks three ways: he freezes for a few frames, flashes white and shakes (the
hit-stop of a fighting game), the manager's bang lands on that exact frame, and the tab
closes with it.

**In Blender,** a mark is a pose marker on the action:

- `hit` is a big one: the slam in `close`, the landing in `notice`, the thump in `annoyed`.
- `tap` is a light one: each stomp in `march`, each jab in `scold`. It gets a share of
  what a hit gets.

The octopus's clips get theirs from the script (`pose.land("hit")` in the clip's
function), so making a clip again puts its marks back on the right frames.

To add one by hand: in the Dope Sheet, switch to the Action Editor, pick the action and
tick Marker, Show Pose Markers. Put the playhead on the frame, Marker, Add Marker (M),
then Marker, Rename Marker (F2), and call it `hit` or `tap`. Without Show Pose Markers
the marker goes on the scene, not on the action, and is not exported. **These menu steps
were not tried on screen in Blender 5.1.** The markers themselves were made by script,
and those were exported and read by the app. `Hit.001` counts as a hit: the kind is the
name up to the first dot, in small letters.

The export writes them into the clip list, on the same timeline as the clip itself, and
says which it found (`EXPORT Marks: close hit 155; ...`):

```json
"close": { "start": 142, "end": 166, "marks": { "hit": [155] } }
```

A clip with no marks is fine: nothing freezes, and the manager's bang comes after a fixed
0.7 s. A mark outside its clip is pointed out on the Avatar page and not used.

**In the Studio,** "When something lands":

| | |
|---|---|
| Freezes for | how long he stops dead on a hit. 100 ms is about two and a half frames |
| Shakes | how hard he shakes |
| Flashes white | how white he turns for that moment |
| A light one | the share of all three that a `tap` gets |
| Shows here | whether the platform shows it too as the clip plays |
| Drawn at | how many times a second he is drawn: smooth, 24, 12 (on twos) or 8 (on threes) |

Drawn at 12 he moves "on twos", the way hand-drawn animation does: each pose is held for
two frames, so a snap reads harder. It is for all of him, calm clips too, and it starts
at smooth.

With Reduce Motion switched on he does not freeze, flash or shake.

### A good order to work in

Each step shows in the app as soon as it is exported, so nothing has to wait for the end.

With the rig and a first pass of every clip already there, the order is:

1. **Your model alone, no bones.** Export it and look: he shows, holding still. Check him
   at the size he really is, about 30 points tall in the closed notch.
2. **Your model on the rig** (see "Putting your own model on the rig" above). Every clip
   plays on him at once, and his eyes follow the pointer.
3. **`idle`**, because every other loop falls back to it and it is what he does most.
4. **The manager's five** (`watch`, `suspicious`, `scold`, `march`, `close`) and `notice`,
   where his character shows most.
5. **`walk` and `carry`**, then the rest of the loops.
6. **`blink`, then the other clips that play once.**

For each one: look at it on the Studio page, try a speed there, then change it in Blender,
by hand or by its numbers in `make_octopus.py`.

What each one should feel like is in the state tables above: "Placeholder shows" is the
brief the stand-in was built to, and the 3D clip can go as far past it as you like.

### Why two files

A USD file holds one animation for a skeleton, not a list of named ones. So the export lays
every action end to end on one timeline, and the clip list says where each one starts and
ends. The app cuts them apart again. Two more things the script does that plain File,
Export does not: it turns the model so that up is Y (SceneKit does not do that itself),
and it writes a key on every frame (Blender leaves frames out, and SceneKit then starts
each bone at a different moment). Scales it writes again itself, every bone on every
frame, from Blender's own numbers (`write_scales`): Blender's export leaves a frame's scale
out while it has hardly changed, so a slow squash came out in steps, held for up to 11
frames and then a jump. That made his idle breathing look laggy (Simon). USD keeps scales
as half floats, good to about 0.001 near 1, a tenth of a point at the desk's size.

### Not tried yet

- **Image textures.** The blob has plain colours only, and those come through.
- **Animating a shape key through Blender's own windows.** In the blob the script puts the
  shape key in the same action as the bones (the action gets a second slot for it). Doing
  that by hand in the Shape Key Editor should be the same thing, but nobody has done it.
- **A heavy model.** The blob is 150 KB and the stand-in octopus 2.3 MB. The app keeps two
  copies of the model going, one in the notch and one on the desk, and a third while the
  Studio page is open.
- **More than one armature, or constraints and drivers** that are not baked into keys.
- **Any Blender but 5.1.** The script uses slotted actions, which came in with 4.4, so it will not run on anything older.

## The cat blockout (first pass, desktop only)

`avatar/blender/make_cat_blockout.py` builds `cat_blockout.blend`: a predicted rig for the
humanoid cat manager, a generic blob body after the reference picture (round head, suit,
tie, square glasses, no detail), and fifteen clips (nine the app uses now, six proposed), keyed pose to pose in an Animal Crossing
style. Exported, it was `export/cat.usdz`; that name now holds the real cat (below), and the
blockout's export is kept as `export/cat_blob.usdz` and `cat_blob.clips.json`. `export/preview/` has an
MP4 of each clip, a reel of them all and a contact sheet. Run on Blender 5.2.3, exported,
and read by `avatar-check` (9 of 24 clips, eyes found).

`avatar/blender/make_office_scene.py` puts him on a desk in a small low-poly office (desk,
monitor, keyboard, mug, plant, chair, window, poster, clock) and saves that as its own file,
`office_test.blend`, for looking only. It is never exported. `export/preview/office/` has
every clip drawn there in EEVEE, the reel and a contact sheet.

Clips: `idle`, `walk`, `carry`, `watch`, `suspicious`, `scold` (`tap` on 13 and 22),
`march` (`tap` on each footfall), `close` (one-paw bonk, `hit` on 13), `notice` (once,
`hit` on 5). The other 15 fall back to stand-ins.

**Six proposed clips, not in `ClipList` yet.** He is either in a call in the notch or
out on the desk, never both, and he should be out on the desk more. The blockout has a
clip for each way between the two, and four more for the desk. The app does not ask for
them yet (`avatar-check` lists them as not on the list), and the names are a proposal for
whoever adds the states:

| Clip | Loop | Frames | What it is | Mark |
|---|---|---|---|---|
| `emerge` | no | 20 | Down out of the notch, in place. Starts stretched thin with his arms up, as if falling, lands with a big squash, bounces once and settles to rest | `hit` on the landing, frame 5 |
| `retreat` | no | 15 | Back up into the notch, in place. From rest: crouch, hold, spring into a tall stretch with his arms up, and hold it. Ends stretched, not at rest | `hit` on the take-off, frame 8 |
| `stroll` | yes | 40 | A relaxed slow walk, paws behind his back, head turning to look about. Faces the front, like `walk` | none |
| `wait` | yes | 24 | Arms folded, weight on one leg, head tipped, a foot tapping twice a second, the tail tip flicking | `tap` on each foot tap, frames 8 and 20 |
| `point` | no | 32 | "I'm watching you" for a paw with no fingers: paw up to his glasses, hold, thrust out at you, hold, back to rest | `hit` on the thrust, frame 14 |
| `present` | no | 40 | Both paws come up and a report card pops out in front of him, facing you, a proud bounce, a hold, then it goes away | `hit` when the card is full size, frame 10 |

`emerge` and `retreat` keep the `root` on the floor. The app moves him between the notch
and the desk itself, times the drop to land on `emerge`'s hit and starts the rise on
`retreat`'s hit. The desk view is about 80 points tall, so look at the clips small.

The report card is part of the one mesh, on a bone of its own, `card`, under `chest`. At
rest it is a tenth of its size and sits inside his chest, out of sight, so every other
clip leaves it hidden with nothing keyed. `present` shows it by scaling `card` up ten.
That way the export stays one mesh on one armature. A real model can do the same: build
the card small inside the body, weight it to `card`, and scale the bone in the clip.

The rig is called `Cat`, 24 bones. Name the real rig's bones the same and the clips play on
it with no changes:

| Bone | What it is |
|---|---|
| `root` | everything, on the floor. Hops and the whole-body squash are on it. Does not deform |
| `hips`, `spine`, `chest`, `neck`, `head` | up the middle. The head is about half of him |
| `eyeL`, `eyeR` | each pivots in the middle of its eyeball. Only scaled in clips, never turned |
| `ear.L`, `ear.R` | from the top of the head out to the tip |
| `tail_1`, `tail_2`, `tail_3` | from the hips out to the tip |
| `upper_arm.L`, `paw.L` (and `.R`) | stubby arm, then the round paw. No fingers |
| `thigh.L`, `shin.L`, `foot.L` (and `.R`) | short leg, then the foot pointing forward |
| `card` | the report card, under `chest`. Only `present` uses it. A real model can leave it out |

Every clip is written in plain words in the script (`fwd`, `out`, `turn`, `size`, `move`),
so a pose can be changed there and the file made again, or the keys moved by hand in
Blender. Making the file again writes over hand changes, so pick one way per clip.

```bash
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup -P avatar/blender/make_cat_blockout.py -- avatar/blender/cat_blockout.blend --force
/Applications/Blender.app/Contents/MacOS/Blender -b avatar/blender/cat_blockout.blend -P avatar/blender/export_avatar.py -- avatar/blender/export cat_blob
/Applications/Blender.app/Contents/MacOS/Blender -b avatar/blender/cat_blockout.blend -P avatar/blender/make_cat_blockout.py -- --preview avatar/blender/export/preview
/Applications/Blender.app/Contents/MacOS/Blender -b avatar/blender/cat_blockout.blend -P avatar/blender/make_office_scene.py -- avatar/blender/office_test.blend --preview avatar/blender/export/preview/office
```

## The real cat (Mixamo rig)

`avatar/blender/make_cat_real.py` builds `cat_real.blend` from Simon's model,
`avatar/blender/source/cat_businessman.glb` (made in Tripo, auto-rigged with a 65-bone
Mixamo skeleton, one skinned mesh of 5,670 points, one material with base colour,
roughness-metal and normal textures). Exported, it is `export/cat.usdz`, `cat.clips.json`
and `cat.tuning.json` (the lights and eye turns for his flat look, see below). His texture
is `avatar/blender/textures/cat_flat.png` (made by the script, packed in the .blend and the
USDZ too). `export/preview/real/` has every clip drawn in the office, the reel, a contact
sheet, an `index.html` with 80 px copies and a look check at the top (Simon's picture beside
the cat, drawn as the app draws him, by `make_look_check.py`, and his face in each
expression), and `viewer.html`, a 3D viewer of `cat.glb` with every clip (three.js from a
CDN, so it needs the internet).

What the script does to the model, every time it runs:

- **Facing and size.** It came in already facing the front view, Z up, feet on the floor,
  0.98 tall, transforms clear. The script checks (toes point -Y, head above hips) and would
  turn or scale it if not.
- **Bone names.** The `mixamorig:` prefix is taken off: `Hips`, `Head`, `LeftArm`. The app
  finds his head by the name `Head`, and USD has no `:` in names.
- **Rest pose.** The model came in a T-pose. The arms are brought 58° down to his sides and
  that is made the rest pose (the mesh is set in the pose, then the skeleton's rest moved to
  it), so a bone a clip does not key hangs naturally and the app sizes him by his body.
- **Arms by his sides.** Simon: his arms stood out from his body, as if he were posing.
  Wherever a clip has them hanging by his sides (idle's free arm, the cigarette arm when it
  is down, the walk and march swings, the start and end of notice, close, point, present,
  emerge and retreat) they now hang in from the rest pose and a little forward (`HANG`, out
  -0.1 and fwd 0.08 in the clip words), the paws against his jacket at his hips. The rest
  pose itself is unchanged, so the poses made against it (carry, point, the cigarette) hold.
  `hang_arms` does it: a blockout key with no twist, out 0 to 0.12 and a swing of at most
  0.75 is an arm by his side, and keeps its swing. A clip that keys one arm and not the
  other gets the other hung too; one that keys neither (blink, which plays over the others)
  is left alone. Checked over every frame of every clip: the forearms and paws clear his
  body by 0.003 to 0.008 where they hang and swing. On the way down from point and up into
  present the paws now go round his belly, not through it (an extra key each). What still
  touches him is on purpose and was there before: scold's paw on his hip, watch, stroll
  and suspicious's paws behind his back, close's bonk in front of him, and the paw at his
  mouth for a drag.
- **Shorter arms.** Simon found the arms too long. Upper arm and forearm are cut to 80% of
  their length (`ARM_LENGTH`), skin and bones together, each squashed along itself only, and
  that is made the rest pose. Shoulder to wrist goes from 0.205 to 0.164; the paw keeps its
  size and the shoulder stays put.
- **The flat look.** Simon's picture (`Front-facing T-pose suit cat.png`) is flat colour:
  big plain regions, each colour in two tones (three at most), crisp edges, no shine and no
  light playing on it. Tripo painted its texture from that picture, so the regions are in it,
  only soft and noisy. `flat_texture` (helpers in `flat_texture.py`) makes it flat, at
  2048 px: each texel goes to Simon's palette, measured off the picture (`PALETTE`: fur
  `#FEE5CC` / `#E5C3A5` / `#BA9B7F`, inner ears `#FDA97C`, suit `#525984` / `#444B73` /
  `#303353` / `#22253C`, shirt `#EFEDEB` / `#CFCDCB`, tie `#D7342B` / `#B32B23`, ink
  `#222222`), its family by its nearest colour in `SEEN`, its tone by how light it is
  (`TONES`). The face Tripo painted on is painted out to fur, the front of his face is made
  one plain fur plane as in the picture, the back of his suit (blotchy where Tripo made it
  up) one dark navy. Then each texel takes the colour most texels round it have (smooth
  edges), regions under 2,500 texels are taken in by the ones round them (buttons, tie,
  shirt and inner ears are kept), and the gaps between UV islands are filled from the
  islands so a small copy has no dark edges. A light clean-up after that: the fur's tones
  are smoothed again more widely, only fur voting (`FUR_SMOOTHING`), and its patches under
  6,000 texels go (`FUR_SPECK`), which takes the specks and ragged bits of shade off his
  cheek tufts; and each cuff is cut straight across the forearm where the sleeve mostly
  gives way to the paw (`straight_ends`). (The hems of his shorts were tried the same way
  and left: Tripo painted the backs of his legs navy further down than the fronts, and the
  cut came out too low.) One material, rough 1, metal 0, specular 0. The app's own lights
  are even all round: `cat.tuning.json` has `light` 0 and `softLight` 1000, which shows each
  texel's colour exactly. So the painted shading is the texture's, and the lumpy surface
  Tripo made never shows, only its outline. (The first try coloured each facet and lit him:
  every one of Tripo's small facets showed. Smoothing the surface was tried too, and
  dropped: it melted the ears, paws and cheek tufts, which are crisp in the picture.) The
  glTF seams (101 pieces) are welded back into one. The materials are marked `flat_look`.
- **The light.** Simon wanted a real light on him too, so he looks less static: from the top
  left of the screen, staying there as he turns. The tuning turns on the app's two-tone
  light (`toon` true, `lightAcross` -50, `lightDown` 45, `toonShadow` `DCCCC0`, `toonEdge`
  0, `toonSoft` 0.04; see the tuning file above). The shadow colour is his own lit fur
  against its shade in the texture, so a shadow falls one shade down his palette, warm,
  not grey. For it to fall in big clean shapes, which way each point faces (its normal) is
  not taken from Tripo's lumpy surface but from simple shapes (`clean_normals`): a rounded
  box fitted round his head, his body, each paw and each foot (`ROUNDNESS` 3: flat sides,
  round corners), a tube down each arm and each leg, blended across the joins by his skin
  weights. The ears keep their own crisp planes, lightly smoothed; the card keeps its flat
  front; the ink on his face faces as his head does there. The surface itself is not
  changed. With these numbers his face stays one plain cream when he faces you; the
  shadow takes the far side of his head and body, and his face when he turns away from
  the light. `make_look_check.py` and `make_office_scene.py` draw the same light (nodes
  that do what the shader does, aimed from their camera), and `viewer.html` does it with
  three.js's toon material and a light fixed to the camera (its numbers are copied at the
  top of its script: keep them the same as the tuning). `preview/real/index.html` has a
  lighting check at the top: poses with no light and with it, and a GIF of him walking
  and turning under it. To go back to no light, set `toon` to false.
- **The flat face.** Simon wants the glasses, eyes, nose and mouth flat, like a drawing, to
  animate them the way drawings are (a blink is a dot squashed to a line). Tripo modelled
  them as bumps. The bumps are smoothed back into his head (each point slides along the line
  to the middle of his head to its neighbours' distance, the face round them held still),
  and flat ink shapes, measured off the model, are laid on the head 3.5 thousandths in
  front: eye dots, glasses with their arms round to the sides, nose, mouth. Each part has a
  bone (below). **Simon's rules:** no brows, and the ω mouth is always there, whatever he
  does, so he always reads as a cat; a gasp or talking only adds an open mouth hanging
  under the middle of the ω. That open mouth is kept at a hundredth of its size inside his
  head, round a bone just behind his face, and a clip shows it by scaling its bone by 100.
- **Skin weights.** Tripo gave every head point about 5% on each shoulder (lifting an arm
  pulled his face), the arms about 9% on `Head`, and the paws to finger bones the paws do not
  have. The head now keeps only `Head` and `Neck`, the arms lose `Head`, `Neck` and the spine,
  the jacket loses `Head`, the fingers go to the hand, at most four bones a point.
- **Added bones.** `root` on the floor over `Hips` (no deform; hops and the squash are on it).
  `card` under `Spine2` with the report card built small in his chest, as on the blockout.
  `ear.L` and `ear.R`, weighted by distance up each ear. No tail: the model has none. And the
  face, all under `Head`:

  | Bone | What it holds |
  |---|---|
  | `eyeL`, `eyeR` | nothing itself. It turns from the middle of the bend of his face round the eye (16 hundredths behind it), so a turn slides the dot over his face. The app turns these to follow the pointer: `cat.tuning.json` has `lookAcross` 5.8 and `lookUp` 5.0 degrees, as far as a dot can go before it reaches his glasses |
  | `pupil.L`, `pupil.R` | the eye dots, on the eye bones. A clip's eye sizes go here (squashed across and up, never in depth) |
  | `glasses` | frames, bridge and the arms round to the sides |
  | `mouth` | the line from his nose and the ω. Always shown: no clip hides or swaps it |
  | `mouth.open` | an open mouth hanging under the middle of the ω, for a gasp or talking. Tucked away until a clip scales the bone by 100; its bone is at its top, so a bigger scale opens it downward |

  His nose stays on `Head`.

The bones, blockout to this rig (each turn is in the armature's axes and converted to the
bone's own, so the clips are the same pose descriptions as the blockout's):

| Blockout | Real cat |
|---|---|
| `root`, `hips`, `spine`, `neck`, `head` | `root`, `Hips`, `Spine`, `Neck`, `Head` |
| `chest` | `Spine1` 40%, `Spine2` 60% |
| `upper_arm.L` | `LeftShoulder` 20%, `LeftArm` 80% (and `.R` to `Right…`) |
| `paw.L` | `LeftForeArm` |
| `thigh.L`, `foot.L` | `LeftUpLeg`, `LeftFoot` |
| `shin.L` | left out: his leg is one bone from hip to ankle, `LeftLeg` is a stub at the ankle |
| `ear.L`, `card` | the same names, added. Ears take 70% of each turn |
| (none) | `cigarette` (on `RightHand`), added for the smoking `idle` and `wait` only and tucked away like `card` until the clip scales it by 100. Two bones that bend nothing, only to say where the app's smoke goes: `cig_tip` (on `root`, keyed every frame to the cigarette's lit end) and `smoke_mouth` (on `Head`, at the corner of his mouth) |
| `eyeL` | `pupil.L`: the eye sizes go to the dot. Its parent `eyeL` is left free for the app to turn |
| `tail_1` … `tail_3` | left out |

The clips are the blockout's, same names, frames, loops and marks, plus `blink` (once, 6
frames), which the app plays by itself now and then, and with `idle` and `wait` made anew
(below). The blockout's own idle is kept in the file as `_idle_plain`; the export leaves out
names that start with `_`. Some clips have new
arm numbers, because his head is twice as wide as the blockout's and his arms are short for
it: the paw cannot reach his chin or glasses, and arms straight up go into his head. `point`
(paw beside his glasses, then thrust at you), `close` (wind-up beside his head, bonk in
front), `present` (paws together in front), `emerge` and `retreat` (arms up in a V). Those
are in `FIXES` in the script, and were looked at again on the shorter arms. `FIXES` also
gives clips a face: `notice` gasps (the mouth falls open under the ω from the pop until he
lands), `scold` is cross all the way through (eyes narrowed to slits) and opens his mouth
under the ω on each tap, and `present` squeezes his eyes half shut while he holds the card up.

Simon went through every clip on 11 Dec 2026 and OK'd all but three, which `FIXES` now
remakes to his notes. He does not like arms that bend at the elbow: arms stay stiff and swing
as a whole, Animal Crossing style.

- **`carry`**: both arms stiff and out wide in front (no elbow bend), paws about 0.54 apart,
  as low and as far forward as his short arms go (0.33 to 0.40 up; his chin is at 0.5), no
  lean back. The arms had been narrow and squeezed his body, then the thing held between
  them went into his face, because the paws were nearly at his chin. A wide folder 0.16 tall
  and 0.03 thick, its middle just under and in front of the paws, clears his head by 0.05 and
  his body in every frame (checked against every point of him). The clip holds nothing: the
  desk pet's show (`Show.swift`) draws the real file icon. Simon: over his head it made no
  sense, his paws were in front of his tummy. So it sits in his paws now: the app finds the
  middle of each paw (`LeftHandMiddle2`, `RightHandMiddle2`; `SceneAvatar.holdSpot`), and
  the icon is 0.8 of their gap as he faces you (about 25 points at the 80-point size), a
  little under them, upright, following them each frame as he bobs and turns. Turned to
  walk, his near paw is at the paper's edge. He takes it down from where it was on the
  desktop into his paws in 0.3 s, and drops it into the folder from there. A model without
  those bones carries it on his head, as before.
- **`close`**: Simon kept it over a bigger bonk. The paw now comes down out to his right
  side, not across his tummy, so on the desk it lands on the window's close button beside
  him and shows from the front. The bigger bonk is kept in the file as `_close_b`, not
  exported: a deep crouch, a hop up (0.13 of his height) with both arms raised, then both
  paws slammed down in front with a big squash. 30 frames, `hit` on 16.
- **`walk`, `carry`, `march`** (`WALKS` in the script, to choose from): Simon found the
  first walk too fast and bouncy, then a calm one too slow and flat, and picked between the
  first and the middle. Built now is `between`: about 80% of the first bob and squash, the
  first's frames (`walk` 24, `carry` 28, `march` 20), and the bounce sharp where each foot lands
  (`sharpen_landings`: the landing key's handles twice as steep as a straight line, so he
  drops into the step and springs out, like a ball). `stroll` he had OK'd, so it is as it was.
- **`suspicious`**: `watch`'s body (standing straight, paws behind his back) with
  suspicious's face and tilt: eyes narrowed, ears out flat, head tipped. No lean, no paw at
  the chin.
- **`idle`** is a smoke break now (Simon's idea; 192 frames, 8 s). A cigarette in his right
  paw the whole time (white, a grey ring of ash, an orange lit end, 0.085 long). The whole
  arm swings up stiff to his face while his head dips to meet it and his eyes half close;
  the cigarette hangs from the paw at the corner of his mouth, down and out over his
  shoulder, 60° below level, the lit end lowest (as Simon drew it). The arm comes down, his
  chin goes up and a small mouth opens under the ω. Then he stands and breathes, with the old
  idle's breath and ear flick, until the next drag. Down by his side (close in, like the
  free arm) the cigarette points forward and down; it turns in his paw between the two (its own bone turns, the arm does
  not bend). Checked over every frame: no part of the cigarette is inside him. It shows
  wherever he idles (the notch, the desk, the Studio).

  The smoke is not in the model. It was at first (flat ribbons on bones), and Simon said it
  looked awful. Now the app makes it, with SceneKit's particles (`Smoke.swift` in AvatarKit).
  Two kinds: a breath out of his mouth at each `puff`, and a thin stream from the lit end.
  Simon wants smoke only when he breathes out, so the cat's tuning turns the stream off
  (`smokeRate` 0). At `puff` (frame 46, the arm back down) many small faint puffs go out to
  his left (your right) from the corner of his mouth, fast, a little down and toward you;
  they slow, billow up with soft swirls (a noise field) and fade within about two seconds,
  before they can settle into one round cloud. They are unseen at first, while still over
  his face. The stream, when it is on, leaves the lit end slowly, speeds up as it rises,
  curls, widens about six times and fades; at `drag` (frame 10, as the arm starts up) it
  stops so no smoke goes over his face, and at `puff` it starts again. The clip only says
  where and when: the bones `cig_tip` and `smoke_mouth`, and the two marks. Smoke shows only
  while one of `smokeClips` plays; when another clip starts, what is in the air thins away.
  It is the same size, in his own units, on the desk and in the notch.

  It is on only when the tuning file says so (`"smoke": true`; the cat's does, with
  `smokeRate` 0 and `smokeCurl` 0.45). The numbers, all optional, in the same tuning file:

  - `smokeRate` (90): puffs a second in the stream from the lit end, 0 to 120. 0: no stream.
  - `smokeRise` (0.14): how fast it rises, in his size a second.
  - `smokeSize` (0.008): each puff as it leaves, in his size.
  - `smokeOpacity` (0.18): how thick it looks at its thickest, 0 to 1.
  - `smokeLife` (3): seconds each puff lasts.
  - `smokeDrift` (-0.03): a draught, to your right each second; below 0, to your left.
  - `smokeCurl` (0.3): how much it curls and breaks up, 0 to 1. Both kinds.
  - `smokeColour` (`D8D5D1`): six hex digits. A warm light grey.
  - `smokeClips` (`["idle", "wait"]`): the clips it rises in.
  - `smokePuff` (0.6): how much he breathes out at `puff`, 0 for none. The breath's own
    shape (how far it goes, how it billows) is fixed in `Smoke.swift`.
  - Under `rig`: `smokeFrom` and `breathFrom`, other bones for the lit end and the mouth,
    for a model made elsewhere. A named bone the model does not have is said in its notes.

  On a very light wallpaper it is faint, as real smoke is on a white wall. `avatar-check`
  says whether it is on and where it comes from.
- **`wait`**: the same smoke break with the restless foot: the toe comes up and taps down
  twice a second, a `tap` on each (every 12 frames from 8 to 188). No folded arms.

`avatar-check` on the export: 10 of 24 clips (and six more the app has no state for yet: `emerge`, `point`, `present`, `retreat`, `stroll`, `wait`), eyes found, the
dots move inside the lenses at the tuning's eye turns. `avatar-check` reads the tuning file
next to the model, for the lights and how far the eyes turn, as the app does.

**Still rough, and needs the model itself changed:**

- **His outline is Tripo's.** Small notches round the cheeks and the top of his head, where
  Simon's picture has long straight edges. The light does not show the surface's lumps
  (its normals come from simple shapes), but the outline does. Smoothing softened the
  ears and paws, so the fix is a cleaner surface: re-modelled, or a new Tripo export with
  fewer faces.
- **One cuff still has a notch** (his left, on the right of the screen): the sleeve's
  opening is cut at a slant in the model there, so a straight cut in the texture cannot
  hide it.
- **The flat regions follow Tripo's painting.** Mostly clean; a few edges are ragged (the
  sides of the cheeks, the cuffs), and the back and sides are what Tripo made up. The
  script makes the texture afresh each time it runs, so a fix goes in its rules.

- **The ears are low cones in the head surface.** Tipping them far creases the top of the
  head. Edge loops at their base, or separate ears, would let them flop.
- **No knees.** The leg bends only at the hip. Fine for this style; a knee needs the leg cut
  into two bones and edges at the knee.
- **Arms short for the head**, and shorter now. Paw-to-face gestures stop short of the face.
- **The flat face is laid on the head as it stands at rest.** A part that moves a long way
  over the face (the glasses jumping, say) would sink into the curve of his head; keep face
  moves small, or turn parts from behind as the eyes do.
- **A thin dark sliver hangs at the front of the jacket hem**, seen from the side. It is in the
  model.
- **The right hand's finger bones all sit at the wrist** (the auto-rig's fault). Harmless: the
  fingers are weighted to the hand.

```bash
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup -P avatar/blender/make_cat_real.py -- avatar/blender/cat_real.blend --force
/Applications/Blender.app/Contents/MacOS/Blender -b avatar/blender/cat_real.blend -P avatar/blender/export_avatar.py -- avatar/blender/export cat
/Applications/Blender.app/Contents/MacOS/Blender -b avatar/blender/cat_real.blend -P avatar/blender/make_look_check.py -- avatar/blender/export/preview/real/look_check.png --reference "/Users/weng/Downloads/Front-facing T-pose suit cat.png"
/Applications/Blender.app/Contents/MacOS/Blender -b avatar/blender/cat_real.blend -P avatar/blender/export_glb.py -- avatar/blender/export/preview/real/cat.glb
/Applications/Blender.app/Contents/MacOS/Blender -b avatar/blender/cat_real.blend -P avatar/blender/make_office_scene.py -- /tmp/office_real.blend --preview avatar/blender/export/preview/real
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup -P avatar/blender/make_preview_gifs.py -- avatar/blender/export/preview/real 480 12
```
