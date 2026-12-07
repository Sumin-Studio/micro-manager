# Hub design (M10) — Receipt Day style

Window: 960×640 min 820×520, titlebar hidden, frosted (NSVisualEffectView .underWindowBackground) with the panel wash; the content area is one paper sheet (NotchTheme.paper, 14pt radius, hairline rule, soft shadow) like receipt-day's panel on a desk. Sidebar 220pt: avatar (IdleAvatarView, 40pt) + "Notch Pet", then items in Plex Mono 12.5: Chat · Files · Text · Screen · Agents · Avatar · Settings. Active item = pill (NotchTheme.pill) sliding with a spring (response 0.32, damping 0.76). Bottom of the sidebar: a muted status line ("claude: logged in / not found", "hooks: installed / not").

Pages
- Chat: full-height conversation reusing ChatBubble/ChatMarkdownView and AppState.chatHistory (shared with the island, same ClaudeService session). Composer at the bottom: multi-line field, model menu (sonnet/opus/haiku), attach (file picker), "New" (clearConversation). Drop a file anywhere on the page → attach as promptContext.
- Files: a dashed drop zone (paper, rule-coloured dashes, "drop files to convert"); after a drop, a receipt-like list: file name, kind, pills of targets; conversion runs via FileConverter; result row with Reveal/Open/Copy. History of the last 20 conversions (UserDefaults).
- Text: the four actions as cards with a big textarea: paste or type, pick action, result below with Copy; explains the right-click Services and shows the enabling hint (System Settings → Keyboard → Services) if they are off. Also the first-wave actions: Draft a reply, Explain this error, Summarise, Translate (language menu).
- Screen: "Ask about what's on screen" button (⌃⌥S) + the last captures (thumbnails from ScreenCapture folder) with "Ask again" / Reveal; permission state card (Screen Recording granted / not).
- Agents: the office. Each live session as a worker card (mini avatar, project name, state word, last step, +N −M), pending approvals inline with Allow/Deny; hooks install status with the Install button (existing HookServer installer).
- Avatar: existing AvatarSettingsView.
- Settings: general (launch at login, dock, sounds), chat (model, API key fallback), shortcuts (ShortcutsSettingsView).

First-wave text actions (prompts)
- draftReply: "The text below is a message the user received. Draft a reply in the user's voice: short, warm, specific; answer every question in it; keep the language of the message. Reply with the draft only."
- explainError: "The text below is an error message, log or stack trace. In at most five lines: what it means, the most likely cause, and the first thing to try. Reply with that only."
- summarise: "Summarise the text below in three to five lines for someone who will not read it: the point, the key facts and numbers, and anything they must do. Keep the language."
- translate(lang): "Translate the text below into {lang}. Keep tone, formatting and line breaks. Reply with the translation only."
Services menu entries for Draft a reply, Explain, Summarise, Translate (default language from Settings).

## Settings (rebuilt, not restyled) — Simon, 2026-10-26 late
Drop the old SettingsView entirely (1,583 lines). New Settings page with three groups only:
- General: launch at login (SMAppService), show in Dock, sounds (mute, volume), the avatar kind shortcut to the Avatar page.
- Claude: status line (claude CLI found / logged in / not found, with the one-line fix), model alias (sonnet / opus / haiku), optional Anthropic API key as fallback (Keychain `anthropic-api-key`, same key ClaudeService reads).
- Shortcuts: the existing ShortcutsSettingsView table, restyled with NotchTheme (Plex Mono, ink on paper).
Agents install/uninstall of the hook script lives on the Agents page, not in Settings. No "Active pills", no workspace tools (VS Code, Cursor, Codex, Antigravity), no AI provider pills, no integrations: these concepts are removed from the product. Sessions appear on their own when the hooks report them.
