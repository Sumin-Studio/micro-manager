# Log — Notch Pet

Newest entry at the top. Every iteration, test run, and decision.

## 2026-10-27 09:00 — First real-model run; `--bare` was hiding the login
- Simon logged in (`claude` 2.1.310 via Homebrew, Keychain item "Claude Code-credentials", max plan). The app still saw "Not logged in": `--bare` never reads the Keychain (auth is strictly `ANTHROPIC_API_KEY` under bare), so the only auth the app has was invisible. `ClaudeCLI.Options.bare` now defaults to false; the app's own calls stay out of the office because `nb-hook` exits early on `NOTCHPET_INTERNAL`.
- Real runs on the island (screenshots via app_screenshot): Fix spelling → "The quick brown fox jumps over the lazy dog, definitely." (first run ~40 s, a cold start; the next one under 8 s); Make shorter 183 → 94 chars; chat two turns with `--resume` ("it" resolved to the notch); hub mirrors the island conversation.
- Bug: a file attached to an existing conversation never reached Claude (context was injected only when `cliSession == nil`), so the drop → Ask flow answered "I don't see a file". Now the context goes in once per attachment (`cliSentContext`). Re-run: Claude read fixtures/sample.txt and quoted its first line.
- Polish: the choose card's "Ask a question about it" overflowed its 168 pt pill in Plex Mono; now "Ask about it" at 112 pt, the other two pills shifted left.
- Still on Simon: Screen Recording (⌃⌥S showed the right "Allow Notch Pet…" message), Accessibility (Replace), Install → Write it on Agents.
- Timing from the shell: `claude -p --model sonnet` answers in ~6 s including startup; haiku ~5 s. Text actions stay on sonnet for quality; could drop to haiku if speed matters more.

## 2026-10-26 23:40 — M12 office, M13 handoff; phase 2 paused on Simon's setup
- Worker minis: hard-hat band, hand up / tool tapping / Z / glint by state. Seen in the island pill and the hub's office card (`.claude/screens/m12-*.jpg`).
- Fresh clone of m12-office: clean build BUILD SUCCEEDED, 79 Swift files.
- README and HANDOFF rewritten for phase 2. PRs #8 (M7–M9), #9 (M10–M11), #10 (M12–M13) merged.
- Paused: real-model runs need `claude /login`; Replace needs Accessibility; ⌃⌥S needs Screen Recording; the office needs the hooks written by Simon's own click.

## 2026-10-26 23:30 — M10 hub rebuilt, M11 first-wave actions; a settings write that should not have happened
- Hub rebuilt from scratch in `Sources/App/Hub/` (Receipt Day style): Chat (shared conversation with the island, model menu, attach, drop), Files (drop zone, FileConverter, history), Text (eight actions, translate language, Services hint), Screen (⌃⌥S button, last captures, Screen Recording status), Agents (the office: one worker card per session, approvals inline, hook install with preview + explicit Write it), Avatar, Settings (General: launch at login, Dock, sounds; Claude: CLI status, model, API key fallback; Shortcuts). Old SettingsView (1,583 lines), FlowHub, FlowHubMochis deleted.
- Island: the "VS Code" workspace pill is now "Claude Code" (amber) with an Install hooks button; AI-provider and Mail pills removed from the catalog. No more "Open Visual Studio Code".
- M11: Draft a reply, Explain this error, Summarise, Translate added to `TextAction` and the Services menu (eight entries in the built Info.plist; `pbs` still lists four until it re-reads the bundle, see HANDOFF).
- Real screenshots taken (display back): every hub page and the frosted island with a conversion. `.claude/screens/m10-*.jpg`.
- Incident: at the first launch of this build, `~/.claude/settings.json` gained the eight nb-hook entries (backup `settings.json.bak-20261026-232100` was written by the app's own backup step). The only code path that writes it is the Agents page's "Write it" button; the most likely cause is one of my automated screenshot clicks landing on it while pages were switching. Restored the backup; kept the written file as `settings.json.notchpet-written-20261026`. Added a guard: `writeClaudeHooks(confirmedByUser:caller:)` refuses and logs unless called from the button, and logs every write.
- Stub `claude` path removed from UserDefaults; Settings now shows the real CLI state.

## 2026-10-26 20:00 — M7: Receipt Day frosted mono chrome (decided with Simon)
- Simon: "custom" meant the chrome too, not only the avatar and features. He chose Receipt Day's frosted mono look (FUN/receipt-day/design.md, his taskreceipts) over the AMI design system; the avatar question is parked ("don't worry about this").
- `Sources/App/Theme/NotchTheme.swift`: tokens (ink, muted, faint, pill, paper, rule, glass wash, thermal-red accent, paper-friendly ok/warn/info), `Font.plex(size:weight:)`, `FrostedBackdrop` (NSVisualEffectView, behind-window) and `FrostedPanel` (vibrancy + paper-white wash + top highlight + half-point rim + soft shadow).
- IBM Plex Mono Regular/Medium/SemiBold (OFL) bundled under `Resources/Fonts`, `ATSApplicationFontsPath: Fonts`.
- Mechanical remap over 19 island view files: hex literals → tokens (text → ink, greys → muted, dark surfaces → paper, reds → accent, greens/blues/ambers → paper-friendly), `Color.white.opacity(0.0x)` → faint fills, `.foregroundColor(.white)` → ink, every `.system(size:` → `.plex(size:`. ~750 changed lines.
- IslandRootView: frosted panel when expanded, black notch when compact/hidden. CardBackground: paper, 10pt radius, hairline rule, contact shadow, 10% washes. Buttons: ink pill / faint pill, 7pt radius. UploadCanvasView: no black background, paper card, muted green wash, paper text on the ink button.
- Hub window untouched (still upstream's dark look): follow-up.
- Build: BUILD SUCCEEDED. NOT visually verified: the display is off/locked, every capture path (app screenshots, screencapture by window id) fails. PR opened and left unmerged for Simon's eyes.

## 2026-10-26 19:10 — M6: review fixes, clean build, motion
- Fresh-eyes review over M3–M5 (30 findings, 15 real) fixed: SceneKit gestures now move to absolute poses (no drift), listening lean returns, dizzy spin no longer fought by the per-frame look, squash returns to the morph scale, animation players rebuilt with attributes set up front, empty model falls back to the sphere; PDF from text rendered flipped correctly with per-page state; GIF frame tolerance both ways (screen recordings); inbox-only files convert into Downloads; Convert card no longer re-enables pills when the inbox copy lands mid-conversion; CLI runner sends the prompt on stdin (no ARG_MAX), drains stdout and stderr together, takes the exit status from the termination handler, keeps the right process handle; the generated hook script ignores Notch Pet's own runs (`NOTCHPET_INTERNAL`); services handlers take optional userData and the port name matches the bundle name; Replace reports when it could only copy (no Accessibility, no field); ↩ on the result card gets focus; `notchpet://` at cold launch waits for the island.
- Verified without the screen: stub `claude` received the prompt on stdin (312 bytes), `NOTCHPET_INTERNAL=1`, args `-p --output-format text --model sonnet`; fresh clone of m6-polish builds from clean (`BUILD SUCCEEDED`).
- Not verified visually (screen locked for the rest of the run): island after the brand scrub, placeholder hops, slim-bar mode (row 9), Convert's PDF-from-text output.

## 2026-10-26 18:30 — M6 in progress: brand scrub done, redesign notes
- Brand scrub: 1,066 string-catalog values across 14 languages (Coucou → Notch Pet, Mochi → Notch Pet), 36 user-facing Swift literals in 13 files (voice wake word "OK Coucou", hook detection, generated-file markers, bundle ids and URLs deliberately untouched), 29 placeholder WAV sounds synthesised (tones, one shape per name), placeholder app icon (10 sizes) and template menu bar icon rendered from the avatar shape. Hub window title and sidebar now "Notch Pet". Claude chat system prompt now "You are Notch Pet".
- Redesign notes (from the M1–M5 screenshots; the screen is locked right now so no fresh walk-through yet):
  - keep: the island, the drop timeline, the three-button choose card, the Convert pills, the text result card's original/result stacking.
  - change: the placeholder's follow phase should open the mouth as the file nears (it only opens on drag-over at 0.2); hops are subtle, raise `hop()` amounts; the 3D sphere is large for the slot (camera moved to z 3.8, re-check).
  - cut: nothing. The fun part (a creature at the top of the screen eating the file) reads within five seconds.
- README rewritten with screenshots under docs/media/.
- Fresh-clone build of m6-polish running in the background; reviewer over M3–M5 running.

## 2026-10-26 17:55 — M5: right-click text actions (pipeline proven with a stub model); run stopped by usage limit
- `Sources/App/TextActions/`: `TextAction` (Fix spelling / Improve / Make shorter / Make friendlier, with prompts), `TextActionRunner` (claude CLI first, found in ~/.claude/local, Homebrew, npm, nvm, and the Claude desktop app's native `claude.app` CLI; Anthropic API key as fallback), `TextServicesProvider` (NSServices handlers + `TextActionCenter` driving the island and the avatar), `TextResultCardView` (new `IslandView.textResult`, height 176). Also `notchpet://text/<action>?text=…&source=<bundle id>` URL scheme.
- Services registered: `pbs -dump_pboard` lists all four "Notch Pet: …" entries; "Notch Pet: Fix spelling" appeared in TextEdit's Services menu with text selected. The desktop-control tool refuses to press Services items (they pass the selection to another app), so the end-to-end test went through the URL scheme with a stub `claude` script (`claudePath` default, now removed): island opened, avatar listened, result card showed the corrected sentence, Copy/Replace rendered. Screenshot `.claude/screens/m5-text-result.jpg`.
- NOT verified with a real model: the only native `claude` on this Mac (inside the Claude desktop app) says "Not logged in"; the desktop app authenticates its CLI with a per-process token. Simon: `npm i -g @anthropic-ai/claude-code && claude /login` once, or add an Anthropic key in Settings → Chat.
- NOT verified: Replace (needs Accessibility permission for Notch Pet, it reuses Flow's ⌘V paste). The other three services may need enabling once in System Settings → Keyboard → Services.
- Matrix: row 5 partial (Services visible, card and runner proven with a stub, Replace untested), row 6 partial (CLI path coded, login missing).
- Auto run paused here: usage limit reached. M6 (redesign/polish/brand scrub, rows 8–9) not started.

## 2026-10-26 17:20 — M4 done: Convert on drop
- `Sources/App/Convert/FileConverter.swift`: targets per file kind (image → PNG/JPG/HEIC/TIFF/Half size; PDF → Text/Markdown/PNG page 1 with Vision OCR fallback for scans; video → MP4/GIF/Audio only/Poster frame; audio → M4A; text → PDF). System frameworks only. Output beside the source, never overwriting (`name-2.ext`). WebP dropped: ImageIO on this Mac has no WebP encoder (checked at runtime, re-enabled automatically if present).
- `ConvertCardView` (new `IslandView.convert`, height 160): pills of targets, working state (avatar `.working`, morph to box), result row with Reveal in Finder / Copy / Open / Another, green wash + happy emote on success, annoyed on error.
- Choose card gets a third button, Convert, both in the canvas-drawn card (UploadCanvasView) and the fallback ChooseView. `DroppedFile.sourceURL` keeps the original path (the inbox copy stays `url`).
- MOV fixture generated with AVFoundation (`fixtures/sample.mov`).
- Tests (UI, from a scratch copy of fixtures/): PDF → sample.txt (content verified), PNG → sample.jpg (64×64 JPEG), MOV → sample.gif (320×240 GIF 87a) and sample.mp4 (ISO MP4). Screenshots `.claude/screens/m4-convert-*.jpg`.
- Matrix: row 4 PASS.

## 2026-10-26 16:45 — M3 done: placeholder states, 3D renderer, Settings → Avatar
- `SceneAvatar` is real: SceneKit view (clear background) with camera and lights, loads a USDZ from Settings (`avatarModelPath`) or `Resources/avatar.usdz`, normalises it to one unit, finds `eyeL`/`eyeR`, plays clips named after states with cross-fades, one-shots for gestures; fallback lit sphere with eyes and state tints when no model. Native view overlaid by `AvatarHost`; plain canvases (hub scene, share image, drop sequence) get a tinted disc.
- Settings → Avatar page (hub sidebar + Settings window section): radio picker (Mochi reference / Placeholder / 3D model), USDZ chooser, eight-state preview strip, gesture buttons that fire on the island avatar.
- Hub troupe rebuilds walkers on an avatar switch; `AvatarRendererBase.init` made main-actor so subclasses can build in init.
- Tests: Avatar page shows idle/working/thinking/approval/finished/error/dizzy/sleeping as distinct amber/blue/violet/red/green faces (`.claude/screens/m3-placeholder-states.jpg`); switching to 3D live → spheres in the strip (`m3-scene-settings.jpg`) and the lit sphere in the island home view (`m3-scene-island.jpg`); drop with 3D → choose card shows the disc still.
- Matrix: row 3 PASS (placeholder clearly not Mochi, states reachable and screenshotted), row 7 PASS (3D sphere renders in island and reacts to state).
- Review: no subagent review for M3 (mostly new, isolated files); a full review runs at M6 over M3–M5.
- Default avatar kind reset to `placeholder` for shipping.

## 2026-10-26 16:20 — M2 review fixes
- Fresh-eyes review found 7 real issues; all fixed: mouth spring unstable at dt 0.05 (now semi-implicit integration), desktop companion paused with the island and lost dance/outfit rules (external renderer now has its own rules), greeting gate left the FSM in `.coucou` on an interactive view (new `greetSkipped()` input → `.home`), hops invisible (hop is now a displacement × R), yawn overwritten by the host every frame (separate emote mouth), chew dead code (vertical jaw pulse), avatar switch not reaching the desktop companion (controller observes the registry and re-hosts).
- Also: mini pill colour re-applied on avatar switch, still share image follows avatar switch, hover mouth slot scaled by morph, `makeNativeView` documented as idempotent.
- Re-tested with `open -a NotchPet fixtures/sample.pdf` → choose card with the placeholder, no NaN garbage.

## 2026-10-26 16:05 — M2: avatar boundary in place
- New `Sources/App/Avatar/`: `AvatarRenderer` protocol + `AvatarRegistry` (UserDefaults `avatarKind`, default `placeholder`), `LegacyMochiAvatar` (BotEngine wrapper, dedupes the island/desktop draw sequence), `PlaceholderAvatar` (first version: amber capsule, visor, eyes, state tints, gulp/chew springs), `SceneAvatar` (stub disc until M3), `AvatarHost` / `MiniAvatarHost` / `IdleAvatarView` (replace BotCanvasView, MiniBotCanvasView, FlowMochiView's engine, the recap image's engine).
- Rerouted: IslandRootView (2), drag ghost, 4 mini pill sites, DesktopMochi (controller owns an AvatarRenderer), FlowHubMochis troupe, WeeklyRecapView, UploadCanvasView (non-Mochi avatars draw themselves via drawStill), greeting (non-Mochi avatars greet with a gesture; `.greetComplete` posted after 1.6 s), wardrobe (3 entry points gated by `supportsOutfits`).
- Grep: no `BotEngine` use left in Sources/App outside Avatar/ except comments; wardrobe outfit icons remain in IslandViewContent but the view is unreachable for non-Mochi avatars.
- Test: relaunch, `open -a NotchPet fixtures/sample.png` → amber placeholder in box form on the choose card. Screenshot `.claude/screens/m2-placeholder-choose.jpg`.
- docs/AVATAR.md written: states, emotes, gestures, inputs, stills, and the USDZ delivery spec for Simon's 3D avatar.
- Matrix: row 2 PASS, row 3 partial (placeholder exists, states to be finished and screenshotted in M3).

## 2026-10-26 15:40 — M1 done: fork builds, runs, renamed
- Renamed: bundle id `studio.sumin.notchpet`, product `NotchPet`, display name "Notch Pet", version 0.1.0; Keychain service string follows. Internal support dir stays `Application Support/NotchBuddy` because the hook installer matches on that name (decision Simon may undo).
- Upstream self-updater disabled (`MacUpdater.shared.start()` commented out): it would fetch Coucou's GitHub releases.
- New: `application(_:open:)` in AppDelegate + `CFBundleDocumentTypes` so `open -a NotchPet <file>` (or Finder → Open With) runs the full drop sequence. This is the automated test path; a real mouse drag needs full-screen desktop control, which I did not take over in this unattended run.
- Test: `open -a NotchPet fixtures/sample.png` → island expanded, gulp, progress, choose card "sample.png is ready / Ask a question about it / Send by email". Screenshot `.claude/screens/m1-choose-card.jpg`.
- Matrix: row 1 PASS (via open-file path; real drag to be confirmed by Simon or in final verification), row 8 partial (name/bundle only; strings, sounds, Mochi still upstream).
- Build: `xcodegen && xcodebuild -scheme NotchBuddy -configuration Debug -derivedDataPath .build/DerivedData build` → BUILD SUCCEEDED.

## 2026-10-26 15:05 — Baseline build passes
- `brew install xcodegen`, then `xcodegen && xcodebuild -scheme NotchBuddy -configuration Debug` with ad-hoc signing: BUILD SUCCEEDED, 0 errors, product `Coucou.app` in `.build/DerivedData/Build/Products/Debug/`
- Fixtures created in `fixtures/` (png, jpg, heic, pdf, m4a); no ffmpeg on this Mac, MOV fixture to be generated with AVFoundation in M4
- design.md and PLAN.md written; repo at github.com/Sumin-Studio/notch-pet (private), `upstream` = Louis-CFM/coucou

## 2026-10-26 15:25 — Scope expanded with Simon; auto mode starts
- Decision: fork and extend Coucou instead of rebuilding
- Avatar becomes a swappable module; placeholder now, Simon's 3D avatar later
- New features: Convert on drop; system-wide right-click text actions (fix spelling / improve) via `claude` CLI
- Mode: auto

## 2026-10-26 15:10 — Brief created from Instagram post
- Origin: https://www.instagram.com/p/DeUI2GjoNWA/ by Louis Raillé
- Repo found: Louis-CFM/coucou (MIT code, reserved name/character/sounds), cloned to `reference/coucou`
- Mechanism read: IslandWindowController (NSPanel above menu bar), FileDropView (invisible NSView drag destination), UploadSequenceEngine (240 Hz timeline port of an HTML prototype), BotCanvasView (Canvas + TimelineView)
- Stack chosen: Swift/SwiftUI/AppKit via SwiftPM, with an HTML prototype folder
- Risk flagged: this Mac may not have a physical notch
- Mode: —
