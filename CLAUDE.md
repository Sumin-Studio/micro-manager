# Micro Manager: guide for coding agents

One Mac app: a pet in the notch and on the desk, the same character in both, who also manages the user: he watches what is in front during a focus session, tells them off, and closes the tab. Read `PLAN.md` for what is done and what is next. `README.md` has what the app does.

`octopus/CLAUDE.md` and `notch-pet/CLAUDE.md` were written when these were two separate apps. Their rules about files, Claude and settings still hold. Where they disagree with this file on names, layout, build or the bundle id, this file wins.

## Where things are

| Path | What it is |
| --- | --- |
| `notch-pet/NotchBuddy/project.yml` | The Xcode project, as XcodeGen input. Never edit the `.xcodeproj` or `Resources/Info.plist` by hand: change `project.yml` and run `xcodegen`. |
| `notch-pet/NotchBuddy/Sources/App/` | The app. Notch island, hub window, chat, text actions, file convert, screen grab, agent monitoring. |
| `notch-pet/NotchBuddy/Sources/App/Desk/` | `DeskPetHost` (starts the desk pet, passes shortcuts and style to it) and `DeskAvatarCharacter` (the shared character standing on the desk). |
| `notch-pet/NotchBuddy/Sources/App/Avatar/` | The character boundary: `AvatarRenderer`, `PlaceholderAvatar`, `SceneAvatar` (the 3D slot). |
| `notch-pet/NotchBuddy/Sources/App/Manager/` | The manager in the app. `ManagerHost` feeds the rules and acts on them (notch mood, bubble, the walk over, the close, the unasked tidy). `ActivityWatcher` reads what is in front and whether it is being scrolled. `BrowserTabs` reads and closes the front tab. `ManagerBubble` is his words under the notch. `GreyAreas` puts one question to Claude. `DayLog` is the report card's file. |
| `notch-pet/NotchBuddy/Sources/App/Hub/` | Hub pages. `DeskPage`, `ManagerPage` and `PermissionsPage` are ours, the rest came with the fork. |
| `manager/Sources/ManagerKit/` | The manager's rules, with no window: `BlockList`, `Manager` (the ladder, the session, the answers, when to ask Claude, the scroll count), `ReportCard` (the grade), `DayBook` (what the day log holds), `Lines` (everything he says). Has the tests. Change his behaviour here, test first. |
| `octopus/01-desk-cleaner/Sources/OctopusKit/` | `Brain` (asks `claude` for a plan with `plan`, or one small question with no tools with `ask`), `Mover` (moves files, logs, undoes), `Tidy`. Has the tests. |
| `octopus/01-desk-cleaner/Sources/DeskPet/` | The desk stage, text box, carrying show, dictation. `Summon` is the front door a host app uses. `CharacterView` is what a host subclasses to supply the character. |
| `octopus/01-desk-cleaner/Sources/Octopus/` | A thin runner for the desk pet on its own. |

## Build and test

```bash
cd notch-pet/NotchBuddy && xcodegen && xcodebuild -project NotchBuddy.xcodeproj -scheme NotchBuddy -configuration Debug -derivedDataPath ../.build/DerivedData build
```

```bash
cd octopus/01-desk-cleaner && swift build && swift test
```

```bash
cd manager && swift test
```

The app is `notch-pet/.build/DerivedData/Build/Products/Debug/MicroManager.app`. Bundle id `studio.sumin.micromanager`.

To check the desk pet without the keyboard, the mouse or the real Desktop:

1. Start it with `open -g MicroManager.app --stdout out.log --args -deskPracticeFolder /a/test/folder -deskVoice NO`.
2. Check with `pgrep -fl MicroManager` that the running copy has the practice argument. After a crash, opening a link starts the app again without it.
3. `open -g "micromanager://desk/say?text=..."` runs a tidy. `out.log` gets `state:` and `says:` lines.
4. `open -g "micromanager://hub/desk"` opens a hub page (this brings the app to the front). Capture one window with `screencapture -l <window id>`, never the whole screen.
5. `open -g "micromanager://avatar/scolding"` plays one state in the notch for a few seconds.

To check the manager the same way, add `-managerPractice YES -managerSpeed 5` to the launch. What is in front is then made up, nothing real is closed and no setting is saved. `open -g "micromanager://manager/start?task=X&minutes=25"`, then `.../manager/see?app=Safari&bundle=com.apple.Safari&url=https://www.reddit.com/`, and `out.log` gets `manager:` and `manager says:` lines. The full list of links is in `README.md`. These links do nothing outside practice. Practice starts from a fresh user's settings, so switch things on by link (`.../manager/claude?on=yes`).

Three more things that help:

- `-coucouOpenAtLaunch '<false/>'` on the launch keeps the hub window from opening and coming to the front.
- In a practice run, `open -g "micromanager://hub/manager?picture=1"` draws the whole page into a PNG in the temporary folder (the log says where) without showing a window. Use it in place of step 4 while the user is working.
- `-avatarKind placeholder` on the launch shows the placeholder for that run, whatever avatar the user has picked. Never change their saved setting.
- `MICROMANAGER_CLAUDE=/path/to/a/script` in front of `open` swaps the `claude` command for a stand-in that prints an answer. Use it for anything that would ask Claude. `open` hands your shell's whole environment to the app, so from inside a Claude session start it with `env -i HOME="$HOME" USER="$USER" PATH=/usr/bin:/bin open -g ...` and add only what the run needs.

## Rules

- **Placeholder only.** The user designs the UI (Figma or Paper) and makes the 3D squid in Blender. Build behaviour. Do not polish the look and do not draw a character.
- **Style lives in three files.** `Sources/App/Theme/NotchTheme.swift` holds the tokens. `Sources/App/Hub/HubStyle.swift` holds the hub's parts. `DeskPet/DeskStyle.swift` holds the desk's, and `DeskPetHost.applyStyle()` fills it from `NotchTheme` at start. New UI reads colours, fonts and sizes from these. Never put a colour or a font in a view.
- **One character.** Everything that draws him goes through `AvatarRenderer`. The desk uses the same one through `DeskAvatarCharacter`. A new state is added once, to `BotState`, and both places get it. Then give it a look in `PlaceholderAvatar`, a clip name in `SceneAvatar`, a tile on the Avatar page and a row in `notch-pet/docs/AVATAR.md`, which is the animation list for the 3D squid.
- **Never delete a user file.** The app only moves files, delete means the Trash, nothing is written over, every move is logged and can be undone.
- **Claude plans, the app moves.** Claude runs through the `claude` command with looking-only tools and hands back a list of moves.
- **Never write `~/.claude/settings.json`** without the user clicking a button for it. Do not click "Install hooks" for them.
- **Never approve a macOS permission prompt for the user.** Nothing asks at launch. Prompts come from the Permissions page or from first use.
- **The manager never makes macOS ask.** He reads a browser only when it is already allowed (`PermissionCheck.automation(of:ask: false)`), and he never speaks to a browser that is not running, because that would open it.
- **What he closes.** Only during a focus session the user started. Only the tab in front, and only if its address is still the one he judged: the check and the close are one AppleScript, and the address goes in as an argument, never pasted into the script. An app is hidden, never quit. A guess from a window title never closes anything.
- **What he sees stays in memory.** Never write the front app, a title or an address to disk or to the log, and never send it anywhere. Two things are allowed out, and nothing else: the question to Claude, and the day log.
- **The question to Claude** only goes when the user has switched on "Ask Claude". It holds the task, the app's name, the window title and the address cut at `?` or `#` (`Manager.bare`). It goes through `Brain.ask`, which runs `claude` with every tool off. Anything Claude says is a guess.
- **A guess never acts.** Claude's answer, the scroll check and a window title stop at a telling-off (`Offence.canAct`). Only a block-list site or app can be walked over to and closed.
- **The day log** holds, per session, the task, counts and one site or app name. Never a title or an address. A practice run never touches the file.
- **Tidying unasked** is the user's switch on the Desk page. Never in a focus session, never without the 10 second warning and its "Leave it" button.
- **A stand-in for `claude` in tests.** Never spend the user's Claude login on a test run. The `OctopusKit` tests and practice runs use `MICROMANAGER_CLAUDE`.
- **A link can never start him watching or close anything real.** `micromanager://manager/...` only works in practice.
- **Testing a tidy.** The user's call (in `octopus/CLAUDE.md`) is to test on the real Desktop, and that stands when the user is the one testing. An agent working alone uses `-deskPracticeFolder`, so nothing of the user's moves while they are not watching.
- **Swift 6 and system callbacks.** A closure made inside `@MainActor` code and handed to a system API that calls back on another queue crashes at run time (this happened with `SFSpeechRecognizer.requestAuthorization`). Put such calls in a `nonisolated` function, as `Listen.ask()` does.
- **Names kept on purpose.** Keychain service `studio.sumin.notchpet`, the folders `Application Support/NotchBuddy` and `Application Support/Octopus`, the `notchpet://` scheme, and the `NotchBuddy` target and folder names. Renaming them loses saved keys and settings, so only do it as a planned move.
- Plain words, short notes, no em dashes.
