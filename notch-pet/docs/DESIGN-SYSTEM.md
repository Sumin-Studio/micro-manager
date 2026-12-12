# The cosy system: his call and his words

Simon's redesign in Figma, made into one set of tokens and parts (11 Dec 2026). The file is "Micro Manager: call and bubbles": the call is the frame **Island** (node 17:233), his words are the **Speech bubble** (13:105, shown in 13:135) and your answers are the **Choice** set (13:121). Every number below is read from those frames, not guessed. In code they live in `notch-pet/NotchBuddy/Sources/App/Theme/NotchTheme.swift` as `Cosy` and the `Cosy…` parts at the bottom of that file. Nothing in a view holds its own colour, font, size or shadow.

The feel: frosted cream glass, near-white panes, warm brown words, yellow for him, coral for the little marks, and one glossy teal button. Inspired by a cosy village game, never copied from it: no art, font or name of theirs.

## Colour (`Cosy.Colour`)

| Token | Value | Where |
| --- | --- | --- |
| `glassTop`, `glassBottom` | #FFFDF6 to #F4EEDC (at 84%), the whole at 64% | The island while he is on a call, over the frosted desktop |
| `glassEdge` | #928C82 at 56% | The thin line round the island |
| `pane` | #FFFDFD at 80% | The chat pane and its picked tab |
| `pictureLine` | #7A6A55 at 56% | The line round his picture |
| `wallTop`, `wallBottom`, `floorTop`, `floorBottom` | blue-grey wall, warm desk | His picture's ground until the Blender office is in |
| `bubble` | #FFF8E7 | His speech bubble, the answers' card, "Call ended" |
| `ink` | #6B5640 | Anything said: his lines, yours, the picked answer |
| `inkSoft` | #A38E70 | An answer not picked |
| `tag`, `tagInk` | #F1C564, #6B4A2B | His name tag, and his lines in the chat |
| `mark` | #E0785C | The coral pointer and the "more" arrow |
| `title`, `tab`, `muted` | #4A3B2B, #7A6A55, #A0907A | The picked tab and glass icons, a tab not picked, the call's own small lines |
| `knobTop`, `knobMiddle`, `knobBottom` | #FFFEFA, #FFFBEF (at 43%), #F6F0E0, the whole at 49% | A glass button |
| `accentTop`, `accentBottom` | #5FC7B5 to #30A697 | The teal button |
| `accentEdge` | #205E57 at 38% | The teal button's edge line |
| `accentInk` | #125049 | The teal button's icon |
| `stopTop`, `stopBottom` | #F08F78 to #D55C49 | The red button (the hang-up). Not in the Figma: the user asked for the hang-up not to be green (12 Dec 2026), so this is the teal button's build in a soft coral red |
| `stopEdge` | #6E2B20 at 38% | The red button's edge line |
| `stopInk` | #6A2419 | The red button's icon |
| `accentPicked` | #2A9D90 | The picked tab's icon, the ring while it rings, the line round his picture while he talks |
| `chip` | #FFF8E7 | A small button on the settings page. Not in the Figma: the bubble's cream |
| `chipLine` | #7A6A55 at 22% | Its thin line. Not in the Figma |
| `field` | #F4EEDC at 70% | Where you type a site on the settings page. Not in the Figma |

## Shadows (`Cosy.Effect`)

Each is a `CosyShadow` written as Figma writes it: colour, blur, offset. Figma's blur is twice SwiftUI's radius, so `radius` is `blur / 2`. That was checked against Simon's own close-up of the teal button: down the middle of the button the colours match his within 1 to 3 points out of 255, and the icon's size and place within half a point. Drop shadows are each their own layer (`CosyDrop`) and never show through a see-through fill. Inner shadows are drawn in Figma's order, each over the one before.

| Token | Kind | Value |
| --- | --- | --- |
| `glassDrop` | drop | #3A3442 at 10%, blur 6, y 1.2 |
| `glassGlow` | inner | #F2ECDA, blur 10.8, y -2 |
| `knobDrop` | drop | #3D3024 at 18%, blur 1.7, y 0.65 |
| `knobLight` | inner | white at 88%, blur 1.15, y 1.05 |
| `knobGlow` | inner | #FFFAEB at 28%, blur 0.8, y -0.55 |
| `accentLight` | inner | white at 58%, blur 2.9, y 3 |
| `accentRim` | inner | black at 85%, blur 4, over `accentLight` |
| `accentDrop` | drop | black at 15%, blur 5.5, y 4 |
| `accentLip` | drop | white at 36%, blur 4, y 2 |
| `accentPress` | inner, on the icon | black at 40%, blur 2.4, y 1.2 |
| `bubbleDrop` | drop | #4A3B2B at 14%, blur 10, y 3 |

The teal button, bottom to top: its shadow on the glass (`accentDrop`), a line of light on the glass under it (`accentLip`), the teal from light to deep, light along its top inside (`accentLight`), dark all round its inside edge over that (`accentRim`), the faint edge line, and the icon in deep teal with `accentPress` inside its top so it looks pressed in. The "Rim" circles in the Figma frame are hidden there, so they are not drawn.

## Glass (`Cosy.Glass`)

Figma's Glass effect, by the numbers in Figma's effect panel (`CosyGlassSpec`). The user pointed at it: the island and the glass buttons are glass, not flat colours.

| Token | Where | Frost | Refraction | Depth | Light | Angle | Dispersion |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `island` | The island (17:233) | 27 | 0.8 | 20 | 0.8 | -45 | 0.5 |
| `button` | A glass button (18:323) | 4.5 | 0.21 | 3 | 0.32 | -90 | 0 |

How each is drawn:

- **Frost.** The island frosts the desktop picture at the top middle of the screen (`CosyDesk`, blurred by `CosyFrost` at half the frost, as Figma's blurs are). Seeing what is really behind the island would mean reading the screen, which macOS asks the user for, and the app never asks. So, as in the Figma, where the glass frosts its own backdrop, the colours of the desk show through and windows under the island do not. The picture is read again when a call opens and the desktop picture or the screen changed. With no picture to read (a moving desktop) it falls back to the system's frost. A button's frost is not drawn: what is behind it is the island's own smooth glass, which a frost does not change.
- **Light.** `CosyGlassLight`: a soft line of white just inside every edge, as bright on the edges facing away from the light as on the ones facing it, the way glass catches light going in and coming out. `Cosy.Glass.shine`, `soft` and `reach` turn Figma's light, depth and angle into SwiftUI's. They were set by reading the island's top, left, right and bottom edges and a glass button, pixel by pixel, in the Figma frame's own picture and in the app's, over Figma's own backdrop: they match within 2 to 4 points out of 255.
- **Refraction and dispersion** bend and split the colours of what is behind at the edge. Over a smooth frosted desk they show next to nothing, and drawing them would mean bending the desk picture itself, so they are kept as numbers and not drawn.

## Type (`Cosy.Words`)

| Token | Font | Where |
| --- | --- | --- |
| `line` | SF Pro Rounded Semibold 15, 22 tall (`lineSpacing` 4) | Every line he or you say, the answers |
| `name` | SF Pro Rounded Bold 13 | His name tag |
| `title` | SF Pro Rounded Bold 15 | His name while it rings, "Call ended" |
| `small` | SF Pro Rounded Semibold 12 | The call's own lines, the band while it rings |
| `tab`, `tabIcon` | SF Pro Heavy 11.5 and 11 | The pane's tabs |
| `callIcon` | SF Pro Heavy 19.3 | Every icon on a call button |

`lineNS`, `nameNS` and `smallNS` are the same for the desk box, which is AppKit.

## Space, corners, lines, sizes

- **Space**: the pane 12 in from the island's right and bottom edges; 12 between the call buttons; inside the pane 20 at the sides and bottom and the first chat line 20 down; 14 round the words of one of his lines and 10 between lines; the bubble 26 top and bottom (32 with the arrow) and 24 at the sides; the answers' card 10/10/10/16 round, each answer 6/8/6/12 with 8 from the pointer; the name tag 5 by 14.
- **Corners**: island 48 (bottom only), pane and picture and his lines 36, bubble 30, answers' card 22, the tab's top 10, and 11 where the tab curves into the pane. The call's corners are plain arcs (Figma smoothing 0, `callStyle`); the bubble's are smoothed (0.6, `bubbleStyle`).
- **Lines**: island 0.75, picture 1, glass button 0.55, teal button 0.5.
- **The settings page** (not in the Figma yet): 18 between one setting and the next, 8 from a setting's name to what is under it, 6 between small buttons, and 7 by 12 round a small button's words.
- **Sizes**: call buttons 46; tabs 94 by 32; pointer 10 by 12; arrow 18 by 13; tail 30 by 22; the name tag leans back 4 degrees.

## Parts

| Part | What it is |
| --- | --- |
| `CosyGlass`, `CosyGlassTint` | The island's surface on a call: its shadow, the desk frosted behind it (`CosyFrost`), the cream tint and glow, the glass light and the line. |
| `CosyGlassLight` | Figma's glass light on an edge, from a `CosyGlassSpec`: on the island and on every glass button. |
| `CosyDesk`, `CosyFrost` | The desktop picture at the top middle of the screen, and its frost. |
| `CosyNameTag` | His name on the yellow tag, leaning back. On his picture's corner and his bubble's. |
| `CosyGlassFace`, `CosyAccentFace` | The pale glass and the glossy teal, in any shape. |
| `CosyGlassKnob`, `CosyGlassButton` | A round glass button (your mic, your camera, the decline with its ring running out). |
| `CosyAccentKnob`, `CosyAccentButton` | The round glossy button: teal to pick up, red (`tone: .stop`) to hang up. Same shadows on both. |
| `CosyPressStyle` | Brighter under the mouse, sinks when pressed. |
| `CosyTabPaneShape` | The chat pane with its picked tab growing out of the top, one shape. The tab glides to the one picked. A tab at the pane's end runs straight down into its side: the tab's curve and the pane's corner shrink together as the room between them runs out. |
| `CosyChipStyle` | A small button on the settings page: a cream pill with a faint line, or the tag's yellow for the one that does the thing (`strong`). Not in the Figma. |
| `CosyFlow` | Small buttons in a row that goes on to the next row. |
| `CosyLineShape` | One of his chat lines: round but for the corner nearest him. |
| `CosyPointer`, `CosyArrow` | Figma's own coral pointer and arrow paths. |
| `CosySpeechBubble` | His words out of the call, with the name tag and, when you can answer, the arrow. |
| `CosyChoices` (ManagerBubble.swift) | Your answers: the cream card, one to a line, the pointer by the picked one (the first, or the one under the mouse). |
| `CosyDrop`, `CosyShadow`, `.inner(_:)` | How a Figma shadow is drawn. |

## Where each is used

- **Ringing** (`incoming`, 440 by 104, corners 32): not drawn in Figma yet, so it is made from the parts: the glass, his small picture with teal lines going out, his name and the meeting, a glass decline whose ring runs out, and the teal pick up.
- **The call** (`call`, 640 by 298, corners 48): his picture at (15, 43), 180 by 185, with the name tag on its corner and a teal line round it while he types; the three buttons under it at y 235; the pane at x 204 with Chat and Settings tabs beside the notch. In the chat his lines are yellow, yours are plain words on the right, the call's own are small in the middle. They start at the top, and once the pane is full only the newest lines that fit whole are shown: nothing is cut or faded at the top. Your answers are at the bottom right of the chat, one under another, with the coral pointer by the picked one, and no card behind them: the chat is their card (the user found the cream card there awkward, then buttons wrong in a chat, and asked for the pointer list "without bg the border"). Settings shows what the call is (meeting, length, auto-answer, notes, your mic and camera) and changes nothing. "Call ended" covers his picture in cream.
- **Under the notch**: `CosySpeechBubble`, 340 wide, with the answers' card hanging off its bottom right (23 out, 8 up), as in 13:135.
- **On the desk**: the desk box is the same bubble (`DeskPetHost.applyStyle`): cream, corner 30, no line, the warm shadow, his words in `line`, and the answers inside it under his words with the coral pointer (`DeskStyle.chipPointer`).

## Not done yet

- The desk bubble's tail ("Tail on when he is out on the desk") is not drawn: the desk box sits beside him, not over him, so it has nowhere to point yet.
- On the desk the answers are inside the bubble, not in their own card as in 13:152.
- The office backdrop is two plain colours until the Blender scene is made.
- The settings page (the call's second tab) has no Figma frame: it is made from the system's colours and type, with three tokens and two parts of its own (above). It wants a design.
- The user's own pet model (a GLB) is not on the settings page yet.
