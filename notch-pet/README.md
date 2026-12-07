# Notch Pet

> Notch Pet is now the notch half of **Micro Manager**. The current README is [../README.md](../README.md). This page is kept for the detail on each feature, and where it says Notch Pet the app now says Micro Manager.

Simon's small personal assistant for the small things, living in the Mac's notch. Built on the bones of [Coucou](https://github.com/Louis-CFM/coucou) by Louis Raillé (the island, the agent monitoring, the file-drop sequence) with Coucou's extras removed and our own chrome, avatar and brain.

**Five things it does**

1. **Text.** Select anything, anywhere → right-click → Services → Notch Pet: Fix spelling, Improve, Make shorter, Make friendlier, Draft a reply, Explain this error, Summarise, Translate. The result comes back in the notch with Replace / Copy.
2. **Files.** Drop a file on the notch or into the hub → convert, extract text, resize. Saved beside the original.
3. **Chat.** Talk to Claude from the island (⌃⌥Space) or the hub, through the `claude` command line: your Claude Code login, no API key. Streams, remembers the conversation.
4. **Screen.** ⌃⌥S grabs the front window, attaches it to the chat, and the answer is about what you were looking at.
5. **The office.** Your Claude Code sessions appear as workers (hooks report every step); the boss in the notch walks over when one needs an Allow / Deny.

The hub window (menu bar → Open Notch Pet) has one page per pillar plus Avatar and Settings, in the same Receipt Day style as the island: frosted panel, IBM Plex Mono, paper cards.

<p align="center"><img src="docs/media/placeholder-states.jpg" width="560" alt="The placeholder avatar in its eight states"></p>

## 1. A swappable avatar

The character is behind one boundary, `AvatarRenderer`, with a documented state machine: every place that used to draw Mochi (island, desktop companion, pills, drop sequence, hub, share image) asks the registry for a renderer. Three exist:

- **Placeholder** (default): an amber capsule with a visor, drawn in code, expressive through springs.
- **3D model**: SceneKit, loads a USDZ whose animation clips are named after the states. A lit sphere stands in until a model is picked.
- **Mochi**: upstream's character, wrapped, for comparison only.

Settings → Avatar switches live and previews every state. The USDZ delivery spec is in [docs/AVATAR.md](docs/AVATAR.md).

<p align="center"><img src="docs/media/scene-island.jpg" width="560" alt="The 3D fallback sphere in the island"></p>

## 2. Convert on drop

Drop a file on the notch (or Finder → Open With → Notch Pet, or `open -a NotchPet file`), then **Convert**: images to PNG / JPG / HEIC / TIFF or half size, PDF to text or Markdown (with OCR for scans) or a PNG of page 1, video to MP4 / GIF / audio / poster frame, audio to M4A, text to PDF. System frameworks only. The result lands next to the source and never overwrites it.

<p align="center"><img src="docs/media/convert-result.jpg" width="560" alt="A converted file in the island"></p>

## 3. Text actions from the right-click menu

Select text in any app → right-click → Services → **Notch Pet: Fix spelling / Improve / Make shorter / Make friendlier**. The avatar wakes, the result shows in the notch with **Replace** and **Copy**. Runs on the `claude` command line (no API key, uses your Claude Code login), with the Anthropic API key from Settings → Chat as a fallback. Also reachable from Shortcuts and scripts:

```
open "notchpet://text/fixSpelling?text=Teh%20quick%20brown%20fox&source=com.apple.TextEdit"
```

<p align="center"><img src="docs/media/text-result.jpg" width="560" alt="A text action result in the island"></p>

## Run it

```bash
brew install xcodegen
cd NotchBuddy && xcodegen && xcodebuild -scheme NotchBuddy -configuration Debug -derivedDataPath ../.build/DerivedData build
open ../.build/DerivedData/Build/Products/Debug/NotchPet.app
```

Requires macOS 15 and Xcode 27. For the text actions, log in a `claude` CLI once (`npm i -g @anthropic-ai/claude-code && claude /login`), and allow Notch Pet in System Settings → Privacy & Security → Accessibility so Replace can paste.

The project notes for this fork: [BRIEF.md](BRIEF.md) (what and why), [PLAN.md](PLAN.md), [LOG.md](LOG.md) (every iteration and test), [HANDOFF.md](HANDOFF.md) (what is rough). The upstream guide for coding agents is `CLAUDE.md`.

## Attribution and license

Coucou's source code is MIT licensed, © 2026 Louis Raillé, and this fork keeps that license for the code (see `LICENSE`). The names "Coucou" and "Mochi", the Mochi character, the Coucou icon and sounds are **not** covered by the MIT license and are not shipped by Notch Pet: the app has its own name, bundle id, placeholder icon, placeholder sounds and avatar. Mochi's drawing code remains in the repository as the "Mochi" renderer for comparison and is off by default. The original README is preserved at [docs/UPSTREAM-README.md](docs/UPSTREAM-README.md).

Upstream: `git fetch upstream` (remote `upstream` = Louis-CFM/coucou) to pull their changes.
