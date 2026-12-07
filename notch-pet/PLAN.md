# Plan — Notch Pet

Written by auto mode from BRIEF.md. One milestone = one branch = one PR into `main` of Sumin-Studio/notch-pet. `upstream` remote points at Louis-CFM/coucou.

## Milestones
| # | Milestone | Matrix rows | Done when | Branch |
|---|-----------|-------------|-----------|--------|
| M1 | Fork builds, runs, renamed | 1, 8 (partial) | `xcodegen && xcodebuild` passes; app launches as "Notch Pet" with its own bundle id next to a real Coucou; drop a file, the gulp plays; attribution in README | `m1-fork-runs` |
| M2 | Avatar boundary | 2 | `Avatar` protocol + `AvatarState`; every Mochi draw site routed through `AvatarHost`; Mochi engine wrapped as `LegacyMochiAvatar` (dev only, off by default); `docs/AVATAR.md` written; grep shows no stray `BotEngine` draw calls | `m2-avatar-boundary` |
| M3 | Placeholder avatar + 3D stub | 3, 7 | PlaceholderAvatar renders all states in design.md; SceneAvatar renders a USDZ or fallback sphere reacting to the same states; Settings → Avatar page to pick | `m3-placeholder-avatar` |
| M4 | Convert on drop | 4 | Choose card gains Convert; PNG/JPG/WebP/HEIC, PDF→text (PDFKit, Vision OCR fallback), MOV→GIF/MP4, audio→M4A; output saved beside source; fixtures tested | `m4-convert` |
| M5 | Text actions from right-click | 5, 6 | Services menu shows Fix spelling / Improve / Shorter / Friendlier in TextEdit; avatar goes `listening`; result card with Replace / Copy; runs through `claude -p`; API-key path optional | `m5-text-services` |
| M6 | Redesign + polish + scrub | 8, 9 | Full-flow walkthrough screenshots; motion tuned per design.md; Mochi sounds replaced; no Coucou/Mochi user-facing strings except attribution; slim-bar mode screenshot | `m6-polish` |

## Architecture sketch
- `NotchBuddy/Sources/CoucouKit/Avatar/` (new): `Avatar.swift` (protocol: `func step(dt:, input:)`, `func draw(in:, size:)` or a SwiftUI `body`), `AvatarState.swift` (enum + `AvatarInput` struct: look point, mouthOpen 0–1, morph 0–1, tint, emote), `AvatarRegistry.swift` (available renderers, selection in UserDefaults).
- `NotchBuddy/Sources/App/Avatar/`: `AvatarHost.swift` (SwiftUI view, replaces direct `BotCanvasView` usage), `PlaceholderAvatar.swift`, `SceneAvatar.swift` (SCNView in NSViewRepresentable, maps states to animation clip names), `LegacyMochiAvatar.swift` (wraps BotEngine).
- `AppState` → `AvatarInput` mapping lives in one adapter (`AvatarDirector.swift`) that listens to the existing notifications (.triggerEmote, .botGulp, .botMorphTo) and session state so renderers never touch AppState.
- `NotchBuddy/Sources/App/Convert/`: `FileConverter.swift` (ImageIO, PDFKit, Vision, AVFoundation), `ConvertCardView.swift`; hooks into the existing `.choose` view.
- `NotchBuddy/Sources/App/TextActions/`: `TextServicesProvider.swift` (NSServices entry points), `TextActionRunner.swift` (`claude -p` via Process, ClaudeService fallback), `TextResultCardView.swift`; new `IslandView.textResult` case.
- Branding: `project.yml` (PRODUCT_NAME, bundle id `studio.sumin.notchpet`), app display strings, sounds folder.

## Test strategy
- Smoke: build via xcodebuild, launch the .app from DerivedData, screenshot the top of the screen with the computer-use tools.
- Matrix checks: drag a fixture file from Finder onto the island (computer-use drag); Services in TextEdit (computer-use); conversion outputs checked with `file` and `sips`/`pdftotext`-style verification in shell.
- Unit tests: `FileConverter` format mapping and `TextActionRunner` prompt assembly only.
- Fixtures: `fixtures/sample.png`, `fixtures/sample.pdf`, `fixtures/sample.mov`, `fixtures/sample.m4a` generated with system tools.

## Out of scope
Windows/Linux, iPhone/Android targets (left compiling, untouched), App Store build, dictation/notetaker changes, new integrations, login item, notarisation.


# Phase 2 — the personal assistant (from 2026-10-26 evening)

| # | Milestone | Matrix rows | Done when | Branch |
|---|-----------|-------------|-----------|--------|
| M7 | Receipt Day chrome for the island | P6 | frosted panel, Plex Mono, paper cards; PR #7 | `m7-frosted-chrome` |
| M8 | CLI brain | P2, P4 (plumbing) | `ClaudeCLI` streams `stream-json`, `--resume` sessions, `--bare`; chat and text actions use it; `notchpet://chat`, `notchpet://screen`; ⌃⌥S grabs the front window into the chat | `m8-cli-brain` |
| M9 | Strip | P1 | Flow/dictation, notetaker, stats, dictionary, snippets, styles, portfolio, crypto, music, Spotify, WhatsApp, iPhone link, integrations wall, voice wake, recap, wardrobe, demo, updater gone; builds; kept flows smoke-tested | `m9-strip` |
| M10 | Hub rebuilt | P3 | Receipt Day hub: Chat · Files (drop zone) · Text · Screen · Agents · Avatar · Settings | `m10-hub` |
| M11 | Screen questions, first wave of small tasks | P4, P5, P7 | answer references the capture; Draft a reply, Explain this error, Summarise this page, Translate as text actions; permission cards | `m11-assistant` |
| M12 | The office: boss and workers | — | per-session worker minis with their own states (typing, hand up, asleep), the boss walks over on approval; Agents page as the office | `m12-office` |
| M13 | Polish, review, handoff | all | screenshots on the real display, fresh-clone build, HANDOFF | `m13-polish` |

## Backlog (Simon's "what else", 2026-10-26)
Quick extract from screenshots (receipt/table/card → text, CSV, calendar event) · clipboard history with a brain · rename and tidy dropped files by content · meeting prep before calendar events · session receipts (per-worker end-of-day receipt in the Receipt Day style) · timers and reminders in plain language · Mail compose from a drafted reply (Apple Mail bridge exists).
