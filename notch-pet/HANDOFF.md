# Handoff — Notch Pet

Phase 2 (the personal assistant) landed on 2026-10-26 late evening: M7–M12 merged or in PR. Read LOG.md for the blow-by-blow; PLAN.md has the milestone table and the backlog.

## Where it stands
Status: paused, waiting on the permission steps only you can do (the claude login is done and proven) · Repo: https://github.com/Sumin-Studio/notch-pet (private; `upstream` = Louis-CFM/coucou, 79 Swift files / ~27k lines left of 244 / 55k) · Run locally:
```bash
cd NotchBuddy && xcodegen && xcodebuild -scheme NotchBuddy -configuration Debug -derivedDataPath ../.build/DerivedData build && open ../.build/DerivedData/Build/Products/Debug/NotchPet.app
```

## What it is now
Five pillars, all through the `claude` command line (your Claude Code login), API key as fallback:
1. **Text**: eight right-click Services actions (Fix spelling, Improve, Make shorter, Make friendlier, Draft a reply, Explain this error, Summarise, Translate) → result in the notch with Replace / Copy; also the hub's Text page and `notchpet://text/<action>?text=…`.
2. **Files**: drop on the notch (or Finder → Open With, or the hub's Files page) → Convert; saved beside the source.
3. **Chat**: island (⌃⌥Space) and hub, streamed, multi-turn (`--resume`), model alias in Settings.
4. **Screen**: ⌃⌥S grabs the front window into the chat; hub Screen page lists captures; `notchpet://screen`.
5. **The office**: Claude Code sessions as worker minis (hard-hat band; hand up when they need you, tool tapping while working, Z asleep, glint when done) in the island pills and the hub's Agents page; Allow / Deny inline; hooks install with a preview and an explicit Write it.
Chrome: Receipt Day frosted mono (frosted panel, IBM Plex Mono, paper cards, ink pills) on both the island and the hub. Avatar: placeholder (boss) with a 3D USDZ slot; Mochi kept as a reference renderer, off.

## Do these first
1. ~~Log in a `claude` CLI once~~ Done 2026-10-27 (Homebrew `claude` 2.1.310). Text actions, chat with resume, and chat about a dropped file were all run against the real model and passed. Note: the app must not pass `--bare`, which never reads the Keychain; that was the reason the login looked invisible.
2. **System Settings → Privacy & Security**: Accessibility for Notch Pet (Replace pastes), Screen Recording (⌃⌥S; without it the island shows "Allow Notch Pet in System Settings…"). Then click **Install** on the hub's Agents page and **Write it** after the preview to see your sessions in the office.

## The settings.json incident (read this)
At the first launch of the M10 build, `~/.claude/settings.json` gained Notch Pet's eight hook entries without an intentional click (most likely one of my automated screenshot clicks hit "Write it" while hub pages were switching). I restored your file from the app's own backup (`~/.claude/settings.json.bak-20261026-232100`) and kept the written version beside it as `~/.claude/settings.json.notchpet-written-20261026`. Since then `writeClaudeHooks` refuses and logs unless the Agents page button calls it with `confirmedByUser: true`; every write is logged to `~/Library/Logs/NotchBuddy/nb.log` with its caller.

## What's rough (tweak these next)
1. **Island overview**: the right-hand card is empty now that the integration pills are gone; it wants the office (worker minis) or the quick actions. `OverviewView` in IslandViewContent.swift.
2. **Services registry** shows only the first four entries until `pbs` re-reads the bundle; the built Info.plist has all eight. Log out/in, or `killall pbs` then reopen, if the new four don't appear.
3. **Worker props** are first-pass drawings (hand, Z, glint, tool). The boss doesn't "walk over" yet; the island only focuses the pill (upstream behaviour). `PlaceholderAvatar.drawBody` and `AgentsPage.swift`.
4. **Island settings card** (gear icon) still shows upstream's small settings (sound, auto-close, "Claude Code · API" pills). Rebuild or point it at the hub.
5. `#if APPSTORE` leftovers in a few untouched files; `BotEngine` still carries voice/dance code for the Mochi renderer.
6. The hub's "logged in" line is a heuristic (credentials file or Keychain item), not a real call.
7. Text → PDF conversion and the screen pillar's Claude turn were never exercised with a live model (screen needs your permission). The first `claude` call after launch is a cold start (~40 s once); later ones take 5–8 s.

## Decisions you might undo
- Services return nothing through the pasteboard; results always go to the island (works in every app).
- The chat microphone (`MacDictation`) was kept; Flow dictation was not.
- Apple Mail sending kept (choose card → Send by email); Resend dropped.
- Voice wake word, wardrobe, music, integrations, iPhone link, notetaker, stats: gone, not hidden. `git log` on `main` has each batch if you want one back.
- Internal support folder stays `Application Support/NotchBuddy`; bundle id `studio.sumin.notchpet`.

## Known bugs / unverified
- Row 9 (slim-bar look) and the frosted island on a real notch were never seen on a notched Mac.
- `scripts/test-localization.py` fails on strings that pre-date the strip (Notch Pet names missing from the catalog).

## Needs from Simon
- The two setup steps above, then a real run of each pillar.
- Your 3D avatar as USDZ with clips per docs/AVATAR.md (or tell me it's Ami from Avatar Studio and I'll add a WebView renderer).
- A name, if "Notch Pet" is a working title.
