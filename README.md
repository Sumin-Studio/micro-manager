# Meow-ager

The app people see is called Meow-ager. The repository, the code and the bundle id still say Micro Manager.

A Mac pet that lives on your desk. One native Swift app, one character, and one simple job: for the hours you say you are working, he keeps you off the sites you banned.

The character is a 3D cat in a suit, built into the app. His call and his speech bubbles follow the cosy design system in [notch-pet/docs/DESIGN-SYSTEM.md](notch-pet/docs/DESIGN-SYSTEM.md).

## Download

Get `Meow-ager-<version>.dmg` from [Releases](https://github.com/Sumin-Studio/micro-manager/releases). It needs macOS 15 or later, on Apple silicon or Intel.

1. Open the disk image and drag Meow-ager onto Applications.
2. Open Meow-ager. It is not checked by Apple, so the first time macOS says it cannot check it: click Done, then in System Settings > Privacy & Security scroll down to the line about Meow-ager, click Open Anyway and confirm. Only once.
3. He rings. Pick your hours and your banned sites, and say Allow it when he asks to see your tabs.

Tidying the Desktop uses your own Claude Code, signed in with your own account. Everything else works without it.

To make the download: `./scripts/release.sh` writes `dist/Meow-ager-<version>.dmg` (the version is `CFBundleShortVersionString` in `notch-pet/NotchBuddy/project.yml`), and `--draft` also puts it on a draft GitHub release that nobody sees until it is published. With a paid Apple Developer account it signs and notarizes too, so the warning goes away (see the top of the script).

## How it works

- **The setup call.** The first time you open the app, and at the start of each day, the notch rings and opens into his call. He asks two things, and you answer by picking from the list under the chat: how long you are working today, and what to keep you off. The banned sites are remembered, so most days that is "Keep these". "Let me pick" goes through six kinds of site (social, video, news, shopping, games, chat) one at a time. If macOS has not let him see your tabs yet, he asks once more, and the macOS prompts only show if you say "Allow it".
- **Then he lives on your screen.** He drops out of the notch and walks to his spot at the right end of the Dock. Between things he stands there and has a smoke.
- **The office.** After one quiet minute at his spot he says "Back to the office." in his speech bubble and jumps up into the notch. He stays in view there, small, looking about: watching you. He comes back down when he catches you, on his rounds, and when he has something to say.
- **He watches for those hours, and he is blunt.** Two seconds on a banned site and he gives you a look. Stay for about five and you are caught: he runs to the window, says a few words ("x.com. No."), counts 3, 2, 1 and shuts the tab. About ten seconds in all. There is no box to answer, nothing to reopen, and he says nothing afterwards: he walks back to his spot. Leave the site before he shuts it and he just goes back. Everything he says is a few words. Now and then on a calm day he strolls along the Dock and tells you to hurry up. When the hours end he stops watching and stays as a pet.
- **Click him.** He asks "Yes?" right where he stands, with a short list under his words: skip 5 minutes (twice a day), tidy the Desktop (Claude plans the moves, he carries each file to its folder, and "Put it back" on his right-click menu undoes it), set today up again, and "I quit", which ends today's hours. A second click puts the list away. Clicking the notch or "Call Meow-ager" in the menu bar asks the same on a call.
- **Full screen.** With an app in full screen there is no Dock to stand on, so he drops to the bottom of the screen with a start, and hops back up when the Dock is back.
- **Settings.** The call has a second tab, Settings: your pet (the cat, or "Upload your own" for a 3D model of yours, a `.glb` or `.usdz`, which then moves with the cat's animations), today's hours, the banned sites (take one off, or type one in), and what macOS lets him see, with a button to ask macOS. Changes are kept as you make them. At the bottom is the run-through, for filming him: six scenes you can play one at a time or all in order (the morning ring, closing a tab, a call where he tells you off, three calls you hang up on until he jumps out and stamps, tidying the Desktop, and a smoke break). Each one is the real thing, and a click on him stops it.
- **That is all there is to see.** No window, no Dock icon, no other settings pages. The menu bar has Call Meow-ager, Set up today and Quit.

What he sees stays in memory on this Mac. One thing is written down: a short note of each day for his own count (how many tellings-off, how many tabs closed, and the name of one site). Never a window title or an address.

## The parts underneath

Everything below came before the simple flow above, and most of it is switched off, not gone: `Features.classic` in `Sources/App/Features.swift` hides the fork's island home, its chat, the hub window and its pages, the shortcuts, the text services and the focus session started by hand. The ladder, the call, the desk, the effects and the character are the same code the simple flow runs on. Makers can still draw the hub's pages into pictures in a practice run.

**In the notch**

- Text: select text anywhere, right-click, Services, then a "Micro Manager:" action (fix spelling, improve, shorten, make friendlier, draft a reply, explain an error, summarise, translate).
- Files: drop a file on the notch to convert it.
- Chat with Claude, typed or dictated.
- Screen: grab the front window and ask about it.
- The office: your Claude Code sessions shown as workers, with Allow and Deny.

**On the desk**

- Hold ⌃⌥C, say how to tidy the Desktop, let go. Or tap ⌃⌥C and type.
- Claude plans the moves. The app does the moving, and he carries each file to its folder.
- He only moves files. Delete means the Trash. Nothing is written over. "Put it back" undoes the last tidy.

**The manager**

- On the Manager page in the hub, say what you are working on and for how long. He watches until the time is up.
- Stay on a blocked site and he gets cross in steps: a side-eye in the notch at 10 seconds, a telling-off at 30, he walks onto the window at 60, counts down from 10 at 75, and closes the tab at 85. Go back to work and he stops.
- At each step a manga-style burst comes out of him, wherever he is: bold Japanese words, focus lines, a flash. "えっ！？" as he catches you, "バンッ！" as he shuts the tab. The shut is drawn as a hit, the way anime and fighting games draw one: the screen round him dims as his arms go up, he freezes and flashes white on the frame they land, a few stark impact frames, then the bang with a spark, rings and a shake. Then he speaks, in a bubble under the notch. Both can be changed or switched off: "Big effects" on the Manager page, and each effect on the Studio page. He can also read his lines out loud ("Say it out loud", off to start with). See [notch-pet/docs/EFFECTS.md](notch-pet/docs/EFFECTS.md).
- **He calls you, then he comes down.** When he notices you drifting, the notch rings like an incoming call ("Manager is calling you", auto-answer on) and opens into his call in frosted cream glass: his picture with his name tag on it and your mic, camera (both off) and the teal hang-up under it, and the chat beside it, his lines in yellow and yours as plain words, with your answers at the bottom right and a coral pointer by the picked one. Whatever he says under the notch or on the desk is in a cream speech bubble with his name tag, and the same answers. He checks in first ("Is reddit.com part of your task?") and tells you off on the same call. Decline and he answers anyway. Hang up and he rings back at the next step with "We got cut off." Stay on the site and he gets cross: he leaves the call, drops out of the notch onto the desk, walks to your window and counts down there (never on the call: he can only close it from your window), with the same answers as buttons under his words. He is never on a call and on the desk at once. He springs back up into the notch when you go back to work, after a close (he waits by your window a moment with his arms crossed first), or after 45 quiet seconds. "Try it" on the Manager page rings once to show it.
- **He is out on the desk more.** He comes down to start a session ("I'm watching you", pointing at you) and to give you the result (holding up a report card). In a calm session he drops out of the notch every 8 to 14 minutes, strolls along the bottom of the screen, has a look at what you are doing and goes back up ("Walks the floor" on the Manager page, on to start with). Only when you are at the Mac and nothing is wrong. If the desk is busy (a tidy is on) he says it from the notch instead.
- "5 more minutes" works twice a session. "This is work" lets that site through until the session ends.
- He closes only the tab in front, and only if it is still on the blocked site. A blocked app is hidden, never quit. Anything he closed can be reopened from the Manager page.
- "Stay on duty" makes him notice blocked sites outside a session too. There he only says something, every 5 minutes.
- He needs your approval for each browser before he can read its tabs (Permissions page). Works with Safari, Chrome, Edge, Brave, Arc and Vivaldi. In Firefox he can only guess from the window title and tell you off.
- **Ask Claude** (Manager page, off to start with). For something that is not on the block list he asks Claude once whether it fits your task. He sends the task, the app's name, the window title and the page's address up to the `?`, through your own `claude` login. If Claude says no, he tells you off with the reason and stops there. He never closes anything on a guess. "This is work" then lets it through for good, "Block it" adds it to the block list.
- Scroll a web page almost without a break for 3 minutes and he tells you off for that too (in a browser he is allowed to read).
- **Report card.** The Manager page grades today's sessions, A to F, with a few words from him. "Forget today" wipes it.
- **Tidy without being asked** (Desk page, off to start with). When the Desktop has 15, 30 or 50 loose files he says so, counts down from 10 with "Leave it" and "Do it now", and then tidies. Never during a focus session, and once in 6 hours at most.
- What he sees stays in memory on this Mac. Two things leave it, and only these: the question to Claude, if you switched that on, and a short note of each session for the report card (the task, the counts, and the name of the one site or app that cost the most time), kept for 14 days in `Application Support/NotchBuddy/manager-days.json`.

**The character**

- He is a 3D cat (`avatar/blender/export/cat.usdz`, built into the app, 16 animations of his own). A new user gets him without picking anything. Before the cat the plan was a 3D octopus, made in Blender, and its two stand-ins are still here: one drawn in code, and a rough 3D octopus with the full rig and every animation, made by a script.
- The way in from Blender is built and tried. Run `avatar/blender/export_avatar.py` in Blender, pick the `.usdz` it writes on the Avatar page once, and from then on every new export shows up by itself in the notch and on the desk. The Avatar page lists which of his 24 animations the model has and what plays for the rest. `notch-pet/docs/AVATAR.md` has the rules for the model and an order to work in.

**The hub window** (menu bar, Open Meow-ager) has a page for each of these, plus Desk, Manager, Avatar, Studio, Permissions and Settings. Studio is the workbench: the 3D model on a small platform, one animation at a time, with play, pause and frame steps, and a slider for everything that is set by eye: each animation's own numbers (how long, how far, how fast), how fast it plays, his size, how his head and body follow the pointer, the light on him, what he does when something lands, and every part of each effect. It is also where a model that was not made on the octopus's rig is told which bones are its eyes and head and which of its clips is which. Its first page, Start here, groups what macOS has to allow by what he does, and opens by itself the first time.

## Layout

| Folder | What it is |
| --- | --- |
| `notch-pet/NotchBuddy/` | The app. Swift, SwiftUI and AppKit. The Xcode project is generated from `project.yml`. |
| `notch-pet/NotchBuddy/Sources/App/Desk/` | Where the desk pet plugs into the app: one host, and the shared character standing on the desk. |
| `notch-pet/NotchBuddy/Sources/App/Manager/` | Where the manager plugs into the app: what is in front, the browser tabs, the bubble, his call in the notch, and the host that ties them to the rules. |
| `manager/` | A Swift package the app links. `ManagerKit` is the manager's rules: block list, ladder, session, answers, the report card and his lines, with tests. No window. |
| `octopus/01-desk-cleaner/` | A Swift package the app links. `OctopusKit` is the planner and the file mover, with tests. `DeskPet` is the desk stage, the text box and the carrying. `Octopus` runs the desk pet on its own. |
| `avatar/` | A Swift package the app links. `AvatarKit` reads the 3D model exported from Blender and cuts it into named clips, with tests. `avatar-check` looks at a model without the app. `avatar/blender/` has the export script and a test model. |
| `notch-pet/docs/AVATAR.md` | How a character plugs in, every state and animation, and how to make and export the 3D octopus. |
| `notch-pet/docs/EFFECTS.md` | The manga-style bursts at the manager's big moments: what plays when, and how to change them. |
| `notch-pet/docs/SOUNDS.md` | Every sound the app asks for and when. There are no sound files yet. |
| `PLAN.md` | What is done and what comes next. |
| `CLAUDE.md` | Rules for coding agents working here. |

## Install it for everyday use

One script builds a Release app, signs it the same way every time and puts it in `/Applications` as Meow-ager. Signed the same way, macOS keeps what you allowed (Accessibility, your browser) from one build to the next. An unsigned Debug build is asked again after every build.

On a Mac with Xcode and XcodeGen (`brew install xcodegen`):

```bash
./scripts/install.sh
```

For a Mac with no Xcode, package on a Mac that has it:

```bash
./scripts/install.sh --package
```

That writes `dist/Meow-ager.zip`. Move it to the other Mac's Downloads folder and run this in Terminal there:

```bash
cd ~/Downloads && unzip -oq Meow-ager.zip; bash Meow-ager/install.sh
```

The signature: the script uses the certificate named in `MEOWAGER_SIGN` if you set it, then a local one called "Meow-ager Local", then an Apple Development certificate if Xcode has one, and signs ad hoc if there is none of those. Ad hoc works, but macOS forgets the permissions at each new build. To make the local certificate, once:

```bash
./scripts/install.sh --make-cert
```

It is self-signed and kept in a keychain file of its own in `~/Library/Application Support/Meow-ager`. Your login keychain is not touched. A zip packaged on that Mac carries the signature, so the other Mac keeps its permissions across updates too.

First run: he rings. Pick your hours and your banned sites, say "Allow it" when he asks to see your tabs, and click Allow on the macOS prompts yourself. Then he is on your desk.

## Build and run

You need Xcode, XcodeGen (`brew install xcodegen`) and Claude Code, logged in (run `claude`, then `/login`).

```bash
cd notch-pet/NotchBuddy
xcodegen
xcodebuild -project NotchBuddy.xcodeproj -scheme NotchBuddy -configuration Debug -derivedDataPath ../.build/DerivedData build
open ../.build/DerivedData/Build/Products/Debug/MicroManager.app
```

Tests for the file mover and for calling `claude`:

```bash
cd octopus/01-desk-cleaner
swift test
```

Tests for the manager's rules:

```bash
cd manager
swift test
```

Tests for reading the 3D model:

```bash
cd avatar
swift test
```

To look at a model exported from Blender without the app (it prints which animations it has, and draws four moments of each into `clips.png`):

```bash
cd avatar && swift run avatar-check /path/to/avatar.usdz /folder/for/pictures
```

## Shortcuts

| Keys | What it does |
| --- | --- |
| ⌃⌥C | Call the desk pet. Hold to talk and let go to send, or tap and type. |
| ⌃⌥Space | Open the chat in the notch |
| ⌃⌥S | Ask about the front window |
| ⌘⇧S | Capture part of the screen for Claude |
| ⌘⇧N | Open or close the notch |
| ⌃⌥A | Jump to a waiting alert |
| ⌃⌥T | Jump to the agent's terminal |
| ⌃⌥W | Attach the front window |
| ⌃⌥] and ⌃⌥[ | Next and previous pill |
| ⌃⌥M | Mute or unmute sounds |
| ⌃⌥D | Send the character to the desktop and back (from the fork, not the desk pet) |

They are all in one list in the hub, under Settings, and can be changed there.

## Try the desk pet without touching your Desktop

Start the app with a practice folder and he tidies that folder instead:

```bash
open ../.build/DerivedData/Build/Products/Debug/MicroManager.app --args -deskPracticeFolder /full/path/to/a/folder
```

The Desk page shows a warning card while this is on. In this mode only, the link `micromanager://desk/say?text=put%20the%20pdfs%20in%20Papers` runs a whole tidy without the keyboard. A link can never move your real files.

## Try the manager without being watched

Start the app in practice and he reacts to a made-up front window, closes nothing real and saves no setting. `-managerSpeed 5` makes every wait five times shorter.

```bash
open ../.build/DerivedData/Build/Products/Debug/MicroManager.app --args -managerPractice YES -managerSpeed 5
```

Then drive him with links, which only work in this mode:

| Link | What it does |
| --- | --- |
| `micromanager://manager/start?task=Write%20the%20report&minutes=25` | Starts a session |
| `micromanager://manager/see?app=Safari&bundle=com.apple.Safari&url=https://www.reddit.com/` | Puts that in front. With no `app`, nothing is in front. Add `&title=...` for a window title and `&scrolling=yes` to scroll it without a break |
| `micromanager://manager/answer?say=five` | "5 more minutes". Also `work`, `block` and `reopen`, and `leave` and `now` for the unasked tidy. On a call, also his call's buttons: `pickup`, `decline`, `hangup` and `mic` |
| `micromanager://manager/call` | He rings once, as "Try it" on the Manager page does. `?phase=ringing`, `live` or `over` puts a made-up call in the notch for 8 seconds instead |
| `micromanager://manager/floor` | He walks the floor now: drops out of the notch, strolls, has a look and goes to his spot |
| `micromanager://manager/office` | He goes back to the office now, as he does after one quiet minute at his spot |
| `micromanager://manager/click` | A click on him out on the desk: he asks what you need right there |
| `micromanager://manager/scene?name=smoke` | Plays one scene of the run-through: `morning`, `tab`, `call`, `hangup`, `tidy` or `smoke`. `&all=1` goes on through the rest |
| `micromanager://manager/end` | Ends the session |
| `micromanager://manager/duty?on=yes` | "Stay on duty" on or off |
| `micromanager://manager/block?entry=example.com` | Adds to the block list. Also `unblock` |
| `micromanager://manager/claude?on=yes` | "Ask Claude" on or off |
| `micromanager://manager/report` | Writes today's report card, the block list and the always-fine list to the log |
| `micromanager://manager/marks?at=1.3` | Draws his anger marks into a picture, that long after he got cross. Nothing shows on screen |
| `micromanager://manager/tidy?over=3` | Checks the practice folder now, and offers to tidy it if it has 3 or more loose files |

The Manager page shows a warning card while this is on. Practice starts from a fresh user's settings every time, whatever you have saved. To practise "Ask Claude" without your login, start the app with `MICROMANAGER_CLAUDE` set to a script that prints an answer.

## Good to know

- **Claude login.** The desk pet, the chat and the manager's "Ask Claude" use the `claude` command with your own login. If he says "Not logged in", run `claude` in a terminal and type `/login`. The "claude: login found" line in the hub only means a login is kept on this Mac. Claude can still say it is not logged in.
- **Permissions.** Nothing is asked when the app starts. Start here groups what macOS has to allow by what he does, and the Permissions page lists the same things in one go, with a button for each. The manager needs a browser allowed there before he can tell one site from another in it.
- **No sound yet.** The app asks for a sound at many moments but ships no sound files. `notch-pet/docs/SOUNDS.md` says where to drop one to try it.
- **Not signed yet.** Builds from this repo are not signed, so macOS forgets what you allowed every time the app is rebuilt.
- **Links.** `micromanager://desk` calls the desk pet. `micromanager://hub/permissions` opens the hub on a page (any page name works). `micromanager://avatar/scolding` plays one state on the character in the notch for a few seconds.
- **A different `claude`.** Start the app with `MICROMANAGER_CLAUDE` set to the full path of another `claude` to use that one.

## Credits

The notch half is built on the open-source [Coucou](https://github.com/Louis-CFM/coucou) by Louis Raillé. Its artwork is left out, see `notch-pet/ARTWORK-REMOVED.md`.
