# Octopus

**Created:** 2026-11-18 · **Status:** Part 1: M1 to M5 built and tested (summon, Claude plans, he walks each file to its folder, undo). Voice needs Simon's test. Sprites (M6) wait for Simon's art · Its own project (not part of the FUN lab)

## One-liner
Claude as a Japanese salaryman octopus office on the Mac. Every Claude session is an employee. It starts with one octopus: press a shortcut, he appears on the Dock already listening, you tell him how to clean up your Desktop, and he does it.

## The three parts

| Part | What it is | Folder | Status |
|------|------------|--------|--------|
| 1 | Desk cleaner: a pixel art octopus on the Dock, linked to Simon's Claude. Hold a shortcut, say or type how to clean up, he files the Desktop the way you said | `01-desk-cleaner/` | M1 to M5 built, see `PLAN.md` |
| 2 | Hub buddy: the same summon, for any quick task (fix text, convert a file, answer a question) | `02-hub-buddy/` | idea |
| 3 | The office: a full office simulation, one octopus at a desk per Claude session | `03-office/` | idea |

Each part should stand on its own and be fun on its own. The art in `art/sprites/` is shared.

## Source
- Link: https://www.instagram.com/reel/Df1moMxzH8s/
- Author / creator: @stephenz.mp4, "I made a bin chicken app that eats your files when you empty your trash" (17 Nov 2026)
- Open-source repo behind it: none found (he offers a tutorial in the caption; GitHub searched 18 Nov)
- Local copy: three frames in `inspo/reel-bin-chicken/`

## Breakdown
### What it does
A pixel art ibis stands on the Dock next to the Trash. When you empty the Trash it dips its head into the bin, throws the file icons into the air and eats them.

### How it works (the core mechanism, in plain words)
Read from the reel. His Xcode sidebar shows `Film.swift`, `Geometry.swift`, `Ibis.swift`, `main.swift`, `PoseSheet.swift`, `Show.swift`.
- A native Swift app with a see-through window that sits over the Dock.
- The bird is a sprite sheet (a grid of poses) played frame by frame.
- The flying files are drawn copies of the icons, not the real ones.
- A geometry file works out where the Dock and the Trash are on screen.

### The fun part (the one thing worth building)
A little character that lives on your Dock and visibly does a chore on your real files.

### What we replicate vs. skip
- Replicate: the see-through window, the sprite on the Dock, file icons flying through the air.
- Skip: the Trash trigger, the ibis.
- Twist: ours is Claude. You tell him what to do by voice and he really does it. He has eight arms so he grabs eight files at once, and he is a salaryman (tie, briefcase, bows, overtime).

## Already built that we can reuse
`../FUN/notch-pet` (paused) already has working pieces. Borrow from it, do not start again.
- For Part 1: the global shortcut (`HotKeyCenter.swift`), voice to text (`MacDictation.swift`), and running the `claude` command (`Brain/ClaudeCLI.swift`).
- Quick tasks through the `claude` command line: text fixes, file convert, chat, screen grab.
- "The office": Claude Code sessions shown as little workers, fed by hooks.

Lessons from it: permissions (Accessibility, Screen Recording) need Simon in person, and the app must never write `~/.claude/settings.json` without a real click.

## Stack
Native Swift 6 and AppKit, as a Swift package (`swift build`, `swift run`). Same as the reel and notch-pet. A web page cannot sit on the Dock or move files. Claude is reached through the `claude` command already on this Mac, with Simon's login.

## Success matrix (Part 1)
| # | Outcome | Tier | How we verify |
|---|---------|------|---------------|
| 1 | Press the shortcut and the character appears on the Dock (a red circle until Simon's sprites are in). Hidden the rest of the time | Must | Launch, screenshot |
| 2 | He appears already listening, with a small text box next to him. Talk and your words show in it, or type in it | Must | Feed in a recorded sentence, screenshot the text box. Simon checks live voice |
| 3 | Your sentence goes to Claude and a clear plan comes back: which file goes where | Must | Send three different instructions about the real Desktop, read the plans |
| 4 | He carries out the plan on the real Desktop. Files end up where you said. Nothing is truly deleted | Must | Compare the file list before and after against the plan |
| 5 | "Put it back" returns every file to where it was | Must | Do a tidy, undo, file list matches the start |
| 6 | You see it happen: he walks to each file, picks it up, carries it to its folder and drops it in, one at a time | Must | Capture frames, look at them |
| 7 | Salaryman moments with Simon's sprites: listens, thinks, bows, falls asleep | Should | Screenshot each state |
| 8 | He looks inside files (what a screenshot shows) to file them better | Nice | Later |

## Design direction
Small pixel art (about a 32 px grid, shown at 3x or 4x), few colours, hard edges. A salaryman octopus: white shirt, tie, briefcase, tired eyes. Japanese office humour: bows, お疲れ様です, asleep at the desk, overtime. Keep the charm of the reel, not its bird. Simon draws the octopus sprites himself. Until then the character is a plain red circle.

## Open questions / risks
- Where do tidied files go? Wherever the instruction says. No fixed rules.
- Needs an API key? No. It uses the `claude` command with Simon's login.
- Permissions: macOS will ask once each for Microphone, Speech Recognition, the Desktop folder (and the SSD), and talking to Finder. Simon has to click these himself.
- Speed: the first `claude` call after a restart can take around 40 seconds, later ones 5 to 8 (measured in notch-pet). He needs a good "thinking" state.
- Could eat a day: reading real icon positions when Desktop Stacks is on, a Dock on the side or set to hide, more than one screen. Part 1 targets one screen, Dock at the bottom, and falls back to icons flying in from the right edge.
