# Notch Pet

**Slug:** `notch-pet` · **Origin:** inspired · **Created:** 2026-10-26 · **Mode:** auto · **Status:** building (phase 2)

## One-liner
Simon's small personal assistant for the small things, living in the Mac's notch: draft and clean up any text you select, convert files you drop on it, talk to your Claude, and ask what's on your screen. Built on Coucou's bones (island, agent monitoring, drop sequence) with Coucou's extras stripped out and our own Receipt Day chrome and avatar.

## Phase 2 (decided with Simon, 2026-10-26 evening)
Simon: "make it ours", full UI in our style, drop the notetaker, stats and the rest. Four pillars plus one kept:
1. **Text**: select anywhere → draft, clean up, shorten, retone, reply; result back in place.
2. **Files**: drag onto the notch or into the hub → convert, extract, resize; saved beside the original.
3. **Chat**: talk to Claude from the island (quick) and the hub (long), through the `claude` CLI (Claude Code login), API key as fallback.
4. **Screen**: ask about what's on screen (screenshot or front window), answered in context.
5. **Agents** (kept): Claude Code sessions as pills, Allow/Deny from the notch.
Island first, hub for depth. Everything else in Coucou goes.

## Source
- Link: https://www.instagram.com/p/DeUI2GjoNWA/ (video, 2026-10-10, ~9.5K likes)
- Author / creator: Louis Raillé (@louis_rlee on Instagram, Louis-CFM on GitHub)
- Open-source repo behind it: https://github.com/Louis-CFM/coucou — code MIT; the names "Coucou" and "Mochi", the Mochi character design, icon and the 28 sounds are reserved (see `reference/coucou/LICENSE-ASSETS.md`). 6.4k stars, Swift 6, actively pushed (last 2026-10-23).
- Site: https://louis-cfm.github.io/coucou/
- Local copy: `reference/coucou` (shallow clone, read-only)

## Breakdown
### What it does
You drag any file from Finder towards the top of the screen. The notch expands into a dark island and a soft squircle character slides out, tracks the file with its eyes and mouth, and when you let go it sucks the file in, chews, shrinks into a box while a progress bar fills, then pops back and offers two buttons: ask Claude about the file, or email it. Everything happens without leaving the app you were in.

### How it works (the core mechanism, in plain words)
- **The island is a borderless, non-activating `NSPanel`** placed at menu-bar level + 3, 720×560 pt centered on the notch, transparent, joins all Spaces. When idle it draws only a notch-shaped black rectangle and ignores mouse events. See `reference/coucou/NotchBuddy/Sources/App/IslandWindowController.swift` (`setupPanel`) and `IslandScreenGeometry.swift` for measuring the real notch from `safeAreaInsets.top` and the auxiliary top-left/right areas, with an 80×24 fallback bar on screens without a notch.
- **File drop is a plain `NSView` registered for `.fileURL`** sitting as a sibling under the SwiftUI hosting view with `hitTest` returning nil, so AppKit's `NSDraggingDestination` fires while SwiftUI keeps the mouse. `draggingEntered` expands the island and starts the character following the cursor; `performDragOperation` hands URLs to a handler. See `FileDropView.swift` (124 lines, the whole trick).
- **The character is drawn in code**, no images or Lottie: a SwiftUI `Canvas` inside `TimelineView(.animation)` calls an engine every frame. Eyes follow the mouse on a sphere, idle breathing, blinks, emotes. See `BotCanvasView.swift` and `CoucouKit/BotEngine.swift`.
- **The eat sequence is a deterministic timeline simulation**, 240 Hz steps with spring-driven position and mouth: zone-enter → follow → drop at t=1.95s → suck (0.3s) → mouth close → two chews with squash-and-stretch keyframes → shrink to a 62pt box → progress bar with a three-segment ease → check → grow back → choose buttons. All constants live in `UploadSequenceEngine.swift` (`USC`), which is a line-for-line port of an HTML prototype. The author built the motion in the browser first, then ported it to Swift.
- Sounds: short WAVs played at each beat (gulp, ticks every 10%, success).

### The fun part (the one thing worth building)
Dragging a file towards the top of the screen and having a living thing come out of the notch, watch the file, and eat it.

### What we build on vs. skip (decided with Simon, 2026-10-26)
- **Build on the open source, don't rebuild.** Fork Coucou's macOS app and extend it. Agent monitoring, approvals, the island, the drop sequence and the chat all stay and keep working. Simon uses Claude Code daily, so the monitoring is useful to him, not clutter.
- **Swappable avatar.** Mochi is reserved by the license and Simon wants his own character anyway. Introduce a renderer boundary: every place that draws Mochi goes through one `Avatar` protocol with a state machine (idle, sleeping, following, mouthOpen, gulp, chew, happy, working, alert, dizzy, listening). Ship a **placeholder** avatar now (code-drawn, deliberately different from Mochi). Simon will deliver a **3D avatar** from another tool at the end; the boundary must accept a 3D model (USDZ or glTF via SceneKit/RealityKit in SwiftUI) with the same states, so swapping is a one-module job.
- **New feature 1, quick file actions.** After the gulp, the card offers more than email: **Convert** (image → PNG/JPG/WebP/HEIC, resize, PDF → text, video → GIF or MP4, audio → MP3) with the result dropped next to the original or copied to the clipboard, plus the existing Ask Claude and Email.
- **New feature 2, text actions from the right-click menu.** Select text in any app, right-click → Services → "Fix spelling", "Improve", "Make shorter", "Make friendlier". The avatar wakes in the notch, chews on the text, and the result replaces the selection (or shows in the island with Copy / Replace). Powered by the `claude` CLI already on this Mac, with the existing ClaudeService (API key) as the alternative.
- **Skip for now:** Windows/Linux, iPhone/Android, the Flow dictation and notetaker (keep compiled, don't touch), portfolio, integrations beyond what already exists, App Store build.
- **Rename:** the fork gets its own name ("Notch Pet" working title), icon placeholder and bundle identifier so it can live next to a real Coucou install. Mochi's sounds are replaced with placeholders or silence until Simon supplies his own. Attribution to Louis Raillé stays in README and About.

## Stack
**Coucou's own stack, as forked: Swift 6, SwiftUI + AppKit, XcodeGen project (`NotchBuddy/project.yml`), Xcode 27.1.** We inherit the build (`xcodegen && xcodebuild`), the FluidAudio dependency and the hook server. New code follows Coucou's CLAUDE.md rules (no new third-party deps unless unavoidable, no telemetry, Keychain for secrets). 3D avatar path: SceneKit (`SCNView` in an `NSViewRepresentable`) loading USDZ, since it ships with macOS and needs no dependency. File conversion uses system frameworks only: ImageIO, PDFKit, AVFoundation, Vision for OCR.

## Success matrix (phase 2; phase 1 rows 1–9 are in LOG.md)
| # | Outcome | Tier | How we verify |
|---|---------|------|---------------|
| P1 | Stripped: no Flow/dictation, notetaker, stats, dictionary, snippets, styles, portfolio, crypto, music, Spotify, WhatsApp, iPhone link, integrations wall, voice wake, recap, wardrobe, demo, self-updater; the app builds and the island, agents, drop, Convert, text actions, chat and capture still work | Must | hub sidebar shows only Chat · Files · Text · Screen · Agents · Avatar · Settings; `Sources/App` file count drops; smoke each kept flow via the open-file / URL entry points |
| P2 | Chat through the `claude` CLI with streaming and multi-turn (`--resume`), from the island prompt and the hub; API fallback when a key exists | Must | type a question in the island, see tokens stream; a second message continues the same session; stub CLI test for the plumbing, real model once logged in |
| P3 | Hub rebuilt in Receipt Day style: sidebar with the seven pages, a drop zone that accepts files for Convert, chat with history, text actions and screen pages | Must | screenshots of each page; drop a fixture into the hub and convert it |
| P4 | Screen questions: a shortcut captures the screen (or the front window) and opens a question card; the answer references what was on screen | Must | capture a TextEdit window with known text, ask "what does this say", answer quotes it (stub returns the image path to prove attachment; real model once logged in) |
| P5 | Island quick chat: open with a shortcut, ask, read the answer, Escape closes | Should | shortcut opens the prompt view; answer streams; Escape collapses |
| P6 | All kept flows styled with NotchTheme (no leftover dark Coucou cards) in both island and hub | Should | screenshots; grep for untokenised hex in kept views |
| P7 | Screen Recording and Accessibility permissions requested with a clear card the first time | Nice | first capture shows the system prompt and a card explaining why |

## Design direction
Keep Coucou's black island; it has to disappear into the notch. The **placeholder avatar** is a stand-in and must look like one: a simple, friendly geometric form (a rounded capsule or a soft hexagon in a single accent color) with two eyes and a mouth, clearly not a white squircle. Spend the design effort on **motion states**, not on the drawing, because the motion is what carries over to the 3D avatar: squash-and-stretch on the gulp, a satisfied settle, a fidget when a file hovers, a lean-in when listening to selected text. Every new UI (Convert card, text-result card) follows Coucou's existing card style exactly, per its CLAUDE.md.

## Open questions / risks
- **Credentials: none required.** Text actions use the `claude` CLI on this Mac. The Anthropic API key path already exists in Coucou and stays optional.
- **This Mac may have no notch.** Display reports 1920×1080 built-in. Coucou falls back to a slim top bar, so development works here; the real notch look is verified on Simon's MacBook later.
- **Size of the fork.** 244 Swift files, Swift 6 strict concurrency, FluidAudio package (≈650 MB model is downloaded only on demand, not at build). First build may take several minutes; signing uses the local team automatically or ad-hoc.
- **Bundle identifier.** Coucou's CLAUDE.md says keep `fr.louisraille.NotchBuddy`; we deliberately change it so Simon can run both apps. Keychain items and the Claude Code hook config move with it; the hook install path must be checked.
- **Services menu.** Needs `NSServices` in Info.plist (via project.yml) and `NSApp.servicesProvider`; macOS caches Services, so `/System/Library/CoreServices/pbs -update` and a relaunch are part of the test.
- **Replacing selected text** in arbitrary apps goes through the Services pasteboard return value, which works for most text fields; where it fails, the island shows Copy.
- **3D avatar handoff.** Unknown format from Simon's tool. SceneKit reads USDZ, DAE, OBJ; glTF needs a converter (Reality Converter) or a small loader. Document the expected format and the state → animation-clip naming in `docs/AVATAR.md` so Simon's tool exports to match.
- **Time sinks:** Swift 6 concurrency errors when threading the avatar protocol through `@MainActor` state; Services debugging. Mitigation: avatar first (it touches the most code), Services last.
