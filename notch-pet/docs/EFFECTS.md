# His effects

When the manager catches you, a manga-style burst comes out of him: bold Japanese words,
halftone dots, a flash and a shake. Then he speaks. This file says what plays when, and
how to change it.

**It is his size, and it stays round him.** The words belong next to the mascot while he
walks about and does his thing: they do not appear over the screen. So an effect takes
its size from him and not from the screen. Everything in it (the words, how far it
spreads, the spark, the shake) is a share of one height, and that height is 4 times half
his own height, which is twice his size ("All of them", at the top of His effects). The
bang's letters come out about a fifth as tall as he is, 32 points when he is out on the
desk at 144 points tall. In the notch, where he is a few points tall, the height is held
at 170 points so the words can still be read (`EffectArt.least`). The burst, the flash
and the impact frames are held to him and his words together, so a hit is a burst round
him and not the whole screen going white.

**They are little reactions, against him.** The user, seeing them on his 240 point cat
(12 Dec 2026): "the big text [is] just a bit too big, especially when it's marching
menacingly. That one is way too big, and they're next to the head. It should be a lot
closer to the actual model itself. It's very detached and very far away. They're almost
like little micro reactions." Before that the height was 9 times half his height, a word
by him started half a body away from him, and the rumble's letters stood two and a half
bodies out on either side. Now a word over him starts at the tips of his ears, a word
under him at his feet, and the rumble's letters stand at his flanks (`EffectArt.tuckOver`,
`tuckUnder`, `flank`). `EffectOverlay` measures him, not his view: half his height on the
desk and in his call picture.

To check: `MicroManager.app/Contents/MacOS/MicroManager -effectPictures /a/folder` draws
every effect round the real cat at his desk size into three sheets and quits, with
nothing on screen: `effects-low.png` (he is low, so the words go over him),
`effects-high.png` (he is high, by a tab, so they go under him) and `effects-notch.png`.
`-effectPicturesScale 6` tries another size.
The user asked for this after seeing them on screen: "they're quite big ... these words
should be around the mascot ... It's actually anchored to the app itself."

The look is a placeholder, like everything else he wears. It follows a picture the user
gave as the reference (a poster of a burger with ダブル and バーガー on it) and
[an article on impact frames](https://indieforgames.com/procedural-impact-frame-vfx-shader-particles/).
What the picture shows, and what is copied here:

- **The letters are big, heavy and blocky, with soft corners, and they lean a little.** One
  solid colour, cream. No line right on them, no fade, no shine.
- **The colour is behind them.** Solid bulges, orange then red then orange, follow the
  word's shape, each reaching further out than the last. That is what gives it depth, and
  the colours say what kind of moment it is.
- **Everything is a solid colour.**

The colours follow a cosy village game the user gave as the look (11 Dec 2026: "our art
style is more animal crossing so we gotta tone our colours down and try match their art
style in terms of colours and line work"). Cream letters with one warm brown line
round the whole word and nothing more on them: stacked colour outlines were "too many
colours going on the text". The moment's colours (coral, peach, mustard, sage, leaf,
teal, mist, rose, blush) are only on what is round the word. The words are small next to
him, about his head's width: at first they were "way too big compared to the pet". Warm brown takes the place of black
everywhere: the line, the shade, and the dark of an impact frame (cocoa, with cream
spikes). It is inspired by that look and copies nothing of the game's. The colours are
quiet already, so "Muted" and "Paler" start near 0.

Before that the colours were a Y2K set (sky blue, cyan, lime, lemon, mint, pink, an orange
red and a slate, muted). The user had found them "too neon" at full strength and "too
washed" with white mixed in. That set is gone, but its colours can still be picked.

Two posts on X were also given, and could not be opened (X wants a login). Every word,
number and colour below is there to be changed.

## Where it shows

- **It comes out of him, wherever he is.** In the notch, the burst fans out under the
  notch. When he is out on the desk (marching over, standing at a window), it comes from
  where he stands.
- **It has no edge.** The burst thins away to nothing with distance from him. Nothing is
  drawn in a box.
- **It never gets in the way of the mouse or the keyboard.** Clicks go straight through it,
  and the app does not come to the front.
- **Reduce Motion** (System Settings, Accessibility, Display) takes away the flash, the
  shake, the words flying in and everything of a hit (below). The words still show and fade.

## What plays when

**Sound effects are Japanese. Anything he says is English.** The big word is a sound
effect: a bang, a stare, a gasp, clapping. It can be in any Japanese script. Whatever he
says to you, or that explains what is going on, is in English, because the people this is
for read English: the line under the big word, his speech bubble, and what he says after
tidying the desk. The user asked for this: "when it's explaining what it's doing, or if
it's actually talking to the user (not just making the sound effect), it should be in
English." Before that, three of the big words were things he said, in Japanese (よし！,
集中！ and お疲れ様！). Each is now a sound effect with an English line under it.

| Moment | When | Big word | Under it | Then he speaks |
|---|---|---|---|---|
| `suspicious` | he first notices something off task: two seconds on a banned site | ジーッ… (a stare) | | no: the side-eye says it |
| `scold` | he catches you | えっ！？ (a gasp) | What are you doing!? | yes |
| `march` | he sets off to come and look, from his spot or as he lands from the notch. It goes with him as he runs | ゴゴゴゴ (a rumble), down either side of him | | yes |
| `count` | the last three seconds before he closes it | 3, 2, 1 | | no: the bubble is counting |
| `shut` | he closes it, on the frame his arms come down | バンッ！ (Bang!) | | no |
| `thump` | you poke him and he thumps the desk back | ドンッ (Thud) | | no |
| `relief` | you leave the site after he has set off for it | ニコッ (a smile) | Back on task! | no: he says nothing |
| `session` | a focus session starts | シャキーン (snapping to attention) | Focus time! | yes |
| `review` | a focus session ends | パチパチ (clapping) | Good work! | yes |

At `scold` the 3D model also plays its `notice` clip once: the start he gives as he catches
you. See the animation list in [AVATAR.md](AVATAR.md).

"Then he speaks" is the speech bubble under the notch. It waits for the effect: each
effect has a "Speaks after" time.

## The letters

The words are block print.

- **Heavy sharp letters in one solid colour, leaning.** White to begin with. The font is
  Hiragino Sans W9, the heaviest plain one that comes with macOS, swollen a little more
  ("Swell") to make it bolder still, with its corners kept sharp. Kanji, the small kana and
  marks like ！ and ？ swell less than the rest: swollen as far, their gaps close up and
  they read as something else. Any font on the Mac that can draw the words can be picked
  instead.
- **Up to three bulges behind them**, in solid colours, each reaching further out than the
  last and stepped a little down and to the right. The deeper of a moment's two colours is
  the one next to the letters, so that white letters stand out against it. Their corners are round: that is the
  bulge. The letters' own corners stay sharp.
- **The colours carry the meaning.** Orange red is the telling-off colour: with pink when
  he catches you, with lime for the bang, with lemon for the countdown, with slate for the
  march. Mint and slate for the stare. Lemon and green for "good", cyan and blue for a
  session starting, pink on pink for a session ending. The line under the big word is
  white like the word, half its size, and jumbled and wiggled a third as much, because it
  is there to be read. A space between two English words is wide enough that the bulges
  do not close it.
- **Two rows.** A big word of four letters or more is set in two rows, like the burger
  picture: some letters on top and the rest under them, stepped to the right, so that it
  is not all in one line. "Top row" is how many letters go on top (none is all in one
  row), "Rows step" how far the lower row sits to the right, "Rows apart" the gap between
  them and "Row 2 size" the lower row's size. The bulges of both rows run together into
  one shape. バンッ！, えっ！？, ジーッ…, パチパチ and シャキーン break after two letters. Words
  of three letters stay in one row, and so does a word that runs top to bottom or down
  either side of him. The two biggest words are a little smaller than they were in one
  row (sizes 0.19 and 0.17), because two rows are twice as tall.
- **No colour behind the words, to begin with.** There was a ground with fat rays in the
  bulges' colours, fanning out from him and fading away at its edges ("Rays"). The user
  saw it and asked for it to go: "just take away those ray effects in the background".
  So the bulges alone carry the colour. "Rays" and "Rays fade" are still there as
  sliders, at none.
- **Jumble** turns, lifts and sizes each letter a little, for good. **Wiggle** keeps each
  letter turning, bobbing and squashing while the word shows, as a wave along the word,
  with each bulge a beat behind the one before. It is redrawn in steps ("Drawn at": 12 a
  second is "on twos"), like hand-drawn animation.
- A line round the letters, a shadow, a shine, a fade from one colour to another and
  rounded letters are all still there as controls, and all off to begin with.

## A hit

Some moments are a hit: something lands. They are drawn the way hand-drawn animation and
fighting games draw one, and the impact frames follow the article above: the picture snaps
to two tones, with sharp shapes pointing at where it landed, for a frame or two; a double
flash, white then black, reads as a harder hit than one; then fast streaks and a short
shake; and it all moves in steps, not smoothly. Every part of it has a control.

What happens when he shuts a tab, in order:

1. **He winds up.** His arms go up, and the screen round him dims while thin lines are
   drawn in toward him. This lasts until his arms come down.
2. **The hit lands on a marked frame.** The model's `close` clip has a mark on the frame
   the arms land (see "Hits" in [AVATAR.md](AVATAR.md)). The bang, its sound and the tab
   closing all wait for that frame. With a model that has no mark they come after 0.7 s.
3. **Hit-stop.** He freezes for a few frames, turns white and shakes. That part is his
   own, set under Studio, "When something lands".
4. **Impact frames.** The first frames of the effect, one 24th of a second each, are two
   tones and nothing between: white with black marks, then black with white, then the
   second bulge's colour with black. The marks are fat sharp spikes that run into one mass far out,
   thin lines between them, and a spiked spark, all pointing at where it landed. Each frame
   draws them anew. The order can be typed.
5. **The burst.** The word slams in. A spark, two rings along the ground and fast streaks
   come from where it landed, moved in steps, and the smears of his arms linger for two
   frames. Everything drawn is kicked up and down for a third of a second.

`scold` uses two impact frames and nothing else, as the shock of being caught. `thump` is
a small hit of its own. The other moments have none of it.

**Only what the app draws can shake.** The burst, the words and he himself shake. Other
apps' windows cannot be moved or flashed by this app, so the "screen shake" is the shake
of everything he puts on the screen.

**One flash, not a strobe.** The impact frames are three frames at most by default, once.
The countdown, which repeats every second, has none. The article says the same: keep them
brief, do not repeat them fast, and let them be switched off (Reduce Motion, or "Big
effects" below).

**He does not turn into a flat shape.** The article inverts the whole picture for the
frame. This app can only draw over the screen, not change what is under it, so the frame is
drawn round him and he flashes white (see "When something lands" in Studio).

## Changing them

**In the app: the hub, Studio, His effects.** Pick a moment. The picture shows the effect
at any point of its time (drag the slider, or press Play). The dot in the picture is him:
switch it between the notch and the desk to see both. "Show on screen" plays it for
real. Everything is saved as you change it.

A hit goes by too fast to see, so there are three ways to slow it down:

- **Frame by frame.** Under the picture, the first ten frames of the effect side by side,
  one 24th of a second each, drawn by the same code as the real thing. An impact frame
  says which tone it is. The shut also shows the screen dimming while he winds up. Click
  a frame to hold the big picture there.
- **Plays at.** Play runs at full speed, half, a quarter or a tenth.
- **Back a frame, On a frame.** Either side of the slider, one frame at a time.

Under the frames is a switch for each part: Impact frames, Flash, Spark, Ring, Streaks fly
out, Smears of his arms, Focus lines, Dots, Shake and Whitens. What is switched off goes
from every frame at once. Switching one back on puts it at the amount it came with.

Focus lines (the thin black lines drawn in toward him) and Whitens (a pale haze round
him) are off for every moment to begin with. The user did not like the black lines, and
the haze reads as a glow now that the effect is his size.

The pictures in Studio are close in on him, so that an effect his size fills them.
"Show on screen" plays it at its real size.

What can be changed for each moment:

| | |
|---|---|
| Big word, Under it, Mark | The words. The big word is a sound effect, the line under it is what he says, in English. Mark is a small extra by the big word's corner, like !? |
| Under it size | how big the line under the big word is, as a share of the big word's letters |
| Font | Blocky, Round, or any font on this Mac that can draw the words |
| Swell, Sharp corners | makes the letters heavier still, with their corners kept sharp or rounded |
| Wide, Lean | how wide the letters are drawn against the font's own width, and how far they lean |
| Close together | how far each letter sits over the next. Below nothing, they stand apart |
| Top row, Rows step, Rows apart, Row 2 size | the big word in two rows: how many letters go on top (none is one row), how far the lower row sits to the right, the gap between the rows, and the lower row's size |
| Bulge 1, 2, 3 | how far each bulge reaches past the one before. None leaves one out |
| Bulges step | how far each bulge is pushed down and to the right of the one before |
| Rays, Rays fade | a cloud of colour with fat rays behind the words: how far it spreads and how strong it is, and how soon it fades away. None to begin with, for every moment |
| Line, Shadow, Shine, Shine width | a line round each letter, a hard shadow and a shine. All none to begin with |
| Jumble | how far each letter is turned, lifted and sized, for good |
| Wiggle, Wiggle speed | how far each letter moves while the word shows, and how many times a second |
| Drawn at | how many times a second the wiggle and what flies out of a hit are redrawn |
| Muted | how much of each colour's own grey is mixed into everything behind the words: the bulges, the rays, the dots, the line under the word and the mark. It takes the neon out without making anything lighter. Nothing is the colours as picked, which is loud |
| Paler | how much white is mixed into those same colours. A little softens them. A lot makes the colour round the white letters read as a glow |
| The colours | twelve pickers, each one solid colour: Word, Word lower (only if the word is to fade: the same as Word, it does not), Line, Bulge 1, Bulge 2, Bulge 3, Shadow, Under it, Mark, Dots, Burst dark (the focus lines, the black impact frame, the dimming), Burst light (the flash, the white impact frame) |
| Use these letters and colours for every moment | puts this moment's font, letters and colours on all nine |
| Where | by him, down either side of him, or the middle of the screen |
| On | switch one moment's effect off |
| Impact frames, Flash, Spark, Ring, Streaks fly out, Smears of his arms, Focus lines, Dots, Shake, Whitens | a switch for each part of the burst and of a hit, under the frames |
| Top to bottom | the big word written downward |
| All of them | how big every effect is next to him: one slider for all nine. 2.7 times his size to begin with |
| Size | the big word's height. Shown as a share of his size, and in points for when he is on the desk |
| Spreads | how far the burst goes from him before it has faded away. It always reaches far enough to hold him and his words |
| Tilt, Shake, Whitens | the big word's slant, how hard it shakes, how much the burst whitens what is under it |
| Stays for | how long the whole effect lasts |
| Speaks after | how long he waits before he speaks |
| Impact frames | how many stark frames come first, 0 to 4 |
| Their order | one letter a frame: w is white, b is black, c is the second bulge's colour, muted like the rest. It starts over if there are more frames |
| Their black | how black the black frame is, and how far the screen dims while he winds up |
| Spark | the size of the spiked spark where it lands. None switches it off |
| Ring | how strong the rings along the ground are. None switches them off |

The dimming while he winds up comes before the effect's own time starts, so the slider
does not reach it. It is the first picture under Frame by frame, and "Show on screen"
plays it.

**By hand:** the changes are kept in `~/Library/Application Support/NotchBuddy/effects.json`.
It lists only what was changed: the moments that were touched, and for each one only the
values that are not as they came. So when the way a moment comes is changed in the app,
everything left alone about it follows. Delete the file to get every effect back as it
came. "All of them" is not in it: that is kept with the app's other settings. A colour is written as "#RRGGBB" and the font by its PostScript name:

```json
"shut": { "colour": "#FFFFFF", "band1": "#D6DE3A", "band2": "#F25C2A", "band3": "#D6DE3A", "font": "HiraginoSans-W9", "topRow": 2 }
```

**In the code:** how each effect comes is `Effect.plain(_:)` in
`NotchBuddy/Sources/App/Effects/Effect.swift`, colours and letters included. The drawing
is `EffectArt.swift` next to it: `Lettering.word` sets a word letter by letter and
`EffectArt.stamp` draws it.

## Anger marks

The anime anger mark: four bent strokes in a cross, in a muted dark red with a thin white
line round it. It sits by his head for as long as he is cross, and it throbs.

- **When.** He has one while he tells you off, two while he marches over and counts down,
  and three while he shuts it. Each one pops in a moment after the one before. They go
  when he calms down.
- **Where.** Up and to the right of his head, with the second up and to the left and the
  third down his right side. They are drawn in his own view, in the notch and out on the
  desk, so they go where he goes. They are not part of the burst and do not wait for it:
  they show with "Big effects" switched off too.
- **How big.** The first is 46% of his body's width, the others smaller. Sized from him,
  like the rest.
- **How they move.** A pop (small, too big, itself), then a swell on each beat, two beats
  a second, leaning one way and then the other. Redrawn 12 times a second, so it steps
  like hand-drawn animation. With "Reduce motion" on they hold still.

Studio has a card for them, "His anger marks": three stand-ins for him with one, two and
three marks, playing, over a desk grey or the notch's black. Its controls:

| Control | What it is |
| --- | --- |
| On | Off, he never has them |
| At most | One, two or three |
| Mark, Its line | The two colours |
| Size | The first mark, as a share of his body's width |
| Thickness, Strokes apart, Bend | The shape of the four strokes |
| Line round it | The white line, 0 for none |
| Where, How far out, Tilt | The place of the first mark round him |
| Throb, Beats, Redrawn | How much it swells, how often, and how stepped |

What you change is kept in the same file as the effects, under `marks`, and like them
only the values you changed.

**In the code:** `NotchBuddy/Sources/App/Effects/AngerMark.swift`. `AngerMarks` is the
numbers, `AngerMarkArt` draws them and `AngerMarksLayer` is the view that `AvatarHost`
(the notch) and `DeskAvatarView` (the desk) put over him. How many he has comes from his
state: `AngerMarks.count(for:)`.

## Switching them off

Hub, Manager, "How he tells you":

- **Big effects**: on to begin with. Off, he goes back to the side-eye and the bubble.
- **Say it out loud**: off to begin with. On, he reads his lines in the Mac's own voice.
  In the countdown he says the whole line once and then only the numbers. The voice is a
  placeholder too: its speed and pitch are two numbers in `Manager/Voice.swift`.

## Checking one without a session

Only in a practice run (see the repo's CLAUDE.md for how to start one):

```bash
open -g "micromanager://manager/effect?name=scold"
```

plays it for real. With a time, nothing shows on screen and that moment of it is drawn
into a picture instead (the log says where):

```bash
open -g "micromanager://manager/effect?name=scold&at=0.7"
```

Add `&where=desk` to draw it as if he were out on the desk, and `&say=2` to put a number
into `count`. A time below 0 draws the dimming before a hit: `&at=-0.3` is three tenths of
a second into the wind-up. The impact frames are at 0, 0.045 and 0.09.

The picture is a 1280 by 800 screen with him about as big as he is on one, so it shows
how big the effect is on a screen. `&scale=8` draws it with "All of them" at that many
times half his height (4 is as it comes), for that one picture.

`&try=` draws the picture with some values put in, by the names the file has, and saves
nothing. A colour goes in without its #:

```bash
open -g "micromanager://manager/effect?name=shut&at=0.5&try=slant:18,band2Width:0.25,band1:FF4FD8,band2:7A2BFF"
```

The anger marks have a picture of their own: three stand-ins for him, over grey and over
black, this long after he got cross. `&try=` works here too:

```bash
open -g "micromanager://manager/marks?at=1.3&try=size:0.6,colour:AA3344"
```

`open -g "micromanager://avatar/closing"` puts the notch character in a cross state for
four seconds, marks and all.

In a practice run the log also says when his arms came down and what the clip marks:
`manager: his arms came down after 0.61 s (the clip marks it at 0.58 s)`.

## Not done, not checked

- **The anger marks.** Drawn into pictures at three moments, and seen on the 3D octopus
  in captures of the notch window (one mark and three) and of the desk window (marching,
  two marks). Nobody has watched them throb, no control on the Studio card was dragged,
  and they were not looked at over a busy wallpaper. The mark is my own drawing after the
  picture the user gave, not a copy of it.

- **The reference.** The letters and the colour behind them were set against the burger
  picture by eye, in stills. Its letters are a display face this Mac does not have, so
  the nearest heavy plain one stands in. The two posts on X could not be opened. The
  article has no numbers or pictures to match: the timings and sizes here are my own.
- **His size, on a real screen.** How big the effects are next to him was judged from
  pictures of a 1280 by 800 stand-in screen with a dot for him, in the notch and on the
  desk. It was not played on a real screen after the change, and not with the real
  mascot beside it. The "All of them" slider was drawn into a picture of the Studio page
  and not dragged.
- **The letters, watched.** Every moment was drawn into a picture, and the wiggle at three
  moments of it. Nobody has watched it move. The two rows were looked at in five moments,
  in the notch only: not out on the desk, and not with a word of your own.
- **Studio's frames and switches.** The frames, the speed chips, the frame buttons, the
  switches and the row sliders were drawn into a picture of the Studio page. None was
  clicked. The pickers and the font menu were drawn into
  a picture of the Studio page and not tried by hand.
- **A hit, watched.** Each moment of it was drawn into a picture. The freeze and the flash
  on him were captured in the notch as they happened, and the shut was played once for real
  and captured: an impact frame, the bang, the word thinning away. That is a few captures a
  second, not someone watching, and the dimming before the hit was not caught in one.
- **Sound.** Each moment already asks for a sound of the same name (see
  [SOUNDS.md](SOUNDS.md)), and there are no sound files yet.
- **More than one screen.** The burst shows on the screen he is on. That was run on one
  screen only.
- **The voice out loud.** In a practice run the log says what he would have said. It was
  not played.
