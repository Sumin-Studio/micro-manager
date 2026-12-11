# Notch Pet — Design

## Visual Direction
The island stays Coucou's: pure black, notch-shaped, invisible until needed. All design effort goes into two things: the **placeholder avatar's motion vocabulary** (which transfers to Simon's 3D character) and two new cards (Convert, Text result) that must look native to the existing island. The placeholder is honest about being a placeholder: one geometric body, one accent color, expressive through motion rather than drawing. Think a small amber capsule with a dark visor, closer to a friendly appliance than to a mascot. Nothing white and round.

## Colour Palette
- Island background: `#000000` (unchanged, must merge with the notch)
- Avatar body: amber `#FFB020`; visor/eyes `#111111`; mouth interior `#2A1A05`
- State tints (body hue shifts): working `#4C9AFF`, alert/waiting `#FF5D5D`, happy `#7ED957`, listening `#B98CFF`
- Card surfaces: inherit Coucou's existing card tokens; do not restyle.

## Typography
- Inherit Coucou's SF Pro usage in cards. No new fonts.

## Motion (the real design surface)
Springs only: response 0.28–0.45s, damping 0.7–0.85. No linear or ease-in-out curves on the avatar.
| State | Body | Eyes | Trigger |
|-------|------|------|---------|
| idle | slow breath, scale 1.00↔1.03 over 2.4s | blink every 3–6s, drift with cursor | default |
| sleeping | sinks 2pt, breath slower | visor dims to 60% | no sessions for 60s |
| following | leans toward cursor up to 6°, body squashes toward it | track cursor on a sphere | drag entered island |
| mouthOpen | mouth slot widens as file nears | wide | drag within 60pt |
| gulp | suck: scaleX 0.97 → 1.14, scaleY 1.06 → 0.82 → 1.10 → 1.00 | squint | file dropped |
| chew | two side-to-side jaw offsets, 0.28s | closed | after gulp |
| digest | shrinks to a box, progress bar | hidden | conversion / upload running |
| happy | hop 8pt with overshoot, body tints green for 0.6s | upturned | task finished |
| alert | shake ±3pt, tints red | wide | permission or question waiting |
| working | gentle bob, tints blue, visor scanline | half-closed | agent running |
| listening | leans in 4°, tints violet, small pulse | open | text action received |
| dizzy | wobble, eyes spiral | spiral | user pokes repeatedly (kept from Coucou) |

## Spacing & Radius
- Inherit the island's constants (`USC`, `IslandConst`). Avatar hitbox 62pt in the choose row, 20pt in the compact bar.

## Key Components (new)
- `Avatar` protocol + `AvatarState` enum + `AvatarHost` SwiftUI view that picks a renderer from Settings.
- `PlaceholderAvatar` (Canvas renderer) and `SceneAvatar` (SceneKit USDZ renderer with a built-in sphere fallback).
- `ConvertCard`: list of 3–5 target formats as pills, one tap converts, result row with Reveal / Copy.
- `TextResultCard`: original (dimmed) above, result below, Replace / Copy buttons, action name as the header.

## The manager's call
When he notices you drifting he calls you, and the notch grows into his call. For now it is a dark video call laid out as the usual meeting app has it (the user's ask, 11 Dec 2026). Two views, both the island's own: `incoming` (a 440 pt dark pill: his round picture with blue rings going out, "Manager" and the meeting's title, a red decline whose thin white ring runs out as it rings, and a green pick up) and `call` (the full width, 300 pt: a top band clear of the notch with "Taking notes" and a red dot on one side and how long the call has run on the other; his picture on the left at 348 by 196 with his name in white at its bottom left, and a blue line round it while he types; the chat beside it as plain lines with a name and a time over each run, and your answers as round-ended buttons under it; and a row along the bottom with the time and the meeting's name on the left, your mic, your camera and the red hang-up in the middle, and the people and chat icons on the right). There is no closing countdown on the call: he only counts down and closes from your window, out on the desk. He is the island's one character, moved into the picture and cut to it. What sits over him (his name, the blue line, "Call ended") is a layer above him. There is no picture of you: he is the only one on screen. Whatever he says under the notch or on the desk is words alone with no box, white with a dark edge so they read on anything, with the same answer buttons. Every colour and font is a `meet…` token in `NotchTheme`.

When he gets cross he leaves the call and drops out of the notch onto the desk. He is never on a call and on the desk at once. On the desk his words go in his text box, with your answers as small buttons under them (`chip…` in `DeskStyle`, filled from the notch's pill colours).

## Screens
- Compact bar / notch (existing)
- Expanded island with drop sequence → Choose card (now: Convert · Ask Claude · Email)
- Convert card → result
- Text action flow: avatar listening → result card
- Settings → Avatar page: renderer picker, 3D model file picker, state preview strip
