# Plan: Micro Manager

A desk pet and a notch pet in one Mac app, with one character, who also manages you. Written 7 Dec 2026.

Two parts are the user's and can run alongside everything else: the UI design (step 6) and the 3D squid (step 5).

## Steps

| # | Step | Status |
| --- | --- | --- |
| 1 | **One app.** Both apps merged into one, built on the notch-pet code, with one character, one shortcut list and one permissions screen. | Done, see below |
| 2 | **One placeholder, every state.** The same placeholder in the notch and on the desk, with the manager states added: watching, suspicious, scolding, marching over, closing, carrying. This list becomes the animation list for the squid. | Done, see below |
| 3 | **Manager v1, rules only.** Watching, focus session, block list, the telling-off ladder, and closing tabs with reopen. All in placeholder UI. | Built and checked in practice. Not yet tried on a real browser, see below |
| 4 | **Manager v2.** Claude judging grey areas, his voice, the report card, tidying unasked. | Built and checked in practice. Not yet tried with a logged-in Claude, see below |
| 5 | **The 3D squid.** Before anything is rigged, make a throwaway rigged blob in Blender and prove the export into the app. Then write an export spec that is proven to work. `notch-pet/docs/AVATAR.md` asks for one USDZ with a named clip per state, and Blender may not export that as it stands. | Not started |
| 6 | **The UI.** When the design is ready, write a design.md from it and restyle from that. | Waiting on the design |
| 7 | **Make it shippable.** Name, icon and sounds, first-run permissions flow, signing. Almost certainly a direct download, not the Mac App Store, because it controls other apps. | Not started |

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
- `notch-pet/docs/AVATAR.md` has the animation list for the squid: 15 looping clips and 8 one-shots, with the exact names and what plays when one is missing.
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

## Left over from steps 1 to 4

- **Facing left and right in 3D.** `walk`, `carry` and `march` need it. The placeholder only moves its eyes. Decide in step 5 whether the model turns or is mirrored.
- **The 3D stand-in in the notch is cut off.** With "3D model" picked on the Avatar page and no model loaded, the stand-in ball sits half above the screen in the notch, so his mood shows as colour only. On the desk it is fine. The placeholder is fine in both. Fix with the framing work in step 5.
- **The scroll check is rough.** It knows a wheel moved in the last few seconds while a web page was in front, nothing more. It cannot tell a feed from a long document except by the pauses.
- **Claude only gets a name, a title and an address.** He cannot judge what is on the page. Without Accessibility there is no title either, so for an app Claude has only its name to go on.
- **He does not speak.** His voice is words in a bubble. Sound is step 7.
- **Only today's report card is shown.** Fourteen days are kept, but there is no week view.
- **The unasked tidy has one fixed instruction**: sort the loose files into folders by kind and leave existing folders alone. It is not something you can word yourself yet.
- **Firefox.** The plan said he could press ⌘W for you there. Not built: a key press cannot check which tab it lands on. He only tells you off in Firefox.
- **What he closed is forgotten when the app quits**, and a running session does not survive a relaunch.
- **A tidy comes first.** If he is tidying or listening when it is time to walk over, he does not come. The notch, the bubble and the close still happen.
- **The bubble is one more window.** It floats above the island so an open island cannot hide it. Step 6 should decide whether his words belong in the island instead.
- **Style is in three files, not one.** `NotchTheme.swift` (tokens), `HubStyle.swift` (hub parts), `DeskStyle.swift` (desk, filled from `NotchTheme`). The notch island from the fork still has styles written into its views. Step 6 has to pull those out.
- **Two ways of calling Claude.** The desk uses `OctopusKit/Brain`, the rest uses the app's `ClaudeCLI`. Same for dictation: two versions.
- **Two ways onto the desktop.** ⌃⌥D (from the fork) sends the notch character to wander the desktop. The desk pet is separate. Step 3 used the desk pet's stage for marching over. The ⌃⌥D one is still there and can go.
- **"claude: logged in" in the hub** only checks that a login was saved once. It can say logged in when the `claude` command is not.
- **Not signed.** macOS forgets permissions on every rebuild until there is a signing identity.
- **Old files from the fork.** `notch-pet/scripts/dev-install.sh` and `test-shortcuts.sh` do not work as they are. Several files in `notch-pet/docs/` describe the phone and relay parts that are gone.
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

- The 3D squid replaces both the pixel octopus and the amber capsule.
- He only closes tabs during a focus session the user started. Outside one he only nags.
- What he observes stays on the Mac. Only a grey-area app name, title and URL go to Claude, through the user's own login.
- The squid has to read at about 30 points tall in the notch, so a simple silhouette and big eyes.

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
