# Micro Manager

A Mac pet that lives in the notch and on the desk. One native Swift app, one character.

He also manages you. Start a focus session and he watches the app and the tab in front, tells you off when you drift to a blocked site, and in the end closes the tab. If you let him, he asks Claude about the things his block list does not cover, and he grades your day. See [PLAN.md](PLAN.md).

Everything you see is a placeholder. The character is a capsule drawn in code until the 3D squid is ready, and the UI is stand-in styling until the design is done.

## What works today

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
- "5 more minutes" works twice a session. "This is work" lets that site through until the session ends.
- He closes only the tab in front, and only if it is still on the blocked site. A blocked app is hidden, never quit. Anything he closed can be reopened from the Manager page.
- "Stay on duty" makes him notice blocked sites outside a session too. There he only says something, every 5 minutes.
- He needs your approval for each browser before he can read its tabs (Permissions page). Works with Safari, Chrome, Edge, Brave, Arc and Vivaldi. In Firefox he can only guess from the window title and tell you off.
- **Ask Claude** (Manager page, off to start with). For something that is not on the block list he asks Claude once whether it fits your task. He sends the task, the app's name, the window title and the page's address up to the `?`, through your own `claude` login. If Claude says no, he tells you off with the reason and stops there. He never closes anything on a guess. "This is work" then lets it through for good, "Block it" adds it to the block list.
- Scroll a web page almost without a break for 3 minutes and he tells you off for that too (in a browser he is allowed to read).
- **Report card.** The Manager page grades today's sessions, A to F, with a few words from him. "Forget today" wipes it.
- **Tidy without being asked** (Desk page, off to start with). When the Desktop has 15, 30 or 50 loose files he says so, counts down from 10 with "Leave it" and "Do it now", and then tidies. Never during a focus session, and once in 6 hours at most.
- What he sees stays in memory on this Mac. Two things leave it, and only these: the question to Claude, if you switched that on, and a short note of each session for the report card (the task, the counts, and the name of the one site or app that cost the most time), kept for 14 days in `Application Support/NotchBuddy/manager-days.json`.

**The hub window** (menu bar, Open Micro Manager) has a page for each of these, plus Desk, Manager, Avatar, Permissions and Settings.

## Layout

| Folder | What it is |
| --- | --- |
| `notch-pet/NotchBuddy/` | The app. Swift, SwiftUI and AppKit. The Xcode project is generated from `project.yml`. |
| `notch-pet/NotchBuddy/Sources/App/Desk/` | Where the desk pet plugs into the app: one host, and the shared character standing on the desk. |
| `notch-pet/NotchBuddy/Sources/App/Manager/` | Where the manager plugs into the app: what is in front, the browser tabs, the bubble, and the host that ties them to the rules. |
| `manager/` | A Swift package the app links. `ManagerKit` is the manager's rules: block list, ladder, session, answers, the report card and his lines, with tests. No window. |
| `octopus/01-desk-cleaner/` | A Swift package the app links. `OctopusKit` is the planner and the file mover, with tests. `DeskPet` is the desk stage, the text box and the carrying. `Octopus` runs the desk pet on its own. |
| `notch-pet/docs/AVATAR.md` | How a character plugs in, and what a 3D model has to contain. |
| `PLAN.md` | What is done and what comes next. |
| `CLAUDE.md` | Rules for coding agents working here. |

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
| `micromanager://manager/answer?say=five` | "5 more minutes". Also `work`, `block` and `reopen`, and `leave` and `now` for the unasked tidy |
| `micromanager://manager/end` | Ends the session |
| `micromanager://manager/duty?on=yes` | "Stay on duty" on or off |
| `micromanager://manager/block?entry=example.com` | Adds to the block list. Also `unblock` |
| `micromanager://manager/claude?on=yes` | "Ask Claude" on or off |
| `micromanager://manager/report` | Writes today's report card, the block list and the always-fine list to the log |
| `micromanager://manager/tidy?over=3` | Checks the practice folder now, and offers to tidy it if it has 3 or more loose files |

The Manager page shows a warning card while this is on. Practice starts from a fresh user's settings every time, whatever you have saved. To practise "Ask Claude" without your login, start the app with `MICROMANAGER_CLAUDE` set to a script that prints an answer.

## Good to know

- **Claude login.** The desk pet, the chat and the manager's "Ask Claude" use the `claude` command with your own login. If he says "Not logged in", run `claude` in a terminal and type `/login`. The "claude: logged in" line in the hub only checks that a login was saved once, so it can be wrong.
- **Permissions.** Nothing is asked when the app starts. The Permissions page lists everything macOS has to allow, with a button for each. The manager needs a browser allowed there before he can tell one site from another in it.
- **Not signed yet.** Builds from this repo are not signed, so macOS forgets what you allowed every time the app is rebuilt.
- **Links.** `micromanager://desk` calls the desk pet. `micromanager://hub/permissions` opens the hub on a page (any page name works). `micromanager://avatar/scolding` plays one state on the character in the notch for a few seconds.
- **A different `claude`.** Start the app with `MICROMANAGER_CLAUDE` set to the full path of another `claude` to use that one.

## Credits

The notch half is built on the open-source [Coucou](https://github.com/Louis-CFM/coucou) by Louis Raillé. Its artwork is left out, see `notch-pet/ARTWORK-REMOVED.md`.
