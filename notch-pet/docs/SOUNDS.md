# Sounds

The app can play a sound for each of the moments below. **No sound files ship with it yet**
(`NotchBuddy/Resources/sounds/` is empty: the fork's sounds were its author's and were taken
out), so today it is silent. Making the sounds is part of step 7 of `PLAN.md`.

How a sound gets in:

- **To try one:** put a file named after the moment (`scold.wav`, `finish.mp3`) in
  `~/Library/Application Support/NotchBuddy/Sounds`. wav, aiff, caf, m4a and mp3 work.
  Quit and open the app again to hear it.
- **To ship one:** put `<name>.wav` in `NotchBuddy/Resources/sounds/`.

A file in the first folder wins over one in the app. The speaker button in the island
switches all sound off. Volume is one number for all of them (`SoundEngine.volume`, 0.12).

## The manager

Added in step 7. The log of a practice run shows `manager sound: <name>` each time one is
asked for, whether or not there is a file.

| Name | When |
|---|---|
| `session` | A focus session starts |
| `suspicious` | He notices you have drifted (the side-eye, before he says anything) |
| `scold` | He tells you off |
| `march` | He sets off to walk over to the window |
| `tick` | Each second of the countdown before he closes something |
| `shut` | He closes the tab or hides the app |
| `relief` | You are back on task after a telling-off |
| `review` | The session is over and he gives the result |
| `ring` | His call rings in the notch |
| `pickup` | The call is picked up, by you or by him for you |
| `hangup` | The call ends, whoever hung up |

## Your agents, in the notch

| Name | When |
|---|---|
| `work` | An agent starts working |
| `approval` | An agent asks for permission |
| `question` | An agent asks you something |
| `finish` | An agent is done. Not played while its terminal is in front |
| `error` | An agent failed. Also when something you did in the island could not be done |
| `rate` | An agent hit its rate limit |

## The island and the hub

| Name | When |
|---|---|
| `open`, `close` | The island opens and closes |
| `peek` | The island peeks out |
| `hover` | The pointer comes onto him |
| `love` | You keep the pointer on him |
| `blip` | A small tap: picking something in the island, a text action starting |
| `pop` | A small confirmation: a card appears, something is copied |
| `approve` | Something was accepted or finished: a dropped file, a text action, a conversion |
| `send` | A chat message or a screen capture is sent |
| `gulp` | He swallows a screen capture |
| `tick` | A step of a countdown (also used by the manager, above) |
| `happy` | The happy emote |

## Kept from the fork, not played by anything now

`greeting`, `greet`, `slap` and `annoyed` are only asked for by the fork's own character
(Mochi), which is not the one shown. `dizzy`, `proud`, `wink`, `yawn`, `attach`, `think`,
`search` and `sleep` are names nothing asks for. They can be wired to the new character's
moments or dropped.

## Not decided

- **Does he speak?** His lines are words in a bubble. Whether he also says them out loud
  (the Mac's own voice), or makes character sounds instead, is not decided and not built.
- **The desk pet has no sounds of its own** (walking, picking up, putting down).
