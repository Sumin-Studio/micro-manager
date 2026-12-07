# The avatar boundary

Notch Pet draws its character through one protocol, `AvatarRenderer`
(`NotchBuddy/Sources/App/Avatar/AvatarRenderer.swift`). Nothing outside `Sources/App/Avatar/`
talks to Mochi's `BotEngine`. The island, the desktop companion, the agent pills, the drop
sequence, the Flow pill, the hub scene and the weekly share image all get a renderer from
`AvatarRegistry` and feed it the inputs below.

Three renderers exist:

| Kind (`avatarKind`) | File | What it is |
|---|---|---|
| `placeholder` (default) | `PlaceholderAvatar.swift` | Notch Pet's stand-in: an amber capsule with a dark visor and two eyes, drawn in code, expressive through springs. |
| `scene` | `SceneAvatar.swift` | The slot for Simon's 3D avatar: SceneKit, a USDZ model with animation clips named after the states below. |
| `legacyMochi` | `LegacyMochiAvatar.swift` | Upstream Coucou's Mochi, wrapped. Reference only: Mochi is © Louis Raillé and is not shipped as a default. |

Switch at runtime from Settings → Avatar, or:

```bash
defaults write studio.sumin.notchpet avatarKind placeholder   # or scene, legacyMochi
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
| `bodyColor` | integration pill colour or plan-usage colour, overrides the state tint |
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

## Delivering the 3D avatar

Export a **USDZ** (SceneKit reads USDZ, DAE and OBJ natively; glTF needs Reality Converter
first). Requirements:

- One root node named `avatar`, facing −Z, about 1 unit tall, origin at the centre of the body.
- One animation clip per state in the table above (`idle`, `sleep`, `work`, `think`, `alert`,
  `error`, `celebrate`, `dizzy`), looping where it makes sense, plus one-shot clips `gulp`,
  `blink`, `greet`, `squash` and the emotes `happy`, `surprised`, `annoyed`, `love`.
- Eyes as separate nodes named `eyeL` and `eyeR` so the renderer can turn them toward the pointer.
- A morph target or clip called `box` for the file-swallowing shape (0 → 1 with the island's morph).
- Drop the file in `NotchBuddy/Resources/avatar.usdz`; Settings → Avatar → 3D model picks it up.

Missing clips fall back to `idle`; missing eye nodes mean no eye tracking.
