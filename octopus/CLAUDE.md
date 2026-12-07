# Octopus

> This is now part of Micro Manager. Read `../CLAUDE.md` first. The desk cleaner here is linked into the one app as the `DeskPet` library, and the character is the shared placeholder, not the red circle. The rules below about files and Claude still hold.

Claude as a Japanese salaryman octopus office on the Mac. Each Claude session is an employee. Three parts, built smallest first.

Read `BRIEF.md` (what and why), then `PLAN.md` (Part 1 milestones), then `LOG.md` (what happened last). The project lives at `/Volumes/Satechi SSD/Work/Octopus` (Simon's call). It is its own project, not part of the FUN lab, so the lab's rules and `/fun-*` steps do not apply here.

## Layout

| Folder | What it is |
| --- | --- |
| `01-desk-cleaner/` | Part 1. Octopus linked to Simon's Claude. Press a shortcut, he appears on the Dock already listening, say or type how to clean up, he files the Desktop that way. Swift. |
| `02-hub-buddy/` | Part 2. The octopus does quick tasks (fix text, convert a file, answer a question). Not started. |
| `03-office/` | Part 3. Full office simulation, one octopus per Claude session. Not started. |
| `art/sprites/` | Sprite sheets shared by all three parts. |
| `inspo/` | Reference frames and notes. |
| `reference/` | Cloned repos to read, never edit. Not tracked in git. |

## Rules

- Never delete a user file. The app only moves files, "delete" means move to the Trash, and every move can be undone.
- Claude plans, the app moves. Claude is run through the `claude` command with read-only tools and hands back a list of moves. It never moves files itself.
- Where files go comes from Simon's instruction. If he names places, only those are used and the rest stays. If he only says "clean up", Claude chooses the folders itself (Simon's call, 18 Nov). Nothing goes to the Trash unless he asks. The app has no sorting rules of its own.
- Test on Simon's real `~/Desktop` (his call, 18 Nov). No fake Desktop. Because it is real: only move, log every move, and check undo works before anything else.
- Simon draws the octopus pixel sprites. Until his art is in `art/sprites/`, the character is a plain red circle. Do not draw a placeholder octopus.
- Never write to `~/.claude/settings.json` without Simon clicking a button for it (see the notch-pet incident in `../FUN/notch-pet/HANDOFF.md`).
- Pixel art stays crisp: whole-number scaling, nearest neighbour, no blur.
- Fun part first. No settings screens, no accounts.
- Plain words, short notes, no em dashes.
