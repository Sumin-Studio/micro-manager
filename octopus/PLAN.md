# Plan: Part 1, the desk cleaner

The octopus is your Claude. Press a shortcut and he appears on the Dock, already listening. Tell him how to clean up ("put the screenshots in the COTH folder, bin the screen recordings") and he goes and does it. Your words decide where things go. There are no fixed rules.

Code lives in `01-desk-cleaner/`. One milestone = one branch.

## What happens, step by step

1. **Hidden.** Nothing is on screen until you call him.
2. **Summon.** Press the shortcut. He appears at the right end of the Dock, near the Trash, already listening. A small, subtle text box opens next to him.
3. **Tell him.** If the mic is on, talk and your words show in the box as you speak. Or type in the same box.
4. **Send.** Let go of the shortcut if you held it, or press Return.
5. **Think.** Your words and a list of what is on the Desktop go to Claude. Claude sends back a plan: which file goes where.
6. **Do it.** He walks to each file, picks it up, carries it to its folder and drops it in. One at a time, slow on purpose. It is meant to be cute, not efficient.
7. **Done.** He comes back, bows, and the box says what he did ("All done · 9 to COTH, 3 to the Trash"). A few seconds later he leaves.
8. **Undo.** Say or pick "put it back" and everything returns to where it was.

## How Claude is linked

- It uses the `claude` command already on this Mac, with your login (version 2.1.312, at `/opt/homebrew/bin/claude`). No new key, no new account.
- Each summon is one Claude session. That is the first "employee" of the office.
- Claude is started lean: none of your plugins, hooks or tool servers are loaded. That way a plan takes 4 to 7 seconds (measured 18 Nov). With everything loaded it took 42, so the lean start replaces the warm-up idea.
- To find a folder you name, Claude may run two looking commands, `ls` and `mdfind`. Everything else is refused.
- Claude only plans. It can look around (list folders, read file names and dates) but it does not move anything itself. It hands back a list of moves.
- The app does the moving. That keeps the safety rules in one place:
  - Move only. "Delete" means move to the Trash, where you can still get it back.
  - Every move is logged, so undo always works.
  - If the plan is not clear enough to act on, he asks one short question in the box.
- If you name places, he uses exactly those and leaves the rest where it is.
- If you only say "clean up", he chooses: loose files go into a few sensible folders, using ones already on the Desktop when they fit. Folders stay where they are.
- Nothing goes to the Trash unless you ask.

## Milestones

| # | Milestone | Matrix rows | Done when | Branch |
|---|-----------|-------------|-----------|--------|
| M1 | On the Dock | 1 | The app shows a red circle standing on the Dock | `m1-on-the-dock` |
| M2 | Summon and listen | 2 | He is hidden until the shortcut is pressed. Press it: he appears on the Dock with a small text box, already listening. Spoken words show live, and typing works in the same box. Send: the final sentence is captured | `m2-summon` |
| M3 | Claude makes the plan | 3 | Your sentence plus the Desktop file list goes to Claude, and a list of moves comes back. Printed for checking while building only; the finished app does not show it. Nothing moves yet | `m3-claude-plan` |
| M4 | Do it, and undo | 4, 5 | The app carries out the plan on the real Desktop. "Put it back" restores everything | `m4-do-and-undo` |
| M5 | The show | 6 | He walks to each file, picks it up, carries it and drops it in its folder, one at a time, in step with the real moves. He looks busy while Claude thinks | `m5-the-show` |
| M6 | Simon's sprites and polish | 7 | Red circle swapped for the octopus sprite sheet. Bows, sleep, sounds, a menu bar item with Undo and Quit | `m6-sprites` |

Status, 18 Nov: M1 to M5 are built and tested. Voice still needs Simon to try it. M6 (sprites) waits for Simon's art.

## How it is built

- **Stage.** One see-through, borderless window the size of the screen, floating above the Dock. Clicks pass through everywhere except on him and his text box. The window is hidden until he is summoned (M1 shows him all the time, M2 changes that).
- **Dock.** Dock height comes from the gap between the full screen and the usable screen. His spot is the right end of the Dock.
- **Shortcut.** A global hotkey that knows press and release. Press makes him appear and listen. Hold and let go sends what you said. A quick tap leaves the box open to talk or type, and Return sends. Working pick: Control + Option + Space.
- **Text box.** Small and subtle, next to him. It shows spoken words live and takes typing.
- **Voice to text.** Apple's built-in speech recognition, running on the Mac. Words appear as you speak.
- **Claude.** The app runs `claude` in the background with your sentence, the Desktop file list, and read-only look-around tools. It asks for the answer as a strict list: file, where it goes.
- **Mover.** Plain Swift: check the plan, move the files, write the log, undo from the log. This is the part with real tests.
- **The walk.** Finder is asked where each Desktop icon sits. He walks there, the real file moves as he picks it up, and a copy of its icon rides on his head to the folder. A folder that is not on the Desktop gets a stand-in icon next to him.
- **Permissions first.** Everything macOS has to allow is asked when the app starts, never in the middle of a tidy.
- **Sprites.** Simon draws them. Until then he is a plain red circle. The code is ready for a sprite sheet: one PNG plus a small JSON file that names each pose.

Borrow from `../FUN/notch-pet`, which already has working versions of three of these: `HotKeyCenter.swift` (shortcut), `MacDictation.swift` (voice to text), `Brain/ClaudeCLI.swift` (running `claude`).

Files: the app is in `Sources/Octopus/` (`main.swift`, `Summon.swift`, `Stage.swift`, `Dock.swift`, `Hotkey.swift`, `Listen.swift`, `TextBox.swift`, `Sprite.swift`, `DevTool.swift`). The parts with no window are in `Sources/OctopusKit/` (`Brain.swift`, `Mover.swift`, `Tidy.swift`, `Plan.swift`) with tests in `Tests/`. The show is in `Show.swift` and `DesktopIcons.swift`, and the launch questions in `Permissions.swift`.

Handy while building, from `01-desk-cleaner/`: `swift test`, `swift run Octopus --plan "words"` (prints the plan, moves nothing), `swift run Octopus --tidy "words"`, `swift run Octopus --undo`.

## The sprite sheet (Simon draws this)

A starting point, change anything:

- One see-through PNG, every frame the same size (32 x 32 is a good start), one row per pose.
- Poses the code will look for: idle, listen, think, walk, grab, carry, drop, bow, sleep.
- A few frames each is plenty (2 to 6).
- He faces right; the code flips him to walk left.

## Testing

Everything is tested on the real `~/Desktop` (Simon's call). No fake Desktop.

- M3: send real sentences, read the plan that comes back, move nothing.
- M4, in this order: save a list of where everything is. Carry out a plan. Check each file landed where the plan said. Undo. Check everything matches the saved list.
- M1, M2, M5, M6: launch, screenshot or record the screen, look at the frames. Voice needs Simon to speak, so M2 also has a way to feed in a recorded sentence.

## What macOS will ask you to allow (once each, all when the app starts)

- Microphone and Speech Recognition, for voice.
- Desktop, Documents and Downloads folders, and any plugged-in drive.
- Talking to Finder, to read where icons sit.
- Accessibility, to see exactly where the Trash is.

These need a real app (not just a command in Terminal), so M1 already builds a small `Octopus.app`.

## Out of scope for Part 1

- Looking inside files (reading what a screenshot shows). First version goes by name, type and date. Good next step.
- Tidying on a timer or by himself.
- Quick tasks that are not about files (Part 2 uses the same summon for those).
- Settings screens, more than one screen, a Dock on the side or hidden.

## Decided by Simon (18 Nov)

- The project lives in `Satechi SSD/Work/Octopus`, on its own, not in the FUN lab.
- Test on the real Desktop.
- Simon draws the octopus sprites. Red circle until then.
- He is linked to Simon's Claude. The instruction says where files go.
- He is hidden until the shortcut is pressed. Then he appears on the Dock, already listening, with a small, subtle text box next to him. Voice if the mic is on, typing in the same box.
- He just does it. No "are you sure" step and no plan shown first. Undo is the safety net.
- All permissions are asked when the app starts.
- The tidy is a show: one file at a time, walk, pick up, carry, drop. Inefficient on purpose.
- A bare "clean up" lets Claude choose the folders.

## Calls I made, tell me if wrong

1. **Shortcut:** Control + Option + Space. Hold, talk, let go to send. Or tap, then talk or type, and press Return.
2. **Delete means Trash:** never a real delete.
3. **He goes by file names, types and dates** for now, not what is inside the file.
4. **Working name:** Tako (タコ, octopus).
5. **Leaving:** he goes away 6 seconds after he is done. Escape or a tap of the shortcut sends him away early.
6. **Claude model:** sonnet, for speed.
7. **Typing wins:** once you type in the box, the microphone stops for that visit.
8. **Hello on launch:** he shows for 5 seconds when the app starts, so you know he is running.
