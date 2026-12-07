# Log: Octopus

Newest entry at the top. Every iteration, test run, and decision.

## 2026-11-18 16:15. A bare "clean up" lets him choose
- Simon: yes, let him choose. Claude's rules in `Brain.swift` now say: named places are followed exactly and the rest stays, a bare "clean up" lets Claude sort loose files into a few sensible folders (existing Desktop folders first), folders stay put, and nothing goes to the Trash unless asked. `CLAUDE.md` and `PLAN.md` say the same.
- Checked with five throwaway files, nothing moved: "clean up" sent the photo, screenshot and recording to the existing "Photo and video" folder and the PDF and text file to a new "Documents" folder. "Put the pdf in a folder called Bills" moved only the PDF. Test files removed, Desktop listing unchanged.
- The app was rebuilt, so macOS asks for the permissions again.

## 2026-11-18 16:03. Permissions at launch, and the one-by-one show
- Simon: the app should take all its permissions when it starts, not in the middle of a tidy. And the tidy should be slow and cute on purpose: he walks to each file, picks it up, carries it to its folder and drops it in, one at a time. Not efficient, and that is the point.
- Permissions (`Permissions.swift`): on launch he shows "Getting ready. Click Allow if macOS asks." and asks for everything in a row: microphone, speech, Desktop, Documents, Downloads, plugged-in drives, Finder (to learn where icons sit), and Accessibility (to see the Trash, asked once). macOS stays silent for anything already answered.
- The show (`Show.swift`, `DesktopIcons.swift`): Finder is asked where each Desktop icon sits. He walks there with a small hop, the real file moves at the moment he picks it up, a copy of its icon rides on his head, and he drops it into the folder. A folder on the Desktop is walked to. The Trash is the one in the Dock. A folder somewhere else (another drive, Documents) gets a stand-in folder icon with its name on the Dock line next to him. A file that cannot move gets a head shake. At the end he walks home and bows.
- The text box hides during the show and comes back with the result. Walking speed is one number in `Show.swift` (520 points a second).
- The eight-at-once idea from the old plan is dropped.
- How it was checked: three throwaway files on the real Desktop, two runs, with frames captured of only the Finder icons and the Octopus window.
  - Run 1, into a new Desktop folder plus the Trash: he stood under each file with its icon on his head, then stood by the new folder. Result line correct.
  - Run 2, into a new folder in the home folder: the stand-in folder with its name appeared by the Dock and he carried both files to it.
  - Both runs were undone and the Desktop matched its listing from before. 13 tests still pass.
- Not seen: the drop into the Trash (it ran, the frames missed it), the bow, and the permission prompts themselves. Those need Simon's eyes.
- Seen in the log: Simon's own first run ("clean up", typed) moved 12 files into "Photo and video" through the real app. Claude picked that folder by itself, although the rule says files with no stated place stay. Worth a decision.
- No commits.

## 2026-11-18 15:40. M2 to M4 built: summon, Claude plans, he moves, undo
- Simon asked to build it for real and test it. Built in `01-desk-cleaner/`:
  - `Hotkey.swift`: Control + Option + Space, knows press and release. No permission needed.
  - `TextBox.swift`: the small dark text box next to him. Shows voice words, takes typing, shows what he did. Return sends, Escape closes.
  - `Listen.swift`: voice to text with Apple's built-in recogniser.
  - `Summon.swift`: the flow. Hidden, listening, busy, telling, hidden again.
  - `Sources/OctopusKit/`: `Brain.swift` (runs `claude`), `Mover.swift` (moves, log, undo), `Tidy.swift`, `Plan.swift`. Tests in `Tests/`.
- How it behaves: tap the shortcut and he appears with the box open. Talk or type, Return sends. Or hold the shortcut, talk, let go to send. He pulses while busy, says what he did, and leaves after 6 seconds. Tap again or Escape sends him away. Right-click him for "Put back the last tidy" and Quit. On launch he shows for 5 seconds to say he is there.
- Claude: runs lean (no plugins, hooks or tool servers), on the sonnet model. A plan takes 4 to 7 seconds, not 42, so no warm-up is needed. Claude may only run `ls` and `mdfind` to look for folders. Tested: four write commands were all refused.
- Mover rules: only items sitting on the Desktop, never writes over a file (a clash becomes "name 2"), delete means Trash, every move is logged to `~/Library/Application Support/Octopus/moves.jsonl` as it happens. Undo goes back one tidy at a time.
- How it was checked:
  - `swift test`: 13 tests pass (move, undo exact, no overwrite, unsafe moves skipped, Trash and back, odd spaces in screenshot names).
  - Plans for the real Desktop, nothing moved: three instructions. Screenshots and screen recordings were picked correctly. For "the COTH folder" he asked which folder, because no folder with that name was found.
  - Real Desktop, real moves: put three throwaway test files on the Desktop, told him to file two in a new folder and bin one. Done in 4 seconds. Undo put all three back and removed the folder. The Desktop listing matched before and after, and matched the start again once the test files were removed.
  - On screen: ran the same instruction through the text box and captured the window: typed text wraps in the box, "Thinking", then "お疲れ様です · 2 to Octopus Test, 1 to the Trash".
  - The real shortcut in `Octopus.app`, with pretend key presses: tap opens, typing lands in the box, Return sends, hold with nothing said stays open, tap closes, Escape closes.
- Not checked, needs Simon:
  - Voice. macOS asks for the microphone and speech on the first summon, and Simon has to click and speak.
  - The Desktop permission prompt for `Octopus.app`. The moves were tested from the terminal build, which already had access.
  - Finding a folder on the SSD by name.
- One thing went wrong in testing: a long line of pretend key presses stopped landing in the box after 9 letters. Simon was using the Mac at the time, so focus most likely moved. The rest of those letters may have gone to the app he had in front. After that the typing test was changed to feed keys only to Octopus's own window.
- Still local signature: macOS will ask for the permissions again after every rebuild.
- Not built: icons flying to him (M5), sprites (M6). No commits.

## 2026-11-18 15:16. He appears on the shortcut. Claude brain tested
- Simon: he is hidden until the shortcut is pressed. Then he appears on the Dock already listening, with a small, subtle text box next to him. Voice if the mic is on, or type in the same box. `PLAN.md`, `BRIEF.md` and `CLAUDE.md` updated. "Bubble" is now "text box".
- M1 as built still shows him all the time. Hiding him until the shortcut is part of M2.
- My calls, not yet confirmed: hold and let go sends, or tap then Return. He leaves a few seconds after he is done, Escape sends him away early.
- Brain test: ran the `claude` command with Simon's login, one instruction and five made-up file names (the real Desktop was not read). The right plan came back as a strict list. It took 42 seconds, so Claude should start warming up when the shortcut is pressed. Later calls were not timed today.
- Not checked: Anthropic's rules for giving an app like this to other people who use their own subscription.

## 2026-11-18 15:10. M1 built: red circle on the Dock
- Built in `01-desk-cleaner/`: a Swift package (`main.swift`, `Stage.swift`, `Dock.swift`, `Sprite.swift`), `Info.plist`, and `build-app.sh`, which makes `Octopus.app` (id `studio.sumins.octopus`, no Dock icon of its own, local signature). The built app is ignored by git.
- What it does: one see-through window over the whole screen, one level above the Dock. A 48 pt red circle stands on top of the Dock. Clicks pass through everywhere except on the circle. Right-click the circle for Quit.
- It does not show over full-screen apps, because there is no Dock there.
- Where the right end is: macOS only tells an app where the Trash sits if the app is allowed under Accessibility. Without that the app counts Dock icons from the Dock settings and open apps. It cannot count minimised windows, so he lands half an icon left for each one (1.5 icons left of the Trash today, with 3 minimised windows). With Accessibility he stands right above the Trash. The right-click menu has an item that asks for it. This is one more permission than the plan listed. Simon's call whether to allow it.
- How it was checked:
  - `swift build` and `./build-app.sh`: no errors.
  - Opened `Octopus.app`, grabbed only its window and the Dock's window, laid one over the other and looked. Circle bottom is 63 pt up, Dock top is 62 pt up. He stands on the Dock.
  - Same check with Accessibility (run from the terminal, which already has it): circle sits right above the Trash, 4 pt in from the Dock's right end.
  - Opened Calculator in the background: Dock grew, the circle moved right with it within a few seconds. Closed it: he moved back.
  - `Octopus --check`: a click on the circle is caught, a click beside it or elsewhere passes through.
  - Quit: sent the app a normal quit from macOS, it closed cleanly.
- Not checked by hand, needs Simon's mouse: the right-click menu itself, and a real click passing through to an app underneath. Changing the screen size or Dock size was also not tried (it runs the same re-place code as the Calculator test).
- No user files touched or read. No commits. Still on `main`, since there are no commits yet to branch from.
- Heads up for later milestones: with a local signature, macOS forgets permissions each time the app is rebuilt. The Mac has no signing identity yet.

## 2026-11-18 12:10. Part 1 is now Claude-driven
- Simon: the octopus is linked to his Claude. Hold a shortcut to summon, voice to text by default (typing too), say how to clean up, he goes and does it. The instruction says where files go.
- Plan rewritten: fixed sorting rules and the `Filed` folder are gone. New flow is summon, listen, Claude makes a plan, the app moves the files, undo. Six milestones.
- Claude is reached through the `claude` command (2.1.312, Simon's login). Claude plans with read-only tools; the app does the moving.
- Reuse from notch-pet: `HotKeyCenter.swift`, `MacDictation.swift`, `Brain/ClaudeCLI.swift`.
- Simon confirmed: he just does it, no confirm step and no plan shown first. Undo is the safety net.
- My calls, not yet confirmed: Control + Option + Space, delete means Trash, names and dates only at first.

## 2026-11-18 11:55. Moved, real Desktop, red circle
- Simon: the project lives with the work projects. Moved from `FUN/octopus` to `/Volumes/Satechi SSD/Work/Octopus`, row removed from `FUN/PROJECTS.md`.
- Simon: test on the real Desktop. The fake Desktop is dropped from the plan. M2 now does a no-move preview, then a real tidy, then undo.
- Simon: he draws the octopus pixel sprites. The placeholder is a plain red circle. M5 is the sprite swap; a short sprite sheet guide is in `PLAN.md`.

## 2026-11-18 11:40. Brief and Part 1 plan created
- Origin: inspired by Instagram reel @stephenz.mp4 (bin chicken that eats files from the Trash). No repo found.
- Folder set up with the three parts (`01-desk-cleaner`, `02-hub-buddy`, `03-office`), shared `art/sprites`, reel frames in `inspo/`.
- `PLAN.md` covers Part 1 only: five milestones, tidy rules, how it is built.
- Nothing built yet. Git repo started, no commits, no GitHub repo.
- Noted that `../FUN/notch-pet` already has quick tasks and an office of Claude sessions to borrow for Parts 2 and 3.
