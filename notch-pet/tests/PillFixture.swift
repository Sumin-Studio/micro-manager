// tests/PillFixture.swift
// Mirrors PillCatalog.all — update when PillCatalog.swift changes.
// Used by standalone test scripts; compiled with VoiceTestStubs.swift.
import Foundation

enum PillFixture {
    static let available: [PillDefinition] = [
        // ── Where you code ────────────────────────────────────────────────────
        .init(id: "integration_claude",   name: "VS Code",       color: "#F5F6F8", category: .workspace, subtitle: "Integration", source: .claudeCode),
        .init(id: "agent_cursor",         name: "Cursor",        color: "#C0C4CC", category: .workspace, subtitle: "Integration", source: .agent),
        .init(id: "agent_antigravity",    name: "Antigravity",   color: "#E879F9", category: .workspace, subtitle: "Integration", source: .agent),
        .init(id: "agent_codex",          name: "Codex",         color: "#2DD4BF", category: .workspace, subtitle: "Integration", source: .agent),
        // ── Agents ───────────────────────────────────────────────────────────
        .init(id: "agent_gemini",         name: "Gemini CLI",    color: "#8AB4F8", category: .agent,     subtitle: "Agent",       source: .agent),
        .init(id: "agent_copilot",        name: "Copilot CLI",   color: "#818CF8", category: .agent,     subtitle: "Agent",       source: .agent),
        .init(id: "agent_muse",           name: "Muse Code",     color: "#38BDF8", category: .agent,     subtitle: "Agent",       source: .agent),
        .init(id: "agent_opencode",       name: "OpenCode",      color: "#4ADE80", category: .agent,     subtitle: "Agent",       source: .agent),
        .init(id: "agent_amp",            name: "Amp",           color: "#F59E0B", category: .agent,     subtitle: "Agent",       source: .agent),
        .init(id: "agent_hermes",         name: "Hermes",        color: "#C084FC", category: .agent,     subtitle: "Agent",       source: .agent),
        .init(id: "agent_claude-desktop", name: "Claude Desktop",color: "#D97757", category: .agent,     subtitle: "Agent",       source: .agent),
        // ── AI for the chat ───────────────────────────────────────────────────
        .init(id: "ai_anthropic",         name: "Anthropic",     color: "#E07950", category: .ai,        subtitle: "Chat",        source: .n8n),
        .init(id: "ai_google",            name: "Google AI",     color: "#4285F4", category: .ai,        subtitle: "Chat",        source: .n8n),
        .init(id: "ai_openai",            name: "OpenAI",        color: "#10A37F", category: .ai,        subtitle: "Chat",        source: .n8n),
        // ── Services ──────────────────────────────────────────────────────────
        .init(id: "integration_mail",     name: "Mail",          color: "#2F8CFF", category: .service,   subtitle: "Integration", source: .n8n),
    ]
}
