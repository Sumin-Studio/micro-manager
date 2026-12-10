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
When he notices you drifting he calls you, and the notch grows into his call. It is in the chrome look the user picked from a phone's music player (Y2K), kept crisp as the post is: near-white panes with one thin grey line round each part, almost no shadow, pink only on the picked tab and the one pink button, and a tab bar in a sunk lavender tray whose picked tab is a white tongue cut out of the pane above. Two views, both the island's own: `incoming` (a 440 pt pill holding a player bar: his picture as rounded album art poking out over the bar's top with grey rings going out, "Manager" and a "1:1" tag, the meeting's title, a white dial for decline whose thick horseshoe runs out as it rings, and the pink answer button) and `call` (the full width, 298 pt: a top band clear of the notch with "Taking notes" on one side and the meeting's name and clock on the other; his picture on the left at 204 by 186 with his name tag at its bottom left, and under it, only under it, a bar with the call's buttons, your mic, your camera and the pink hang-up; and the chat on the right, the whole height, with your answers as its tab bar). There is no closing countdown on the call: he only counts down and closes from your window, out on the desk. He is the island's one character, moved into the picture and cut to it. What sits over him (his picture's thin dark edge, his name tag, "Call ended") is a layer above him. There is no picture of you: he is the only one on screen. His card under the notch and his box on the desk take the same look, drawn to match each other. Every colour and font is a `chrome…` token in `NotchTheme`.

When he gets cross he leaves the call and drops out of the notch onto the desk. He is never on a call and on the desk at once. On the desk his words go in his text box, with your answers as small buttons under them (`chip…` in `DeskStyle`, filled from the notch's pill colours).

## Screens
- Compact bar / notch (existing)
- Expanded island with drop sequence → Choose card (now: Convert · Ask Claude · Email)
- Convert card → result
- Text action flow: avatar listening → result card
- Settings → Avatar page: renderer picker, 3D model file picker, state preview strip
