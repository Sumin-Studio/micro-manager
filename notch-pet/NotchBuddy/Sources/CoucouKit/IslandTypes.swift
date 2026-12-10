import Foundation

// MARK: - Island Mode

enum IslandMode: String, CaseIterable {
    case hidden, compact, expanded
}

// MARK: - Island View

enum IslandView: String, CaseIterable {
    case overview, empty, approval, question, error, finished
    case confused, upload, uploading, choose, mail, prompt
    case searching, result, note, settings, greeting
    case capture      // a screen capture just taken (⌃⌥X): paste, copy, annotate, ask Claude
    case convert      // Notch Pet: after a drop, convert the file (PNG/JPG/HEIC, PDF→text, MOV→GIF…)
    case textResult   // Notch Pet: a right-click text action (fix spelling, improve…) and its result
    // Micro Manager: he calls you to tell you off. `incoming` rings, `call` is the call itself.
    // Drawn by ManagerCallView in place of the usual header and card (see CallLayout).
    case incoming, call
}

extension IslandView {
    /// One of his call's two views.
    var isCall: Bool { self == .incoming || self == .call }
}

// MARK: - Bot State

enum BotState: String, CaseIterable {
    case idle, working, thinking, searching
    case approval, question, error, finished
    case ratelimit, sleeping, dizzy
    // On the desk: going somewhere, and bringing a file back.
    case walking, carrying
    // The manager: on duty, has noticed something, telling you off, coming over to
    // your window, shutting the tab.
    case watching, suspicious, scolding, marching, closing
    // The manager out on the desk and calm: walking the floor, and arms crossed by your
    // window after a close.
    case strolling, waiting
}

extension BotState {
    /// The states by who uses them, in the order they are shown and documented.
    static let agentStates: [BotState] = [.idle, .working, .thinking, .searching, .approval, .question, .finished, .error, .ratelimit, .dizzy, .sleeping]
    static let deskStates: [BotState] = [.walking, .carrying]
    static let managerStates: [BotState] = [.watching, .suspicious, .scolding, .marching, .closing, .strolling, .waiting]

    /// True for the telling-off states, which share the angry look.
    var isAngry: Bool { self == .scolding || self == .marching || self == .closing }
    /// In these states his own colour shows even where a pill's colour would cover it,
    /// because doubt and anger have to read at a glance.
    var keepsOwnColour: Bool { isAngry || self == .suspicious }
    /// True while he is moving across the screen.
    var isOnTheMove: Bool { self == .walking || self == .carrying || self == .marching || self == .strolling }
}

// MARK: - Bot Emote

enum BotEmote: String, CaseIterable {
    case love, surprised, proud, wink, yawn, happy, annoyed
    case listening   // attentive: head tilt + wide-open eyes
}

// MARK: - Voice sub-state

/// What Mochi is doing during a voice exchange (compact island or expanded).
/// Driven by IslandWindowController; read by BotEngine each frame.
enum BotVoiceSubState: Equatable {
    case none       // voice not active
    case listening  // mic open, waiting for words
    case thinking   // command received, waiting for AI / TTS queue to drain
    case speaking   // TTS audio playing
}

// MARK: - Approval info (pending PermissionRequest from Claude Code)

struct ApprovalInfo: Sendable {
    var sessionId: String
    var tool: String
    var command: String
    /// tool_input serialized to JSON with sortedKeys, "" if absent — used to match PostToolUse.
    var inputKey: String
    /// Pill that owns this approval: "integration_claude", "agent_cursor", or "agent_codex".
    var pillId: String
    /// Queued request this card answers (Mac): a decision is only accepted for this id.
    var id: UUID = UUID()
    /// Requests waiting, this one included; the card shows the count when above 1.
    var queueCount: Int = 1
    /// Project of the session that asks (several sessions can share one pill).
    var projectName: String = ""
}

// MARK: - Pill badge (shown on pill edge when non-focused task has an alert)

enum PillBadge { case approval, finished, error }

// MARK: - Agent Task

struct AgentTask: Identifiable, Equatable {
    var id: String
    var name: String
    var color: String          // hex
    var state: BotState
    var stepIndex: Int = 0
    var steps: [String]
    var source: AgentSource
    var isIntegration: Bool = false  // true for persistent integration pills
    var emote: BotEmote? = nil
    var miniEye: EyeShape? = nil
    var pillBadge: PillBadge? = nil  // alert badge shown on pill when not focused
    var sessionCwd: String?  = nil  // last known working directory (Claude Code sessions)
    var sessionBundleId: String? = nil  // app the session runs in (hook bundle_id), for "Open terminal"
    var finalLine: String?   = nil  // last assistant message shown as static text after Stop
    var hostApp: String?     = nil  // bundle id of the terminal running a Claude Code session; nil = VS Code
}

enum AgentSource: Equatable {
    case claudeCode
    case n8n
    case agent   // third-party agent via coucou_agent field
}

// MARK: - Chat provider

enum ChatProvider: String, CaseIterable, Codable {
    case anthropic = "anthropic"
    case google    = "google"
    case openai    = "openai"
    case deepseek  = "deepseek"
    case qwen      = "qwen"
    case moonshot  = "moonshot"

    var displayName: String {
        switch self {
        case .anthropic: "Anthropic"
        case .google:    "Google"
        case .openai:    "OpenAI"
        case .deepseek:  "DeepSeek"
        case .qwen:      "Qwen"
        case .moonshot:  "Moonshot"
        }
    }

    var accentHex: String {
        switch self {
        case .anthropic: "#E07950"
        case .google:    "#4285F4"
        case .openai:    "#10A37F"
        case .deepseek:  "#5B8FF9"
        case .qwen:      "#FF6A00"
        case .moonshot:  "#7C5CFC"
        }
    }

    var defaultModel: String {
        switch self {
        case .anthropic: "claude-sonnet-4-6"
        case .google:    "gemini-2.0-flash"
        case .openai:    "gpt-4o"
        case .deepseek:  "deepseek-chat"
        case .qwen:      "qwen-max"
        case .moonshot:  "moonshot-v1-32k"
        }
    }

    var keychainKey: String {
        switch self {
        case .anthropic: "anthropic-api-key"
        case .google:    "google-api-key"
        case .openai:    "openai-api-key"
        case .deepseek:  "deepseek-api-key"
        case .qwen:      "qwen-api-key"
        case .moonshot:  "moonshot-api-key"
        }
    }

    var pillID: String {
        switch self {
        case .anthropic: "ai_anthropic"
        case .google:    "ai_google"
        case .openai:    "ai_openai"
        case .deepseek:  "ai_deepseek"
        case .qwen:      "ai_qwen"
        case .moonshot:  "ai_moonshot"
        }
    }

    init?(pillID: String) {
        switch pillID {
        case "ai_anthropic": self = .anthropic
        case "ai_google":    self = .google
        case "ai_openai":    self = .openai
        case "ai_deepseek":  self = .deepseek
        case "ai_qwen":      self = .qwen
        case "ai_moonshot":  self = .moonshot
        default:             return nil
        }
    }
}

// MARK: - View dimensions (from VIEWS in prototype)

struct ViewLayout {
    let height: CGFloat
    let botX: CGFloat
    let botY: CGFloat?         // nil = auto-centered
    let botDiameter: CGFloat
    let agentMode: AgentLayoutMode
}

enum AgentLayoutMode {
    case none, grid, pills, column
}

// MARK: - Constants (from NW, NH, EW in prototype)

enum IslandConst {
    static let notchWidth: CGFloat  = IslandScreenGeometry.fallbackNotchWidth
    static let notchHeight: CGFloat = 32
    static let expandedWidth: CGFloat = 640
    static let earRadius: CGFloat   = 14
    static let roundedCorner: CGFloat = 14    // hidden/peek/compact
    static let expandedCorner: CGFloat = 22

    static let viewLayouts: [IslandView: ViewLayout] = [
        // Home is the reference: height 150
        .overview:  ViewLayout(height: 160, botX: 68,  botY: nil, botDiameter: 58, agentMode: .pills),
        // All non-chat views match home height (150) — law
        .empty:     ViewLayout(height: 160, botX: 70,  botY: nil, botDiameter: 62, agentMode: .none),
        .approval:  ViewLayout(height: 160, botX: 62,  botY: nil, botDiameter: 56, agentMode: .column),
        .question:  ViewLayout(height: 160, botX: 62,  botY: nil, botDiameter: 56, agentMode: .column),
        .error:     ViewLayout(height: 160, botX: 62,  botY: nil, botDiameter: 58, agentMode: .column),
        .finished:  ViewLayout(height: 160, botX: 62,  botY: nil, botDiameter: 58, agentMode: .column),
        .confused:  ViewLayout(height: 160, botX: 76,  botY: nil, botDiameter: 66, agentMode: .column),
        .upload:    ViewLayout(height: 176, botX: 140, botY: 104, botDiameter: 62, agentMode: .column),
        .uploading: ViewLayout(height: 176, botX: 46,  botY: 118, botDiameter: 20, agentMode: .none),
        .choose:    ViewLayout(height: 176, botX: 60,  botY: 101, botDiameter: 52, agentMode: .column),
        .mail:      ViewLayout(height: 240, botX: 56,  botY: nil, botDiameter: 46, agentMode: .column),
        .convert:   ViewLayout(height: 160, botX: 56,  botY: nil, botDiameter: 50, agentMode: .column),
        .textResult: ViewLayout(height: 176, botX: 56, botY: nil, botDiameter: 50, agentMode: .none),
        .prompt:    ViewLayout(height: 160, botX: 52,  botY: nil, botDiameter: 44, agentMode: .column),
        .searching: ViewLayout(height: 160, botX: 52,  botY: nil, botDiameter: 44, agentMode: .column),
        .result:    ViewLayout(height: 160, botX: 52,  botY: nil, botDiameter: 44, agentMode: .column),
        .note:      ViewLayout(height: 160, botX: 60,  botY: nil, botDiameter: 50, agentMode: .column),
        .settings:  ViewLayout(height: 160, botX: 54,  botY: nil, botDiameter: 46, agentMode: .none),
        // Greeting: bot drawn by GreetingCanvasView; no BotPlacement needed
        .greeting:  ViewLayout(height: 150, botX: 320, botY: 90,  botDiameter: 0,  agentMode: .none),
        // Screen capture: Mochi on the left (he just swallowed it), the image and what to do with it
        .capture:      ViewLayout(height: 160, botX: 58,  botY: nil, botDiameter: 52, agentMode: .none),
        // His call: he sits in his picture, the round one while it rings, then the video tile.
        .incoming:  ViewLayout(height: CallLayout.ringSize.height, botX: CallLayout.photo.midX, botY: CallLayout.photo.midY + 2,
                               botDiameter: CallLayout.photo.width * 0.78, agentMode: .none),
        .call:      ViewLayout(height: CallLayout.callSize.height, botX: CallLayout.tile.midX, botY: CallLayout.tile.midY + 10,
                               botDiameter: CallLayout.tile.height * 0.54, agentMode: .none),
    ]

    // Project colors — keyed by lowercase display name or slug
    static let projectColors: [String: String] = [
        "korus":             "#FF5A4E",
        "sbe hub":           "#2EC4A0",
        "morning ai brief":  "#F29B38",
        "publication ig":    "#7C5CFF",
        "ig post":           "#7C5CFF",
        "louisraille.fr":    "#38BDF8",
        "louisraille":       "#38BDF8",
        "notch buddy":       "#EC4899",
        "notch-buddy":       "#EC4899",
        "notchbuddy":        "#EC4899",
    ]

    static let fallbackColors = ["#22C55E", "#EAB308", "#60A5FA", "#E879F9"]

    /// Returns the fixed project color for a display name, or a stable fallback.
    static func colorForProject(_ name: String) -> String {
        let key = name.lowercased().trimmingCharacters(in: .whitespaces)
        if let c = projectColors[key] { return c }
        // partial match (e.g. "korus-api" → "korus")
        for (k, c) in projectColors where key.hasPrefix(k) || key.contains(k) { return c }
        return fallbackColors[abs(name.hashValue) % fallbackColors.count]
    }

    // State card wash colors (radial gradient from bottom)
    static let washColors: [IslandView: String] = [
        .approval:  "rgba(245,165,36,0.42)",
        .question:  "rgba(34,211,238,0.38)",
        .error:     "rgba(244,80,94,0.55)",
        .finished:  "rgba(52,211,153,0.5)",
        .confused:  "rgba(244,114,182,0.55)",
        .searching: "rgba(99,102,241,0.5)",
        .result:    "rgba(52,211,153,0.22)",
        .prompt:    "rgba(99,102,241,0.22)",
    ]
}
