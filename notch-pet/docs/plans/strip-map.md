# Strip map (phase 2, M9) — produced 2026-10-26 by a read-only survey of NotchBuddy/

Decisions: keep the Apple Mail "send by email" path (drop the Resend API path and its Keychain keys); keep the chat microphone (`MacDictation`, `DictationTranscript`, `FlowAudioBands`, mic + speech usage strings, audio-input entitlement). Keep `Outfit`/`MochiOutfitDrawing` (used by the Mochi reference renderer), delete only the wardrobe screen. Keep `.note` (NoteView is the short-message card). Drop LocalChat too (Ollama/LM Studio), the CLI brain replaces it.

## Files to delete
| Feature | Files |
|---|---|
| Voice | all of `Sources/App/Voice/` (27 files) |
| Flow and hub pages | FlowPill, FlowHubNotes, FlowDictation (move `FlowPaste` (lines ~422–558) to `Sources/App/FlowPaste.swift` first), FlowHubWords, FlowHubSettings, FlowStore, FlowHubHome, ParakeetEngine, FlowHubInsights, FlowCleanup, FlowText, FlowKeyLogic, FlowLanguages, FlowSettingsBox |
| Keep | DictationTranscript, FlowAudioBands, MacDictation (chat mic) |
| Notetaker | NoteTaker, NoteModels, NoteAudio, NoteEcho |
| WhatsApp | WhatsApp* (8 files) |
| iPhone link | `Sources/App/PhoneLink/` (9 files) |
| Portfolio and Crypto | PortfolioController, PortfolioSettingsView, PortfolioViews, CryptoController, CryptoViews |
| Integrations wall | GithubPoller, N8nPoller, GitHubPulse, StripePoller, VercelPoller, CalcomPoller, NotionPoller, GitHubActivity, ResendPoller |
| Music and Spotify | SpotifyController, MusicController, SpotifyViews, NowPlayingViews |
| Demo | DemoEngine |
| Weekly recap | WeeklyRecapView, RecapStore |
| Updater | MacUpdater, MacUpdateViews, MacUpdate |
| What's New | WhatsNewViews, WhatsNew, `Resources/whats-new.json` (and its project.yml resource entry; `scripts/test-whats-new.py` and CI references) |
| LocalChat | LocalChat.swift |
| CoucouKit (after the iPhone targets go) | ServiceSnapshot, ServiceDetail, TurnSnapshot, QuestionPayload, MochiActivityState, MochiStill |

## References to cut in kept files (line numbers approximate; find by symbol)
- AppDelegate: update menu items and hint watcher; NoteTaker.shutdown; WhatsAppGOWAProcess.stopNow; DemoEngine.stop; WhatsNewCenter.noteLaunch; debug "Render recap image"; CloudProbe; Dock menu notes/record call/.dictation; status menu update item, Demo item, Weekly recap, hub.menu → .general; MacUpdater.$hintActive and setMenuBarUpdateHint; toggleDemoMode; openWeeklyRecap; openUpdate; renderRecapImage; checkMondayRecap; VoiceEngine; FlowDictation.start; the seven Poller.start() calls; recap observers (keep DesktopMochiController.launchFlyIfNeeded); Music/Spotify; WhatsApp; Crypto/Portfolio; menuWillOpen demo/updater. Keep MailController.start, ClaudeDesktopChatWatcher, FlowHubController showInDock/openAtLaunch/show().
- AppState: recap settings; wardrobePreviewOutfit (and in resolvedOutfit); LocalChat model fetch; Vercel/n8n filters; activeIntegrations default → []; its GitHub didSet; integration data (vercel, resend, github, stripe, calcom, notion, n8nRuns); music, voiceResult, voiceActive, voiceSubState; demoPlanUsageOverride; filter loading; handleGitHubEvents; the integration structs at the end (VercelDeployment, ResendEmail, GitHubStats, StripePayment, CalcomBooking, N8nRun, NotionPage). voiceMailDraft may stay as an always-nil field.
- IslandWindowController: voice state vars; voice-mail branch of the file drop; configureLive; voice in state-machine transitions; isHeldOpen drop WhatsAppController.composing; .voiceWoke/.voiceFinished observers; voice teardown in collapse(); .wardrobeToggle; .talkToCoucou; .musicReveal; .voiceShowMailCard; .openWardrobeFromDesktop; right-click wardrobe; MacUpdater → .update in defaultView(); the whole voice-command extension (~540 lines at the end); notification names musicReveal, checkMondayRecap, openWardrobeFromDesktop, voiceShowMailCard. Keep windowContextAtPoint drag-drop and capture code.
- IslandRootView: demoEngine and the DEMO badge; .whatsNew in the tall-view check; demoPlanUsageOverride ?? → claudePlanUsage.
- IslandViewContent: dispatch cases .wardrobe/.recap/.listening/.voiceResult/.update/.whatsNew; GithubPoller.refreshIfStale; openAgentTarget service cases (keep integration_mail); IntegrationCardView: TRIM (agent pills use it): isConfigured service cases, service URLs, the per-service flags, status lines, card branches, buttons. DELETE the service cards block (~1,370 lines: all Vercel/Resend/GitHub/Stripe/Calcom/Notion/n8n cards), Music/Spotify branches in AgentPillsView, MusicPill + MusicCardView, WardrobeView/OutfitPillView/drawOutfitIcon. Keep DictationLanguageMenu. MailView: keep Apple Mail path, drop the Resend send path.
- SettingsView: demoEngine and demo box; integration key states (drop resend-*); Crypto settings; Vercel/n8n lists; iPhone (PHONE_LINK) sections; Voice sidebar row; routing for integrations and voice; UpdateSettingsSection; recap box; integrations section; voice section incl. FlowSettingsBox, ElevenLabs, transcript history; connectLocal; saveIntegrations + Vercel/n8n loaders; SpotifyController hint in pillRow; IntegrationFilterRow.
- CoucouKit/PillCatalog: delete all .service entries except mail. CoucouKit/IslandTypes (last batch): enum cases wardrobe, recap, listening, voiceResult, update, whatsNew + their viewLayouts (islandSize force-unwraps). Keep BotVoiceSubState and BotEmote.listening.
- HookServer: demo intercepts; TurnRecorder (PHONE_LINK); RecapStore calls and recapSessionId; .checkMondayRecap posts.
- ShortcutLogic: wardrobeToggle, talkToCoucou (HotKeyCenter needs no edit).
- Avatar/AvatarHost: voice and .listening blocks; .wardrobe checks; MacUpdater.hintActive; dancing → false; VoiceEngine mic level. Renderer methods stay as no-ops.
- FlowHub: HubPage Flow cases, .integrations, .voice; flowPages; notchPages; title/symbol/subtitle; default page .dictation → .general; page switch; FlowDictation in the sidebar; "Flow" header; status pill.
- FlowHubMochis: HubHeroTheme Flow cases and .voice.
- DesktopMochi: right-click posts .openWardrobeFromDesktop.
- ClaudeService: voice code (voiceTurn, voiceAnswer, VoiceWebTurn); demo chat; LocalChat use (chatOpenAICompatible; drop providers ollama/lmstudio and pills ai_ollama/ai_lmstudio or keep OpenAI-compatible cloud providers via URLSession only).
- CaptureCardView reads FlowDictation.shared for its hint: give it a fixed hint.
- MacDictation uses FlowAudioBands and DictationTranscript (kept).

## project.yml
- Drop targets CoucouAppStore, CoucouPhone, CoucouWidgets, CoucouNotificationContent and schemes CoucouAppStore, CoucouAppStoreCloud, CoucouPhone, CoucouPhoneProduction, NotchBuddyCloud; configs DebugCloud/ReleaseCloud; PHONE_LINK flag; Release → Coucou.entitlements, no PROVISIONING_PROFILE_SPECIFIER; delete CoucouCloud/CoucouReleaseCloud/CoucouAppStore* entitlements, Sources/Phone, Widgets, NotificationContent, PhoneAssets.xcassets, InfoPhone/InfoWidgets/InfoNotificationContent/InfoAppStore.plist.
- FluidAudio package + dependency go with Notetaker/Parakeet.
- Info usage strings: drop NSAudioCaptureUsageDescription, NSContactsUsageDescription, NSFocusStatusUsageDescription; keep mic + speech; keep NSAppleEventsUsageDescription (reword: terminal, Mail, browser URL).
- Entitlements: drop personal-information.addressbook; keep audio-input.
- `#if APPSTORE` branches become dead once the target is gone: flatten opportunistically.

## Order (each batch must compile)
B1 prep: FlowPaste to its own file; CaptureCardView fixed hint; project.yml targets/configs/flag.
B2: PhoneLink, updater, What's New.
B3: Voice (+ ClaudeService voice code, IslandWindowController voice extension; the `.listening` FSM state may stay until B6).
B4: Music, Spotify, WhatsApp, Crypto, Portfolio.
B5: Demo, integrations, Recap (together).
B6: Flow, Notetaker, wardrobe, LocalChat, dead IslandView cases, FluidAudio, usage strings, CoucouKit leftovers.

## Risks
Voice inside IslandWindowController is the most tangled piece. IntegrationCardView draws the agent pill cards: trim, never delete. Keep Outfit drawing. Saved settings section names "integrations"/"voice" fall back to .general.
