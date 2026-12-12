# Plan: Micro Manager

A desk pet and a notch pet in one Mac app, with one character, who also manages you. Written 7 Dec 2026, last updated 8 Dec 2026.

Two parts are the user's and can run alongside everything else: the UI design (step 6) and the 3D octopus (step 5). The user is modelling him. The rig and a first pass of every animation are now made by a script, on a rough stand-in octopus, so that the user's model can go onto a rig that already works and the tuning can start from something. See "Step 5: the octopus rig, the Studio and the effects".

## Where it stands (12 Dec 2026)

The user tried the first installed build and said the flow was wrong: old UI, and a focus session nobody asked for. What it is now, in their words: a very simple tool. He rings to set the day up (working hours, banned sites, remembered), then lives on the desk and smokes, watches for those hours, tells you off, closes the tab, and tidies files when asked on a call. That is built on the `mvp` branch: see "The day" in `CLAUDE.md` and "How it works" in `README.md`. The fork's UI is switched off (`Features.classic`), not yet deleted.

Later the same day the user asked what decides between a call and the screen, and settled it: "it's a pet that lives on your screen, so calls should be really for setting things up." So he no longer calls when you drift. He asks, tells you off and closes the tab out on the desk. After three quiet minutes at his spot he says on a short call that he is going back to the office, and leaves the screen (`Office` in ManagerKit). In the office nothing of him is drawn. That, and stopping the notch copy of him from drawing while he is on the desk, is the fix for the idle processor use (it was a fifth of a core: two 3D views, both always drawing). The hang-up button is red now, and his breath of smoke comes out in front of his face.

Then the user tested on the MacBook and cut it down hard (still 12 Dec 2026). "This is being way too careful. If I get caught on X, 3, 2, 1, countdown, close ... way too many dialogue boxes as well, way too many chances, and way too much explanation ... Is my manager giving me 10,000 outs? No, he just calls me out and changes it. Even the writing style, it's very overly too much. It's just: say straight to the point." So:

- **Caught.** About five seconds on a banned site and he runs to the window, says a few words, counts 3, 2, 1 and shuts it (`Ladder` in ManagerKit: 5, 7, 10). No side-eye, no telling-off, nothing to answer, no "Reopen", no words after. He walks back to his spot.
- **His lines** are a few words each (`Lines`).
- **Skips and "I quit"** are in the list you get by clicking him, and nowhere else. "This is work" is gone.
- **The office** is the notch with him in it, small, watching. One quiet minute at his spot, "Back to the office." in his bubble, and up he jumps. No call for it.
- **A click on him** is answered on the desk, not on a call.
- **He is 240 points tall** on the desk (1.5 times what he was).
- **Full screen:** no Dock, so he drops to the bottom of the screen and hops back when it returns (`Dock.isCovered`, by window geometry).
- **The call's chat** moves up as one smooth spring.
- **His desk box** was dropping the last line of any sentence that wrapped. Fixed in `TextBox`.

Not seen on a screen by the agent that built it: only the tests and the build. Not measured: the lag on the call screen the user mentioned, and the processor use with him drawn in the notch.

Not done yet: typing an answer on the call (there is no design for a typing box), so a site outside the six kinds cannot be banned from the call. Deleting the switched-off code. Seeing the new flow on a real notch.

Everything below is the history up to that point. Where it says "focus session" or "hub", read it as how things were.

## Steps

| # | Step | Status |
| --- | --- | --- |
| 1 | **One app.** Both apps merged into one, built on the notch-pet code, with one character, one shortcut list and one permissions screen. | Done, see below |
| 2 | **One placeholder, every state.** The same placeholder in the notch and on the desk, with the manager states added: watching, suspicious, scolding, marching over, closing, carrying. This list became the animation list for the octopus. | Done, see below |
| 3 | **Manager v1, rules only.** Watching, focus session, block list, the telling-off ladder, and closing tabs with reopen. All in placeholder UI. | Built and checked in practice. Not yet tried on a real browser, see below |
| 4 | **Manager v2.** Claude judging grey areas, his voice, the report card, tidying unasked. | Built and checked in practice. Not yet tried with a logged-in Claude, see below |
| 5 | **The 3D octopus.** Before anything is rigged, make a throwaway rigged blob in Blender and prove the export into the app. Then write an export spec that is proven to work. Then the rig, the animations and a place to tune them. | The way in is proven. A stand-in octopus has the rig and all 24 animations. The Studio page tunes them. Waiting on the user's own model, and on their tuning, see below |
| 6 | **The UI.** When the design is ready, write a design.md from it and restyle from that. | Waiting on the design |
| 7 | **Make it shippable.** Name, icon and sounds, first-run permissions flow, signing. Almost certainly a direct download, not the Mac App Store, because it controls other apps. | Started: the first-run page and the sound slots are in. The icon, the sounds themselves and signing are open, see below |

## Step 1: what was done

- One app, **Micro Manager** (`studio.sumin.micromanager`). The desk cleaner became a library, `DeskPet`, that the app links. Its file mover and its 13 tests came across unchanged.
- The character on the desk is the same one as in the notch, drawn from the same avatar setting.
- One shortcut list. The desk pet is ⌃⌥C (hold to talk). ⌃⌥Space stays with the chat.
- One Permissions page in the hub. Nothing is asked at launch.
- A Desk page in the hub: call him, put it back, mic on or off, and the file rules.
- The Android, Windows, Linux and relay folders from the fork are gone (664 files).
- A practice-folder mode for testing without touching the real Desktop.
- Fixed a crash from the desk cleaner: the app died when it asked for Speech Recognition.

Checked on 7 Dec 2026, in practice mode with a stand-in planner: a tidy moved three files into two folders while the character carried them, "put it back" returned all three, and nothing crashed. Not checked: a tidy planned by the real Claude (the `claude` command on this Mac was not logged in), the microphone path, and a tidy of the real Desktop.

## Step 2: what was done

- Seven new states. Two for the desk: `walking` and `carrying`. Five for the manager: `watching`, `suspicious`, `scolding`, `marching`, `closing`.
- The placeholder draws each one differently enough to tell apart at notch size.
- The desk pet now uses `walking` and `carrying` while he tidies. Before, both looked like "working".
- The hub's Avatar page shows every state in three groups. Click one to play it in the notch.
- `notch-pet/docs/AVATAR.md` has the animation list for the octopus: 15 looping clips and 8 one-shots (9 since step 5 added `notice`), with the exact names and what plays when one is missing.
- The 3D slot knows the new clip names, so a model that has them will play them.

Checked on 7 Dec 2026: all seven on the Avatar page, the five manager states in the notch, and walking and carrying during a practice tidy. Not checked: the new clips on a real 3D model (there is none yet).

## Step 3: what was done

- **The rules are their own package**, `manager/` (`ManagerKit`), with 17 tests. It holds the block list, the ladder, the session, the answers and every line he says. It has no window and asks macOS for nothing, so it can be tested in a second.
- **Focus session.** You give him a task and 15, 25, 45 or 60 minutes on the new Manager page in the hub. He only watches while one runs, or when "Stay on duty" is on.
- **Watching.** Every second or two he reads the app in front, its window title if Accessibility is allowed, the address of the front tab if that browser is allowed, and how long since you touched the Mac. All of it stays in memory. Nothing is saved, logged or sent.
- **Block list.** Sites and apps, edited on the Manager page. It starts with nine sites (YouTube, Reddit, X, Instagram, TikTok and so on). A site covers its sub-domains and every page. A line with a path, like `linkedin.com/feed`, only covers that path.
- **The ladder**, in seconds off task: 10 a side-eye in the notch, 30 a telling-off in a bubble under the notch, 60 he walks onto the window, 75 he counts down from 10, 85 he closes it. Going back to work stops it at any point. A quick look away does not reset it, 20 seconds back on task does. Being away from the Mac (2 minutes with no key or mouse) pauses it.
- **Closing.** He closes the front tab only if its address is still the one he judged, checked inside the browser in the same step. If you moved within the blocked site he closes that page. If you left the site he closes nothing. A blocked app is hidden, never quit. Everything he closed is listed on the Manager page with Reopen, and the bubble has a Reopen button.
- **Answers.** "5 more minutes" works twice a session. "This is work" lets that site through until the session ends.
- **Outside a session** ("Stay on duty") he only says something, every 5 minutes on a blocked site. He never goes past that and never closes anything.
- **Browsers.** Safari, Chrome, Edge, Brave, Arc and Vivaldi can be read and closed, each after one approval. The Permissions page has a row per installed browser. He never makes macOS ask by himself. In Firefox, which has no way in, he guesses from the window title, tells you off, says he cannot close it, and stops there.
- **On the desk.** The desk pet's stage carries him onto the window (`Summon.visit`, `strike`, `leave`). The notch shows his mood the whole time through `AppState.managerState`.
- **Practice mode**, `-managerPractice YES -managerSpeed 5`: what is "in front" is made up with links, nothing real is closed, and no setting is saved. Links can only drive him in this mode.

Checked on 7 Dec 2026, in practice mode at 5 times speed: the whole ladder from side-eye to close in the notch, the bubble and on the desk, then the walk home. "This is work". "5 more minutes". The Firefox guess stopping at a telling-off. The end-of-session line. The nag outside a session. Adding to the block list. The Manager page and the browser rows on Permissions. Also a short run of the real watcher on duty: it ran and nothing crashed.

**Not checked: anything in a real browser.** Reading a real tab's address and closing a real tab need your approval of the macOS prompt for that browser, which only you can give. The two AppleScripts compile for Safari and Chrome, and that is all that is known. Also not checked: hiding a real app, Reopen for real, the buttons in the bubble being clicked by a mouse (the answers were sent by link), a whole session at real speed, and the hint at session start that he cannot see a browser's tabs.

On this Mac today he can see very little: Accessibility is not allowed and Chrome has not been asked. Until Chrome is allowed on the Permissions page he sees "Google Chrome" and nothing about the site, so the block list of sites does nothing.

## Step 4: what was done

- **Claude for grey areas.** Off until you switch on "Ask Claude" on the Manager page. In a session, when something that is not on the block list has been in front for 20 seconds, he asks Claude once whether it fits the task. What goes out is the task, the app's name, the window title if he can see it, and the page's address with everything after `?` or `#` cut off. It goes through your own `claude` login with every tool switched off, so Claude can look at nothing on the Mac. One question per thing per session, 40 at most. Finder, the Dock, the app itself and a browser he cannot read are never asked about.
- **A guess stops at a telling-off.** If Claude says it is off task he tells you off with Claude's reason and goes no further: no walk over, no close. The bubble then has "This is work" and "Block it". "This is work" on a guess is remembered for good, in the "always fine" list on the Manager page. "Block it" puts it on the block list, and from then on the ladder runs all the way.
- **When Claude cannot be reached** he says so once, goes by the block list for the rest of the session, and the Manager page says why (for example that `claude` is not logged in).
- **Doom-scroll check.** Scrolling a web page almost without a break for 3 minutes gets a telling-off in a session. A 15 second pause starts the count again, so reading a long page does not count. It is a guess too, so it stops at a telling-off. Outside a session, with "Stay on duty" on, a blocked site scrolled for 3 minutes gets one line. The scroll reading needs no permission of its own: he only reads how long ago the last scroll and the last key press were, never what was scrolled or typed. But he only counts on a page whose address he can read, so that browser has to be allowed.
- **His voice.** Every line is rewritten as a middle manager who is very polite and never lets go. Most have two to four versions so he does not repeat himself. Still all in `Lines.swift`. He does not speak out loud. That goes with sounds in step 7.
- **Report card.** When a session ends its numbers go in a day log: the task, minutes, minutes off task, tellings-off, closes, "5 more minutes" used, "this is work" used, and the name of the one thing that took the most off-task time. The Manager page shows today's grade, A to F, with a few words from him. "Forget today" wipes today. Fourteen days are kept in `Application Support/NotchBuddy/manager-days.json`. This is the only thing he writes down.
- **Tidying unasked.** Off until you switch on "Tidy without being asked" on the Desk page, with 15, 30 or 50 loose files as the trigger. He looks every 15 minutes, never during a focus session and at most once every 6 hours. He says "43 files on your Desktop. Filing them in 10." with "Leave it" and "Do it now", counts down, then runs an ordinary tidy: Claude plans, the app moves, "put it back" undoes it.
- **A stuck `claude` is now stopped.** Found while testing: the real `claude` command sat for three minutes after its time was up, because it did not act on being asked to stop. The app now stops it for good 3 seconds later. This covers the desk tidy as well.
- **Tests.** `ManagerKit` has 32 (was 17). `OctopusKit` has 16 (was 13). The three new ones there run a stand-in `claude`: a short answer, "Not logged in", and one that will not stop.

Checked on 7 Dec 2026, in practice mode at 5 times speed with a stand-in `claude`: a judgement turning into a telling-off with Claude's reason. "Block it", then the ladder running on to a pretend close. "This is work" on a guess, still remembered in the next session. Something on task being left alone. The scrolling telling-off, and "Better." after stopping. The report card and its line. The unasked tidy: "Leave it", then a full countdown that filed three files in the practice folder, then "put it back". The Manager and Desk pages. With the real `claude`, which is not logged in on this Mac: he said he could not reach Claude and carried on by the block list. With a stand-in that never answers: stopped after 45 seconds. A short run of the real watcher: it ran and nothing crashed.

**Not checked: a real answer from Claude.** The `claude` command on this Mac is not logged in, so no question has ever reached Claude. That also means the model name the app asks for (`haiku`) is untried. Also not checked: the scroll reading from a real wheel or trackpad over minutes (practice sets it by link), an unasked tidy of the real Desktop and its 15 minute timer (practice forces the check), the day log's file on disk (practice keeps it in memory, and what goes in the file is tested in `ManagerKit`), and the bubble's buttons being clicked by a mouse.

## Step 5: what was done

- **A throwaway blob, made by a script.** `avatar/blender/make_test_blob.py` builds the smallest thing that has everything the octopus will have: one skinned mesh, seven bones, two eye bones, a shape key, a hat stuck on the head bone, and five animations. `avatar/blender/blob.blend` is what it makes. Open it to see how each part is set up.
- **One USDZ with a named clip per state is not possible, so it is two files.** A USD file holds one animation for a skeleton. `avatar/blender/export_avatar.py` lays every action end to end on one timeline and writes `avatar.usdz` plus `avatar.clips.json`, which says where each clip starts and ends. The app cuts them apart again. Run it from Blender's Scripting tab. It changes nothing in the .blend.
- **Two things plain File, Export gets wrong, that the script puts right.** Blender exports Z-up and SceneKit does not turn it, so the model came in lying on its side. And Blender leaves frames out, so each bone started at a different moment. The script turns the model and writes a key on every frame.
- **`avatar/` is a new package, AvatarKit, with 16 tests.** It reads the model, fits it to one unit, cuts the clips, plays a loop or a stand-in for it, plays a one-shot on top, and turns the eyes. The tests load the real exported blob and check where its bones are at exact moments.
- **A clip only holds what it moves.** A bone a clip does not key goes back to rest when that clip takes over, and the eye bones stay free to follow the pointer under any clip.
- **The app's 3D slot now runs on it.** `SceneAvatar.swift` only says which clip goes with which state. The lit sphere still stands in when there is no model.
- **The app's own hops and shakes get out of the way.** They play only for a state or gesture the model has no clip for.
- **He is no longer cut off in the notch**, and he sits where the placeholder sits, at the same size.
- **He turns to face where he walks.** About 50 degrees, in `walk`, `carry` and `march`. Never mirrored.
- **He blinks by himself** every few seconds, if the model has a `blink`.
- **The Avatar page lists the model's clips**: which of the clips are in it, what plays for each of the others, any name the app does not know (a spelling slip), where the model came from and when. "Read again" is there, but he also reads the files again by himself within a few seconds of a new export.
- **`swift run avatar-check model.usdz folder`** prints the same list without the app and draws four moments of every clip.
- **The export spec is rewritten from what was run**: "Making the 3D octopus" in `notch-pet/docs/AVATAR.md`. It has the rules for the model and the actions, the export steps, an order to work in, and a list of what has not been tried.

Checked on 7 and 8 Dec 2026 with the blob picked by a launch argument, so no saved setting changed: idle, scold, celebrate (the hop and the shape key) and walk in the notch, whole and not cut off. The telling-off ladder on the desk: arms up while scolding, turned to face the way he marches. The Avatar page's list. An export with one action misspelt, picked up by itself and pointed out on the page. A file that is not a model: the sphere, and the page says why. Mending it: the model again. A bare mesh with no bones, and a rig with no animations, both through the export script and into the app's reader: they show and hold still.

**Not checked: anything about the real octopus.** Image textures, a heavy model, more than one armature, constraints and drivers. Also not checked: animating a shape key by hand in Blender's own windows (the blob does it by script). And nobody has looked at him move for more than a few seconds: the checks are stills.

## Step 5: the octopus rig, the Studio and the effects

Asked for on 8 Dec 2026: the character is a 3D octopus, the rig ("all the different legs") and the animations should be set up, there should be a place to tweak the animation, and when he notices you there should be big, bold, anime-style Japanese effects before he talks. The user tunes from there.

**The rig and a stand-in octopus** are in `avatar/blender/`.

- `make_octopus.py` builds `octopus.blend`: a rig of 69 bones (a root, body, head, two eyes, and eight arms of eight bones each; it was five each at first), a stand-in body, and a first pass of all 24 animations, 15 loops and 9 that play once. `notice` is the new one: the start he gives as he catches you.
- The animations are on the bones, not on the mesh. So the user's own mesh goes on the same rig and moves the same way. The steps are "Putting your own model on the rig" in `notch-pet/docs/AVATAR.md`.
- The numbers that shape each clip are in one table, `CLIPS`, in the script. One clip can be made again from its numbers without touching the mesh. A clip changed by hand in Blender is lost if it is made again that way.
- The exported octopus is built into the app (`project.yml` copies `avatar/blender/export/octopus.usdz` and `octopus.clips.json` in). With "3D model" chosen on the Avatar page and no file picked, he is what shows, where the lit sphere used to be.

Checked on 8 Dec 2026: `avatar-check` on the export gives 24 of 24 clips, eyes found, nothing to point out. In Blender, every frame of every clip: each loop ends on the pose it starts on, each clip that plays once starts and ends at rest, no clip keys an eye's rotation, and the lowest he goes is a hundredth of his height under the floor, in `close`. Exporting `octopus.blend` again gives the same clip list. Making one clip again by name works and leaves the mesh alone. Making the file from nothing over a file that has another mesh in it is refused. In the app, in a practice run: the octopus idle and scolding in the notch, on the Studio's platform in `idle`, `walk` and `notice`, and out on the desk at the end of a march. A different mesh was put on the rig once, by script: all 24 clips played on it.

**The Studio page** (hub, Studio) is the place to tweak.

- The model stands on a small platform, with a mark on the side he faces. Drag to walk round him, or look at him straight on, as the notch shows him.
- Pick any of the 24 clips. Play, pause, drag through it, or step a frame at a time. A clip that plays once can be shown over any loop.
- Set how fast each clip plays, and the numbers for all of him: size, lift, how far he turns to walk, how far his eyes go, and how long one loop takes to give way to the next. The facing and the eyes can be tried there too.
- Every change is saved at once and shows on him in the notch and on the desk at once. It is kept in `<model>.tuning.json` next to the model, so the numbers travel with the model and can be edited by hand. The model built into the app keeps its tuning in Application Support.
- The clips in the Studio follow the Studio's own clock, which is what lets one be stopped and stepped.
- The page is heavy while it is open: the app then uses about 65 to 95% of one core in a debug build, against about 30% at rest, and goes back down when the page is closed. Measured on 8 Dec 2026 with the octopus. Why it costs that much was not looked into.

**The effects** are in `notch-pet/docs/EFFECTS.md`: eight moments, each with a burst that comes out of him wherever he is and thins away to nothing. The Studio page shows each one at any point of its time and has every word, number and switch for it. Then he speaks: the bubble waits for the effect, and "Say it out loud" on the Manager page has him read the line in the Mac's voice.

Checked on 8 Dec 2026, in a practice run: every effect drawn into a picture, for the notch and for the desk. One effect played for real from the notch and one while he stood out on the desk, both captured: each comes from where he is and thins away with no edge. The whole ladder, with each effect asked for at its moment and his words following after the wait. The Studio page's platform drawn at chosen moments of clips, and the real Studio window captured with a clip running. AvatarKit has 21 tests, with the tuning file, a clip's speed and the exact clock among them.

**Not checked:**

- **The look against the reference.** The post that was given could not be opened, so the effects are a reading of the words "big, bold, anime-style Japanese". They need the user's eye.
- **The octopus moving, for longer than a moment.** The checks are stills, and mostly from the front. Nobody has watched him walk, carry or march from the side.
- **Putting a mesh on the rig by hand**, and with a sculpted model. It was done once by script with simple shapes joined together.
- **The voice out loud.** A practice run only logs what he would say.
- **Dragging the sliders by hand.** The numbers were changed through the same code the sliders call, not with the mouse.

## Step 5: a slider for everything, a rig set-up, and hits

Asked for on 8 Dec 2026, in two messages. First: a bunch of sliders and settings to set him up and tweak him, and support for rigging future 3D models. Then: more fidelity for the legs, and impact frames, screen shake, flashes and smears when he slaps or closes something, taken from anime and from fighting games.

**How the two were read** (not confirmed by the user):

- "Sliders and settings": everything about him that was a number in the code is now a control on the Studio page, and each animation's own numbers are sliders too.
- "Rigging for future 3D": a model that was not made on this rig can be set up on the Studio page, with no code and no renaming in Blender.
- "Impact frames and the rest": a clip marks the frame where something lands, and the app builds the hit on that frame.

**The Studio page** now has, under the platform and the clip list:

- **What shapes this animation.** The picked clip's numbers from `CLIPS`, as sliders. A button has Blender make that one clip again and export, in about two seconds. Blender runs only on that click.
- **When something lands.** The freeze, the shake and the white flash on a hit, the share a light one gets, and how many times a second he is drawn.
- **How he moves by himself.** Blinking, his head and the whole of him following the pointer, the sweep of his eyes on duty, how quickly he turns to walk.
- **The light on him.** The main light, the soft light, and where the main one stands.
- **His rig.** Which bones are his eyes and his head, which way he faces, and which of the model's own clips to play for each of the app's 24.
- **His effects**, with a new part, "As a hit".

All of it is kept in the tuning file next to the model. The steps are in `notch-pet/docs/AVATAR.md`, "The Studio".

**A hit** is put together like this, in order:

1. **The wind-up.** As his arms go up, the screen dims and thin lines gather on him.
2. **The frame it lands.** He stops dead for 100 ms, turns white and is knocked about. This is the hit-stop of a fighting game.
3. **Impact frames.** Three frames at 24 a second: black, white, then the effect's colour, each with a hard star where it landed.
4. **The bang.** The word, a spark with a white core, two rings, bits flying out, and smears of his arms for two frames. Everything the app draws is kicked for a third of a second.
5. **Then the tab closes and he speaks.**

The frame it lands on is not guessed. It is a marker in the clip, `hit` for a big one and `tap` for a light one, and the export writes it into the clip list. The manager waits for that mark before the bang, the sound and the close. A clip with no mark gets the bang after 0.7 seconds.

Where it is used: the slam in `close` (all of the above), the telling-off (two impact frames), the start he gives in `notice`, each stomp in `march` and each jab in `scold` (light ones), and a poke: slap him and a small "ドンッ" comes out of him.

**The legs.** Each arm now has eight bones, not five, so it bends as a curve. That makes 69 bones. The count is one number in `make_octopus.py`. The stand-in's arms are one smooth skin each, with suckers. The arm tips come late, swing past and settle. Six clips were timed again as hits: `close`, `scold`, `march`, `notice`, `annoyed` and `surprised`. Each has a wind-up that is held, a strike of a frame or two with the arm drawn out long on the frame between (the smear), a squash on the hit, a spring back and a hold. There are 54 new numbers for this in `CLIPS`, each with a note and a range, and they show as sliders on the Studio page like the rest. The frames where something lands carry the markers. The table is in `notch-pet/docs/AVATAR.md`, "How the hits are animated".

`octopus.blend` and its export were made again from nothing with this, and the app has the new octopus built in. The file had not been touched since the script last wrote it, and a copy of the old one was kept until this was checked.

**Found on the way: he was out of sight in the notch.** With no agent running, the closed notch is the bare notch, with him hidden behind it. So in a focus session the side-eye, the telling-off and the hit on him did not show there at all. Now each new look of the manager's opens the notch to its small size, where he sits, and it stays that way for as long as he is cross. It makes no sound of its own. This has been so since step 3.

Two limits. Only what the app draws can shake: him, his effects, his bubble. Another app's window cannot be moved. And "on twos" (each pose held for two frames, as in hand-drawn animation) is a setting, "Drawn at", that starts at smooth, because it is for all of him and not only for the hits.

Checked on 8 Dec 2026, in practice runs on a scratch copy of the model:

- **The sliders and the rig set-up.** His head and the whole of him following, the light changing, a model turned a quarter turn, `sleep` handed to `scold`, a bone picked by name as an eye. The tuning file written next to the model. A walk changed by three numbers and made again from the app in two seconds, with `octopus.numbers.json` holding only those three. A number outside its range held inside it. Every group of the page drawn into a picture.
- **The hit, as stills.** The shut drawn at each moment, for the notch and for the desk: the wind-up, the three impact frames, the bang, the fade. No box and no hard edge in any of them. The telling-off and the poke the same way. Him on the frame a hit lands, drawn on the Studio's platform: white, and knocked aside.
- **The hit, in the log.** The whole ladder with marks in the clip list: his arms came down after 0.61 s where the clip marks 0.58 s, and the sound and the close came after that, not before.
- **The hit on him, in the notch.** The notch's own window captured through a telling-off, with the freeze set long so that it could be caught: he holds one pose and is white for three captures in a row, then carries on.
- **The notch opening for him.** The same window before and after he was shown a second site, a minute later: the bare notch, then him in it with the side-eye, then telling off.
- **The new legs.** `avatar-check` on the new export: 24 of 24 clips, eyes found, nothing to point out. Every clip drawn at four moments, and `close` at every frame: the arms bend smoothly, nothing tears, the suckers ride the arms, the smear frame comes through the export. On the Studio's platform in the app: the wind-up, the smear, the hit and the hold of `close`, the cocked arm, the smear and the jab of `scold`, a stomp of `march`. The whole ladder again with the real markers: his arms came down after 0.59 s where the clip marks 0.54 s, and the notch's window shows the crouch, the arms up and him white on the slam. The Studio read 246 numbers from the new file. The test model exports to the same clip list as before with the changed export script, so the test files were left as they are.
- **Checked in Blender by the script's own checks, not looked at by me:** every loop ends on the pose it starts on, a clip made again from changed numbers changes only that clip, a five-bone file from before still takes `--actions`, and the guard against writing over a file with another mesh in it still holds.
- **AvatarKit has 32 tests.** New ones: marks read from the clip list, a model telling when one lands, the freeze, the flash put back afterwards. One is for a fault found on the way: a clip frozen on its own mark reported the mark again on every frame, which would have held him still for good.

**Not checked:**

- **The whole hit, watched.** The freeze and the flash on him were captured as they happened, and so was the shut effect, played once for real from the notch: a white impact frame, the bang with its spark and ring, the word thinning away. Those are a handful of captures a second. Nobody has sat and watched it, and the dimming before the hit was not caught in a capture.
- **The new clips in motion.** As with the hit, they were seen as stills and frame strips. Whether the timing feels right at speed needs the user's eye.
- **Adding a marker by hand in Blender.** The markers were made by script. The menu steps in the docs were not tried on screen.
- **Any arm count but eight.**
- **"Drawn at" 12 or 8** on him. The setting is passed to the view, and that is all that was checked.
- **The hits on the Studio's platform while a clip plays.**
- **The sliders and menus by hand.** As before, the numbers were changed through the code the controls call.
- **The reference post.** It still could not be opened, so the look is a reading of the user's words: anime impact frames and fighting-game hits.

## Step 5: block print, a picker for every colour, and the article's impact frames

Asked for after seeing the first effects. It took three goes, and the user's words are
what to go by:

1. The first words were plain heavy type with a line round it: "thin narrow and generic
   looking". The colours had to be the user's to set.
2. I read "close together almost like bubble print" as round, glossy, swollen letters in a
   red fade. Wrong: "pretty awful". The user then gave a picture of the reference.
3. The picture shows big, heavy, **sharp**, blocky, leaning letters in one solid colour
   (white), and the colour behind them: solid orange and red bulges that follow the word's
   shape. "The text almost should be white, and then the background colour should convey
   the meaning." No gradient anywhere.
4. A hard-edged cloud of colour behind the words was "close, but too much. It needs to
   fade along the edges. Otherwise, it looks like a big unconjoined blob ... this is going
   to be on the desktop."

5. Then, on the block print: "I think it's good", the stripes "look good, depending", the
   fade "needs to be a bit more aggressive. It's still very obvious where the edges are",
   the colours should be more like a second picture ("that Y2K kind of look") and the
   letters bolder.

6. Of the Y2K colours at full strength: "nah looks too neon and not washed out".

7. Of the same colours with 45% white mixed in: "nah its too washed it it looks like its
   glowing".

8. Of the muted colours: "I think this is good. Just take away those ray effects in the
   background". The colour and rays behind the words are off for every moment.

9. "The layout of the text needs to be improved ... right now, it's all in a row, where
   the other one plays around with two top, two bottom, making it more dynamic." A big
   word of four letters or more is set in two stepped rows.

10. "Is there a way you can show me some simulations of what this looks like (the flash
    effects, the impact frames) ... Provide me toggle tools to fix it." Studio shows the
    first ten frames side by side, plays at four speeds, steps a frame at a time, and has
    a switch for each part of a hit.

11. On seeing them on his screen: "I just don't like these black lines for these ones.
    Also, when I check them on screen, they're quite big. Remember, these words should
    be around the mascot when it's walking around and doing its thing, so it won't just
    appear and cover the whole screen. It's actually anchored to the app itself." Every
    effect now takes its size from him, the burst is held to him and his words, and the
    black focus lines are off.

12. "Because this is primarily for English people ... when it's explaining what it's
    doing, or if it's actually talking to the user (not just making the sound effect),
    it should be in English." It does not have to be katakana: that was an example. The
    big word is a Japanese sound effect, and what he says is an English line under it.
13. With a picture of an anime anger mark: "Need to find and add some of these next to
    the avatar to show when it's angry." He has them by his head while he is cross: one
    when he tells you off, two when he marches over, three when he shuts it.

What is there now:

- **Anger marks.** Four bent strokes in a cross, muted dark red, by his head in the notch
  and on the desk for as long as he is cross. They pop in and throb. Studio has a card
  for them with a slider for everything. See `notch-pet/docs/EFFECTS.md`.

- **Sound effects in Japanese, talk in English.** えっ！？ with "What are you doing!?"
  under it, ニコッ with "Back on task!", シャキーン with "Focus time!", パチパチ with
  "Good work!". The other five are sound effects alone.
- **It is his size.** An effect is sized from the mascot, not the screen: 2.7 times his
  size for the whole of it, with one slider for all nine ("All of them").
- **The words are block print.** Heavy sharp leaning letters in solid white, each letter
  its own outline, so that it can be jumbled and wiggled by itself.
- **Up to three solid bulges behind them**, each reaching further out, a beat behind the
  letters when they wiggle.
- **Two rows.** バンッ！, えっ！？, ジーッ… and お疲れ様！ are set in two rows, the lower one
  stepped to the right, with four sliders for it.
- **No colour behind the words.** The ground and fat rays are off for every moment, and
  still there as a slider.
- **Each moment has its own colours**, from a bright Y2K set (sky blue, cyan, lime, lemon,
  mint, pink, orange red, slate): orange red for a telling-off, a hit, the countdown and
  the march, mint for the stare, green, blue and pink for the good ones.
- **Every colour has a picker**, twelve for each moment, kept as "#RRGGBB". The font can be
  picked from the fonts on the Mac that can draw the words. One button puts a moment's
  letters and colours on every moment.
- **The impact frames follow the article.** Two tones and nothing between. White first,
  then black (the double flash), then a colour, in an order that can be typed. Fat sharp
  spikes point at where it landed and run into one mass far out. What flies out is fast
  streaks, moved in steps.
- **A picture can try values**: `&try=` on the effect picture link.

Checked: pictures of every kind of moment with the new letters (in the notch, down either
side, and out on the desk), the three impact frames, a word with its colours changed, and a
picture of the Studio page with the controls. Not checked: anyone watching the wiggle or
the frames in motion, the pickers and the font menu by hand, and the look against the two
posts on X, which could not be opened. The reference's letters are a display face this Mac
does not have. He does not turn into a flat shape in the impact frames: the article
inverts the picture, and this app can only draw over the screen.

## Step 5: what is left, once the user's octopus exists

The rig and a first pass of every animation are there, so what is left is the user's mesh and the tuning. The app needs no change for any of it. While working, pick the exported file on the Avatar page: every export then shows by itself in the notch, on the desk and on the Studio page.

| When | What | What the app does with it |
| --- | --- | --- |
| The model is done | Export it as it is, no bones | He shows, holding still. Check him at notch size |
| On the rig | Put the mesh on the rig in `octopus.blend` (steps in `notch-pet/docs/AVATAR.md`) | All 24 clips play on him and his eyes follow the pointer |
| Tuning | Speeds, size and turns on the Studio page. The motion itself in Blender, by hand or by the numbers in `make_octopus.py` | Each change shows at once, each export within seconds |
| For good | Export into `avatar/blender/export/` and build the app | The new octopus is the one built in |

Three things to decide while animating, none of which blocks a start:

- **How each state should feel.** The first pass was animated to the placeholder's brief: the "Placeholder shows" column in `notch-pet/docs/AVATAR.md`. If the octopus's character goes somewhere else, that table is the place to write it down.
- **The box.** He turns into a box to swallow a file. Today the app squashes him wide and flat and the `box` clip plays once on top. If the octopus should hold a real box shape for as long as it takes, the app needs a small change: say so.
- **Speed.** A clip plays at the speed it was animated unless the Studio page says otherwise for that clip. So timing can be tried in the app first, and fixed in Blender once it is right.

Still to decide once the real octopus is in: whether the placeholder stays as a fallback.

## Step 7: what was done so far

- **A first-run page.** "Start here" is now the first page of the hub. It groups what macOS has to allow by what he does (tidying the Desktop, keeping you on task, watching your agents), says what each one is for and what you lose without it, and shows where each stands. It opens by itself once, the first time the app is opened by hand. Nothing is asked by itself: every prompt still comes from a button. The Permissions page is unchanged and shows the same rows as one list.
- **Sound slots for the manager.** Eight moments now ask for a sound by name: a session starting, the side-eye, a telling-off, setting off, each second of the countdown, the close, back on task, and the result. **There are no sound files, so the app is silent.** `notch-pet/docs/SOUNDS.md` lists every name the app asks for and when, and where to drop a file to try one.
- **"claude: logged in" now says "login found"**, which is what is checked.

Checked on 8 Dec 2026: the Start here page drawn into a picture, with the real state of this Mac on it. The eight sound names asked for in the right order in a practice run up the ladder.

**Not checked:** the page opening by itself on a first launch (it needs the window on screen). Any sound actually playing.

Open, and the user's to do or decide:

- **The name.** "Micro Manager" is in use everywhere. Nothing was changed.
- **The icon.** Not made. A render of the octopus is the obvious source.
- **The sounds themselves**, and whether he speaks out loud. See `notch-pet/docs/SOUNDS.md`.
- **Signing.** There is no signing identity on this Mac (`security find-identity` finds none). A release build needs a Developer ID Application certificate from an Apple Developer account. `project.yml` still names the fork's team (`DEVELOPMENT_TEAM`) and the fork's entitlements file: both have to become the user's. Until then macOS forgets permissions on every rebuild.

## The call in the notch: the foundations (10 Dec 2026)

The user's idea: the notch pet should feel like a fake video call. He calls you to check how you are doing, and the notch reads like a Google Meet window. It should be funny. This is the first pass: behaviour and a first look, all from `NotchTheme`, for the user to design over.

- **A telling-off is a call.** At the scold the island opens into a pill under the notch: "Incoming call", "Auto-answer on", his round picture with rings going out, the meeting's title ("Quick sync re: reddit.com") and a red and a green button. It rings for 2.5 seconds and then he answers for you. Decline and he answers anyway ("Declining is turned off for this call").
- **The call.** The pill opens out into a dark call window the width of the island. On top: a red "Taking notes" dot, the title, a clock, your microphone (muted by him: press it and the chat says "Only the host can unmute you"), your camera (off) and Leave. On the left his video: him, cut to the picture, with his name and talking bars. (A picture of you in the corner was here at first. The user had it taken out: he is the only one on screen.) On the right the chat: his lines as bubbles, after a moment of typing, the call's own lines in grey, and your answers as chips. Press one and your words go in the chat on the right before he answers.
- **Up the ladder.** His walk over is said in the same call. The countdown goes over his picture as a red pill, and is said in the chat once. The close is said there with a "Reopen" chip.
- **Hanging up.** He hangs up after "Good." when you are back on task, after "5 more minutes" or "This is work", after a close or a reopen, at the end of a session, and after 45 quiet seconds, longer than any wait on the ladder (a guess stops at a telling-off, so a call about one would never end). His picture goes and "Call ended" shows with the call's length, then the island folds. A call nobody picked up before you went back to work is a missed call. If you hang up he takes it personally: at the next step he rings back and starts with "We got cut off."
- **The effects come out of his picture** while the call is on screen, sized to him there.
- **Try it.** The Manager page has "He calls you" with a "Try it" button: he rings once, says a line and hangs up. Nothing is watched or closed.
- **The rules are in ManagerKit**: `Call` (ringing, picked up, the chat, hung up), with 12 tests, and every word in `Lines` under "A call". The app's `ManagerCall` times it and opens and folds the island. `ManagerCallView` draws it.
- **Sounds:** `ring`, `pickup` and `hangup` are asked for. There are no files yet.

Checked on 10 Dec 2026 in practice runs at real and double speed, on this Mac's screen (no notch), by window captures: the ring and the auto-answer, picking up by link, the microphone note, "5 more minutes" with your words in the chat and the hang-up, hanging up on him and his ring back with "We got cut off", the countdown pill, back to work with "Good." and the hang-up, and "Try it". Pictures of the ring, the call and "Call ended" from `micromanager://render`.

**Not checked:** the buttons clicked with a mouse (they were pressed by link, which runs the same code). A Mac with a notch: the top band keeps the notch's width clear in the middle, but it has not been seen on one. The 3D model in the picture (the placeholder was used). Hearing anything.

## A call or the desk, never both (10 Dec 2026)

The user's words: "if they're calling me, I shouldn't see them on the screen walking around ... If they get mad, they kind of pop out of the notch and then come down. That's kind of where they spawn from, but they shouldn't be calling and existing on the screen at the same time." And: "I actually wanted him to be on the desktop more often."

- **Where he is** is `Whereabouts` in ManagerKit: in the notch, on a call, on his way down, on the desk, on his way up. It says where his words go: the bubble, the call, his desk box, or held until he gets there. Anything said while he falls or rises waits and is said as he lands or as he is home. 13 tests.
- **The ladder.** He rings when he notices you (the side-eye) and checks in on the call: "Is reddit.com part of “Write the report”?". The telling-off is on the same call. At the walk over he says his line, leaves the call ("Manager left the call", and the island folds), drops out of the notch and marches to your window. The countdown, "5 more minutes", "This is work" and the close are all said out there, with your answers as buttons under his words. After a close he stands by your window with his arms crossed (`wait`), and if all is still well a few seconds later he says "I'll be upstairs." and goes back up. Back on task: "Thank you." and up he goes.
- **Coming down and going up.** The desk stage sits under the menu bar, so he seems to come out from behind the notch. He drops straight down from under the notch, falling faster as he goes, in the time to the landing mark of his `emerge` clip, and in the mood of the visit (cross for a march). He falls only as far as that time takes him (`Summon.reach`, one gravity for every model): the cat lands 4 frames in, so he pops out about 125 points, gets his balance back for the rest of the clip and then walks. The stand-in falls 0.45 s, all the way down. A calm visit (the kickoff, the review) stands where he lands, and the kickoff's and the review's bursts wait for the hit in `point` and `present`. Going up, he walks to under the notch, crouches for the time to the take-off mark of `retreat` and springs up. While he is out the notch copy of him is not drawn (`AppState.outOnDesk`). With no mark (or no clip) the waits are 0.45 s and 0.3 s, and the app squashes and stretches him in their place.
- **More time on the desk.** He comes down to start a session (`point`, "I'm watching you") and to give the result (`present`, the report card), then goes back up. In a calm session he walks the floor every 8 to 14 minutes (`Rounds` in ManagerKit): he drops out, strolls along the bottom of the screen (`stroll`), has a look (`watch`), one time in two says something ("Just stretching my legs. Carry on with “Write the report”."), and goes back up. Only with you at the Mac (under a minute idle), nothing wrong, no call and no tidy on; if not, he tries again a minute later. "Walks the floor" on the Manager page switches it off.
- **Six new clips** for the cat: `emerge`, `retreat`, `point`, `present` (one-shots, each with a hit mark) and `stroll`, `wait` (loops, standing in with `walk` and `suspicious`). Two new states, `strolling` and `waiting`. `ClipList` has 30 clips.
- **The desk box has buttons.** `TextBox.tell(_:choices:)` puts small buttons under his words, and a press comes back through `Summon.onChoice`.
- **Practice:** `micromanager://manager/floor` makes him walk the floor now.

Checked on 10 Dec 2026 in practice runs at two and three times speed, by window captures of the island and the desk: the kickoff drop and spring up, the check-in call, the telling-off on the call, leaving the call and the drop at the walk over, the countdown and the buttons by the window, a press of "5 more minutes" (with the mouse) and him going back up, the close, waiting by the window and "I'll be upstairs.", back on task while he is on the desk, a walk of the floor and the review. The notch is empty while he is out.

Then with the cat (`cat.usdz` from `cat-avatar-blockout`, read from a copy): `avatar-check` reads 15 of 30 clips, all six new ones among them, and the marks come through: `emerge` lands at 0.167 s of 0.833, `retreat` takes off at 0.292 of 0.625, `point` hits at 0.542, `present` at 0.375, `wait` taps twice. So he falls 0.17 s (about 125 points), settles 0.67 s, crouches 0.29 s and rises 0.33 s.

**Not checked:** the cat on screen (the user was working on the Mac, so the runs stopped). A Mac with a notch. A walk of the floor coming by itself after 8 minutes (the link was used).

Open, and the user's to decide or design:

- **The office scene** goes behind him in his picture (`CallBackdrop` in `ManagerCallView.swift`), when the Blender scene is ready.
- **His name.** The caller is "Manager" (`Lines.caller`). The cat may get a name.
- **What still comes in the bubble:** the session starting, the result, the nag outside a session and the Desktop tidy. Whether those should be calls too.
- **While he walks over** he is both in the picture and on the desk. The picture could empty ("Manager is coming over") while he is out.
- **An agent's approval during a call** takes the island, and the call carries on unseen behind it until it ends.

## The call and his bubbles in chrome (11 Dec 2026)

The user picked a look from a post on X: a phone's music player, light Y2K "chrome". Pearly white going lavender and pink, white knobs that stand up with a lit top edge, one glossy pink button, and a tab bar whose picked tab stands up and goes pink. It replaces the dark video call.

- **The island** is pearly while he is on a call (`ChromeSurface`), not black.
- **Ringing** is a player bar: his picture as rounded album art with pink rings going out, "Manager" with a small "1:1" tag, the meeting's title, then the decline button as a white dial whose ring runs out as the call rings out, and the answer as the glossy pink button.
- **On the call** it is laid out as a call, in the chrome look. His picture is the big album art on the left (24 pt corners, a white edge) with his name and the "1:1" tag at its bottom left. Under his picture, and only under it, a bar holds the call's buttons: your mic, your camera and the glossy pink hang-up. The chat runs the whole height on the right. The band by the notch has "Taking notes" on the left and the meeting's name and clock on the right. (A first pass had the dial and the hang-up in a player bar beside his name, and a second the buttons in a bar across the whole bottom. The user said the buttons belong under the video, not under the chat.)
- **No countdown on the call.** He cannot close a tab from a call, the user said. The ladder now waits at the walk over until he is out by your window (`Manager.outOfReach`, set by `ManagerHost` from `Whereabouts`), and the ten second countdown starts in full once he is there. Before, if the desk would not have him (a tidy was on), he counted down and closed from the call. Now he stays at the walk over and sets off again every 10 seconds until the desk has him. Test first: `heOnlyCountsDownAndClosesOnceHeIsByTheWindow`. The practice link's `&count=` went with it.
- **Chat:** his lines stand up in white, yours are pale pink with deep red words, on a ground pressed into the surface.
- **Your answers** are the tab bar, each with an icon (see below for how it looks now).
- **His bubbles** take the same look: the card under the notch (`BubbleView`, with the same tabs) and his box on the desk (`DeskStyle` from `DeskPetHost.applyStyle`).
- **Type** is the system font (SF Pro, rounded on the tabs, narrow in the dial), not IBM Plex Mono, as in the post.
- Every colour and font is a `chrome…` token in `NotchTheme`, and the parts (`ChromeSurface`, `ChromeRaised`, `ChromeSunk`, `ChromePane`, `ChromeTongue`, `ChromeGlossButton`, `ChromeDial`) are there too.

**Crisper, after a review against the post (11 Dec 2026).** A review put the two side by side and found ours soft, puffy and too pink. The user agreed ("wayy more clean and cripsy with panes and tabs the flow and cut into each other vs the more cartoon style", and "very little drop shadow"). So:

- **Panes** are near white (`chromePanel`) with one thin grey line round every part (`chromeEdge`, 0.75 pt), and almost no shadow. The pink glow is gone. The notch bubble's panel has no window shadow.
- **Pink on two things only:** the picked tab, and the one pink button. The notes dot, your mic, your chat lines and the ring pulse are grey or lavender now.
- **The tab bar** is the post's: the answers sit in a sunk lavender tray along the bottom of the pane, with thin lines between them, and the picked one is a white tongue of the pane cut down into the tray (`ChromeTabs`, `ChromeTongue`). The first tab's tongue runs into the pane's edge, as the post's "Home" does. The tongue goes to the tab under the mouse, which is the tabs' hover. If the answers do not fit, the words get smaller, then only the first keeps its words and the rest are icons with the words as a tooltip. Three answers fit in the call at the smaller size (his picture is 204 wide now, from 212).
- **The pink button** is a strong pink dome lit from the top, a lighter ring just inside its edge, a thin dark-pink line and a big deep-red icon pressed in. No shine oval, no halo.
- **The dial** is a thick horseshoe open at the bottom. It is only on the ringing screen, as the decline button, its dark part running out as it rings. The call's clock is narrow heavy numbers in the band.
- **His picture** has a thin dark line round it and a small shadow of its own, and on the ringing bar it pokes out over the top, as the post's album art does. His name tag sits clear of his feet (he is drawn 9 pt higher).
- **Type** is tighter and heavier: heavy tabs and title, semibold words.
- **Buttons** lift a touch under the mouse and sink when pressed (`ChromePressStyle`).
- **The desk box matches the notch bubble**: the same pane, tray, tongue and icons, drawn in AppKit by `TextBox` from new `DeskStyle` fields, the icon for each answer from `ManagerHost.deskSymbol`. Without a tray colour the desk pet keeps its old chips.

**Softer and warmer, after a cosy village game (11 Dec 2026).** The user said our art style is "more animal crossing", and to tone the colours down and match its colours and line work, in code. So, inspired by that look and copying nothing of the game's:

- **The big words and hits**: cream letters, soft corners and less lean; coral, peach, mustard, sage, leaf, teal, mist, rose and blush behind them; a thin warm brown line round the whole word; warm brown in place of black everywhere, so the dark impact frame is cocoa with cream spikes and is a little lighter. The anger mark is a softer red with a cream edge. Muted and Paler start near 0, since the colours are quiet already.
- **The call and his bubbles**: warm cream panes and tray, a warm tan line round each part (1 pt), cocoa brown type, and teal in place of pink on the picked tab and the one round button (`chromeAccent…`, was `chromePink…`). His picture's ground is a soft mint to cream. The shapes are unchanged.
- Before and after pictures were drawn off screen with the real cat and shown on a local page, not on the user's screen.
- **Then, one outline and smaller (11 Dec 2026).** The user found the stacked colour outlines too busy and the words "way too big compared to the pet". So each word is cream with one warm brown line (the two outer bulges are off but keep the moment's colours, for anyone who widens them), and every moment's word is about 60% of its old size, about his head's width. The bubbles went to Figma in the cosy style (the file's "Cosy bubbles" and "Speech bubble" part); the call's brown is a placeholder there.

Mine, not the user's: the "1:1" tag where the post has its "E", the first answer being the pink one, the icons on the answers, pale pink for your lines, and the sky-to-lilac ground behind him until the office scene.

**Checked** with pictures drawn off screen by a small program that builds the real view files (the call ringing, live with two and with three answers, ended; the notch bubble; the desk box with the cat), and nothing on the user's screen. The app builds, the manager's 57 tests and the desk tests pass. **Not checked:** any of it live in the app, so not the animations, the desk box's shadow (a layer drawn off screen leaves it out; the picture adds the same one), or a Mac with a notch.

## The call as a video call, and his words with no box (11 Dec 2026)

The user: "replicate google meets calling UI for now and when it's speaking no BG u just text on bg". The designed look is going to Figma, so this stands in until then.

- **The island** is dark grey (`meetSurface`) while he is on a call.
- **Ringing** is a dark pill: his round picture with blue rings going out, his name and the meeting, a red decline whose white ring runs out as it rings, and a green pick up.
- **On the call**, as the usual meeting app has it: his picture on the left (348 by 196, 12 pt corners, a grey ground until the office scene) with his name in white at its bottom left, and a blue line round it with a moving sign in its corner while he types. The chat is beside it with no pane and no bubbles: a name and a time over each run of lines, the call's own lines in grey. Your answers are round-ended buttons under the chat, the first blue. A row along the bottom has the time and the meeting on the left, your mic and camera (both off, red) and the red hang-up pill in the middle, and the people and chat icons on the right. The band by the notch has "Taking notes" with a red dot, and how long the call has run.
- **His words under the notch and on the desk** have no box: white words with a dark edge close round the letters, so they read on a light screen too, and the same buttons under them. The desk box comes back, dark, only for you to type in.
- Every colour and font is a `meet…` token in `NotchTheme`. The chrome parts stay in the code, unused.

Mine, not the user's: the bottom row across the whole width (the meeting app's own layout, which the chrome look had kept under his picture only), the time of day bottom left with the call's length up by the notch, "In-call messages" over the chat, the blue first answer, the green pick up, and no icons on the answers (the desk box draws none).

**Checked** with pictures drawn off screen by the small program that builds the real view files (ringing, live with two and three answers, ended, the words under the notch on a dark and a light screen, the desk words by the cat), and nothing on the user's screen. The app builds.

## The cosy system from the user's Figma (12 Dec 2026)

The user: "UI style ive re design study in detail, make into a system and apply", with the "Island" frame (17:233) and the "Speech bubble" (13:135) in "Micro Manager: call and bubbles". Then, on the hang-up: "look at the multiple drop shadow and inner shadow to achieve this 3D look".

- **The system** is `Cosy` in `NotchTheme.swift`: colours, shadows, type, space, corners, lines and sizes, every one read from the Figma frames, and the parts built from them (glass island, name tag, glass and teal buttons, the pane with its tab, his chat line, the pointer, the arrow, the speech bubble, the answers' card). `notch-pet/docs/DESIGN-SYSTEM.md` lists them against the Figma.
- **Shadows** are `CosyShadow` values with Figma's colour, blur and offset, drawn as Figma stacks them: each drop shadow its own layer that never shows through the fill, the inner shadows in Figma's order. SwiftUI's radius is half Figma's blur: a close-up of the teal button drawn at 5 times matches the user's own close-up within 1 to 3 points of colour down its middle, and the icon within half a point.
- **The call** follows the Island frame: frosted cream glass, 640 by 298 with 48 pt bottom corners, his picture at (15, 43) 180 by 185 with the name tag on its corner, the three 46 pt buttons under it, the pane at x 204 with Chat and Settings tabs by the notch, his lines yellow with the corner by him square, yours plain on the right. He is a bigger close-up in his picture.
- **His words** under the notch are the Speech bubble, 340 wide, with the answers' card hanging off its bottom right as in 13:135. On the desk the box is the same cream bubble with the answers inside it under his words.

Mine, not the user's: the ringing pill (not drawn in Figma: made from the same parts), what the Settings tab shows (what the call is, read only), the answers in the call as buttons, the teal line round his picture while he types, "Call ended" in cream, the chat starting from the top until it is full, and the two-colour office ground until the Blender scene.

Not done: the desk bubble's tail (the box sits beside him, so it has nowhere to point yet), and the desk answers in their own card.

Then the user: still "lacking a lot of refinement": buttons too small, padding round the edges, "that top blur of the chat being awful", and the answers card in the call "such an awkward input box format". So in the call: your answers are a row of 40 pt pill buttons along the bottom of the chat, full width (teal for the first, glass for the rest, the same recipe as the round buttons, `CosyGlassFace` and `CosyAccentFace`); the pane has 20 inside at the sides and bottom and sits 12 in from the island's right and bottom; and the chat shows only the newest lines that fit whole, with no fade. The card and pointer stay under the notch and on the desk, where the user's own Figma frame has them.

Then the user: "if u look at the figma its got the different glassy effect applied to panels and bg not just the raw colours". The Figma frame has Figma's Glass effect on the island (frost 27, refraction 0.8, depth 20, light 0.8 at -45, dispersion 0.5) and on the glass buttons (frost 4.5, refraction 0.21, depth 3, light 0.32 at -90); the panes are plain. So the system has `Cosy.Glass` with those numbers. The island now frosts the desktop picture at the top middle of the screen (`CosyDesk`), as the Figma frosts its backdrop, in place of the system's whitish frost, which hid the colours behind it; and `CosyGlassLight` puts Figma's light on the island's edges and every glass button and answer. Checked off screen over Figma's own backdrop gradient (the "Box on the desk" frame), edge by edge, within 2 to 4 points out of 255 of Figma's picture, and over this Mac's own desktop picture. Refraction and dispersion are kept as numbers, not drawn: over a smooth frost they show next to nothing.

Then the user, on the answer buttons in the chat: "not buttons in chat .. it can be this but without bg the border", with a picture of the pointer card. So in the call your answers are `CosyChoices` with `card: false`: the coral pointer and the words, at the bottom right of the chat, the words ending where your lines do, and no card. The answer pill buttons are gone.

**Checked** with pictures drawn off screen by the small program that builds the real view files, next to the user's Figma and the video call look before, and nothing on the user's screen. The app builds.

## Left over

- **The scroll check is rough.** It knows a wheel moved in the last few seconds while a web page was in front, nothing more. It cannot tell a feed from a long document except by the pauses.
- **Claude only gets a name, a title and an address.** He cannot judge what is on the page. Without Accessibility there is no title either, so for an app Claude has only its name to go on.
- **He makes no sound, and speaks only if asked to.** The sound slots are wired but there are no sound files. "Say it out loud" on the Manager page has him read his lines in the Mac's own voice: a stand-in, off to start with. The voice he ends up with is not decided.
- **Only today's report card is shown.** Fourteen days are kept, but there is no week view.
- **The unasked tidy has one fixed instruction**: sort the loose files into folders by kind and leave existing folders alone. It is not something you can word yourself yet.
- **Firefox.** The plan said he could press ⌘W for you there. Not built: a key press cannot check which tab it lands on. He only tells you off in Firefox.
- **What he closed is forgotten when the app quits**, and a running session does not survive a relaunch.
- **A tidy comes first.** If he is tidying or listening when it is time to walk over, he does not come. The notch, the bubble and the close still happen.
- **The bubble is one more window.** It floats above the island so an open island cannot hide it. Step 6 should decide whether his words belong in the island instead.
- **Style is in three files, not one.** `NotchTheme.swift` (tokens), `HubStyle.swift` (hub parts), `DeskStyle.swift` (desk, filled from `NotchTheme`). Counted on 8 Dec 2026: the app's views use the theme 476 times, and still have about 149 colours, 34 fonts and 43 corner sizes written straight into them. Most are in `IslandViewContent.swift` (44 colours, 27 corners), then `UploadCanvasView.swift`, the Avatar page (the one hub page still in system fonts), `GreetingCanvasView.swift`, `ScreenCapture.swift` and `MailViews.swift`. Step 6 has to pull those out. Nothing was moved yet: without the design there is nothing to move them to.
- **Two ways of calling Claude.** The desk uses `OctopusKit/Brain`, the rest uses the app's `ClaudeCLI`. Same for dictation: two versions.
- **Two ways onto the desktop.** ⌃⌥D (from the fork) sends the notch character to wander the desktop. The desk pet is separate. Step 3 used the desk pet's stage for marching over. The ⌃⌥D one is still there and can go.
- **"claude: login found" in the hub** only means a login is kept on this Mac. The `claude` command can still answer that it is not logged in.
- **Not signed.** macOS forgets permissions on every rebuild until there is a signing identity. See step 7.
- **Old files from the fork.** `notch-pet/scripts/dev-install.sh` and `test-shortcuts.sh` do not work as they are. In `notch-pet/docs/`, these describe parts that are gone (the phone apps, the relay, the website): `ANDROID_LINK.md`, `IPHONE.md`, `RELAY_DEPLOY.md`, `RELAY_LINK.md`, `VOICE.md`, and every `.html` file with `site.css`. `AGENTS.md` is half right: the Mac part holds, the Windows and Linux parts do not. Nothing was removed.
- **He is busy while doing nothing.** At rest the debug build takes a fifth to a third of one processor core, with the placeholder and with the 3D model alike. It is the notch redrawing at the screen's full rate, from the fork. Not measured in a release build. Worth a look in step 7.
- **The 3D model shows in two places only**: the notch and the desk. The small copies of him (agent pills, the state tiles on the Avatar page) are discs in the state's colour. Fifteen live copies of the model on one page cost far more than they told.
- **SceneKit is what shows the model.** Apple is understood to have said in 2025 that SceneKit gets no new features, and to point people to RealityKit. That is from memory and was not looked up, and the SDK on this Mac does not mark SceneKit as deprecated. It works. If the slot ever moves to RealityKit, the two exported files and the clip list stay as they are: only `AvatarModel.swift` and `SceneAvatar.swift` change.
- **His sign-off on the desk is still in Japanese** ("お疲れ様です"), from the octopus idea. Step 4 left it, since it was chosen on purpose. Say if it should go.

## Manager features (steps 3 and 4)

| Feature | What you see | What it needs | Where it is |
| --- | --- | --- | --- |
| Watching | He knows the front app, window title, browser tab and idle time | Accessibility for titles, plus one approval per browser | Step 3, built |
| Focus session | You tell him the task and how long | Nothing | Step 3, built |
| Off-task check | Block list first, Claude for grey areas | The `claude` login, and "Ask Claude" switched on | Built. Claude not tried with a real login |
| Doom-scroll check | 3 minutes of scrolling a web page almost without a break | One approval for that browser | Step 4, built |
| Telling off | Side-eye in the notch, then a speech bubble, then he walks onto the window, then a countdown | Nothing more | Step 3, built |
| Closing tabs | He closes the tab, and you can always reopen it | Safari, Chrome, Edge, Brave, Arc, Vivaldi. Not Firefox | Step 3, built, not tried on a real browser |
| Excuses | "5 more minutes" (rationed), "this is work" (until the session ends, or for good on a guess) and "block it" | Nothing | Built |
| Tidying unasked | "43 files on your Desktop. Filing them in 10." | The `claude` login, and switched on on the Desk page | Step 4, built, not tried on the real Desktop |
| Report card | Today's grade and a few words in manager voice | Nothing | Step 4, built. Today only |

## Calls made so far (not confirmed by the user)

- The 3D octopus replaces both the pixel octopus and the amber capsule.
- He only closes tabs during a focus session the user started. Outside one he only nags.
- What he observes stays on the Mac. Only a grey-area app name, title and URL go to Claude, through the user's own login.
- The octopus has to read at about 30 points tall in the notch, so a simple silhouette and big eyes.

From step 3:

- The ladder's timing: 10, 30, 60, 75 and 85 seconds. All in one place, `Ladder` in `manager/Sources/ManagerKit/Manager.swift`.
- "5 more minutes" twice a session. "This is work" lasts until the session ends.
- A blocked app is hidden, not quit, so nothing unsaved is lost.
- He closes a tab only if its address still matches what he judged. Otherwise he leaves it.
- A guess from a window title never closes anything.
- He never makes macOS show a permission prompt. Only a button on the Permissions page does.
- A link can never start him watching, and never closes anything real.
- The starting block list: youtube.com, reddit.com, x.com, twitter.com, instagram.com, tiktok.com, facebook.com, netflix.com, twitch.tv.
- What he says is all in `Lines.swift`. Step 4 rewrote it in his voice.

From step 4:

- Asking Claude is off until the user switches it on, and the page says exactly what is sent.
- Only the address up to the `?` goes to Claude. Never the rest of it, and never what is on the page.
- A guess never walks over and never closes anything. That covers Claude's answer, the scroll check and a window title.
- "This is work" on a guess lasts for good. On a block-list site it still lasts only until the session ends.
- He waits 20 seconds before asking, asks once per thing per session, and stops at 40 questions.
- Scrolling counts after 3 minutes. A 15 second pause is a break.
- The grade is the share of time on task out of 100, minus 4 for each close, 1.5 for each telling-off and 1 for each "5 more minutes". A from 90, B from 80, C from 68, D from 55.
- The day log keeps the task the user typed and one site or app name per session, for 14 days.
- Tidying unasked is off until switched on, never runs in a session, runs once in 6 hours at most, and gives 10 seconds of warning.
- Judgements use the small model (`haiku`) and get 45 seconds.
- A `claude` that does not stop when asked is stopped for good 3 seconds later.
- He does not speak out loud yet.

From step 5:

- Two files, not one: the model and a clip list next to it. The clip list is the contract between Blender and the app.
- Clips are named exactly after the animation list. An action whose name starts with `_` is left out.
- A clip holds only the bones it moves. Everything else is at rest.
- The app's own hop, shake or squash plays only where the model has no clip of that name.
- He turns about 50 degrees to face where he walks. He is never mirrored.
- The app turns his eye bones, always. A clip that keys an eye bone's rotation wins while it plays.
- One loop takes 0.2 seconds to give way to the next. One-shots do not fade.
- The model is fitted so that the longer of its width and height is the size of the placeholder's body.
- A new export is picked up by itself. No button has to be pressed.
- The model itself shows only in the notch and on the desk.

From the sliders and the hits:

- Tuning is kept next to the model, not in the app's settings, so it travels with the model.
- Blender runs only when a button on the Studio page is pressed, never by itself.
- A hit is a marker in the clip. The app never guesses the frame.
- He freezes for 100 ms on a hit. A light one gets 30% of the freeze, the shake and the flash.
- Three impact frames on the shut, two on a telling-off, one on a poke.
- The bang waits for the slam. With no mark in the clip it comes after 0.7 seconds.
- He is drawn smooth unless "Drawn at" says 12 or 8.
- With Reduce Motion on there is no freeze, flash, shake or impact frame.
- A poke gives a small effect at most every 0.6 seconds.
- Eight bones to an arm. SceneKit took 69 bones without trouble, and the export grew from 1.5 to 2.3 MB.
- A smear is a scale on the arm's first bone for one frame, so it needs nothing the export does not already carry.
- In `close` the slam is on the 14th frame of 25, a little over half a second in.
- `scold` jabs four times a second and `march` stomps twice. Each is a light hit.
- `close` lost its `rise` and `slam` numbers, which were shares of the loop. Frame counts took their place (`wind`, `hang`, `strike` and the rest).
- A new look of the manager's opens the closed notch enough to show him, and it stays while he is cross. Calmly on duty, he goes out of sight again after a minute, as before.

From the block print and the colours:

- The font is Hiragino Sans W9, leaning 12 degrees, 108% wide, swollen by 3.2% of its height with sharp corners, with the letters a hair apart. Kanji, small kana and marks like ！ swell 42% as far.
- The colour behind the words holds its strength behind the words, starts to fade a quarter of the way out and eases away to nothing ("Rays fade" at 75%). It is not strongest in the middle and thinning from there, which is what made it a glow.
- Three bulges: 10%, 16% and 12% of the letters' height, the first and third in one colour and the second in the other.
- The colours behind the words are drawn with 30% of their own grey mixed in ("Muted") and 10% white ("Paler"), and the deeper of a moment's two colours is the bulge next to the letters. Those two numbers are picked by eye from four tries, between the user's "too neon" and "too washed".
- Which colours mean what (orange red for a telling-off, and so on) is my choice, and so are the exact colours, read off the user's second picture by eye.
- The colour behind the words is off for every moment (it was on for the telling-off, the bang and the three good moments).
- Which words go in two rows, and where they break: four letters or more, two on top (three for お疲れ様！). Three-letter words stay in one row. The lower row sits half a letter's height to the right and 4% of it below. The bang and the telling-off are 19% and 17% of the screen's height (they were 22% and 20%), because two rows are twice as tall.
- Which sound effect stands for which moment is my choice: ニコッ (a smile) for back on task, シャキーン (snapping to attention) for a session starting, パチパチ (clapping) for one ending. They took the place of よし！, 集中！ and お疲れ様！, which were him talking in Japanese. So are the English lines. All are fields in Studio.
- The English line is white, half the big word's size, and jumbled and wiggled a third as much, so that it can be read. A space between words is at least 30% of the letters' height.
- What he says after tidying the desk starts "All done" (it started お疲れ様です).
- The saved file keeps only the values that were changed, not the whole moment. A moment the user had touched kept its old Japanese words otherwise. The user's file was a whole copy of "A session ends" with one change (impact frames on): it now holds that one change, and the copy as it was is beside it as effects-as-it-was-2026-12-09.json.
- An effect's height is 6 times the room he takes (2.7 times his size), which makes the bang's letters about half as tall as he is. That number is mine, picked from pictures of a stand-in screen, and is the "All of them" slider. It was the whole height of the screen.
- The burst, the flash and the impact frames are centred on him and his words together and reach just past both. They were centred on him and reached well past the words, which at his size was still a third of the screen across.
- The black focus lines are off for all four moments that had them, not only the countdown the user was looking at. I read "these ones" as the effects in general. The switch is still there.
- The pale haze round him ("Whitens") is off for the two hits. At his size it was a pale ring round him, which is the glow the user turned down.
- The bang and the telling-off spread a little less far (0.6 and 0.55, from 0.8 and 0.7).
- A switch that turns a part of a hit back on puts it at the amount that moment came with, or at a middling amount if it came with none.
- The first letter of a word sits on top of the second, and so on.
- The wiggle runs along the word like a wave, 2.5 times a second, redrawn 12 times a second ("on twos").
- The impact frames go white, black, colour (they went black, white, colour), after the article's "white then black". The colour is the second bulge's.
- "Bits fly out" became fast streaks, 30 of them, moved in steps.
- Each moment keeps its own letters and colours. One button copies a moment's to all of them.

From step 7:

- The first-run page asks for nothing by itself. It opens once, then waits in the sidebar.
- The manager's sounds are named after his moments, one name each, and the countdown reuses `tick`.
- Speaking out loud was not built, because whether he talks at all is a character decision.

From the anger marks:

- The crosser he is, the more marks: one, two, three. "At most" in Studio holds it to fewer.
- They show with "Big effects" off too, because they are part of how he looks, not of a burst.
- A thin white line goes round each mark so it reads on any desktop. The picture given has none.
- Poking him does not give him one. Only the telling-off states do.

