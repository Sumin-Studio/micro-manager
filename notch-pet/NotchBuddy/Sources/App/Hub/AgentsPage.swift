import AppKit
import SwiftUI

/// The office: one card per live session, the pending approval inline, and the hooks row.
struct AgentsPage: View {
    @ObservedObject private var state = AppState.shared
    @ObservedObject private var status = HubStatus.shared
    @State private var pendingJSON: String? = nil
    @State private var message: String? = nil

    private let columns = [GridItem(.adaptive(minimum: 240, maximum: 360), spacing: 12)]

    var body: some View {
        HubScrollPage(page: .agents) {
            if let approval = state.pendingApproval {
                approvalCard(approval)
            }

            VStack(alignment: .leading, spacing: 8) {
                HubLabel(state.tasks.isEmpty ? "Nobody in" : "\(state.tasks.count) in the office")
                if state.tasks.isEmpty {
                    Text(status.hooksInstalled
                         ? "Sessions appear here on their own when Claude Code starts one."
                         : "Install the hooks below: sessions then appear here on their own.")
                        .font(.plex(size: 12)).foregroundColor(NotchTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                        ForEach(state.tasks) { task in
                            HubWorkerCard(task: task, diff: diff(for: task), focused: state.focusId == task.id)
                        }
                    }
                }
            }

            hooksCard
        }
        .onAppear { status.refresh() }
    }

    // MARK: Approval

    private func approvalCard(_ approval: ApprovalInfo) -> some View {
        let isPlan = approval.tool == "ExitPlanMode"
        let id = approval.id
        return HubCard(wash: NotchTheme.warn) {
            HStack(spacing: 7) {
                Circle().fill(NotchTheme.warn).frame(width: 7, height: 7)
                Text(approval.projectName.isEmpty ? (state.focusTask?.name ?? "A session") : approval.projectName)
                    .font(.plex(size: 12.5, weight: .semibold)).foregroundColor(NotchTheme.ink)
                Text(isPlan ? "has a plan ready" : "needs permission")
                    .font(.plex(size: 12)).foregroundColor(NotchTheme.muted)
                if approval.queueCount > 1 {
                    Text(verbatim: "1/\(approval.queueCount)")
                        .font(.plex(size: 12, weight: .semibold)).foregroundColor(NotchTheme.muted)
                }
            }
            Text(approval.command.isEmpty ? approval.tool : approval.command)
                .font(.plex(size: 12))
                .foregroundColor(NotchTheme.ink)
                .textSelection(.enabled)
                .lineLimit(8)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(NotchTheme.pill))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(NotchTheme.rule, lineWidth: 0.5))
            HStack(spacing: 8) {
                if isPlan {
                    Button("Auto mode") { HookServer.shared.sendApprovalDecision("plan_auto", for: id) }
                        .buttonStyle(HubButtonStyle(primary: true))
                    Button("Manual") { HookServer.shared.sendApprovalDecision("plan_default", for: id) }
                        .buttonStyle(HubButtonStyle())
                    Button("Change plan") { HookServer.shared.sendApprovalDecision("plan_change", for: id) }
                        .buttonStyle(HubButtonStyle())
                } else {
                    Button("Allow") { HookServer.shared.sendApprovalDecision("allow", for: id) }
                        .buttonStyle(HubButtonStyle(primary: true))
                    Button("Deny") { HookServer.shared.sendApprovalDecision("deny", for: id) }
                        .buttonStyle(HubButtonStyle())
                    let hideAlways = ["agent_codex", "agent_copilot", "agent_muse"].contains(approval.pillId)
                    if !hideAlways {
                        Button("Always") { HookServer.shared.sendApprovalDecision("always", for: id) }
                            .buttonStyle(HubButtonStyle())
                    }
                }
            }
        }
    }

    // MARK: Hooks

    private var hooksCard: some View {
        HubCard {
            HStack(spacing: 10) {
                HubStatusLine(label: "hooks:",
                              value: status.hooksInstalled ? (status.hooksOutdated ? "installed, outdated" : "installed") : "not installed",
                              color: status.hooksInstalled ? (status.hooksOutdated ? NotchTheme.warn : NotchTheme.ok) : NotchTheme.muted)
                Spacer()
                Button(status.hooksInstalled ? (status.hooksOutdated ? "Update" : "Reinstall") : "Install") { install() }
                    .buttonStyle(HubButtonStyle(primary: !status.hooksInstalled || status.hooksOutdated, small: true))
                if status.hooksInstalled {
                    Button("Uninstall") { uninstall() }
                        .buttonStyle(HubButtonStyle(small: true))
                }
            }
            Text("Claude Code tells the notch about its sessions through ~/.claude/settings.json hooks. Nothing is written before you confirm.")
                .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: "nb-hook: \(HookServer.hookScriptPath)")
                .font(.plex(size: 10.5)).foregroundColor(NotchTheme.muted)
                .lineLimit(1).truncationMode(.middle)

            if let pendingJSON {
                VStack(alignment: .leading, spacing: 8) {
                    Text("This is what ~/.claude/settings.json becomes (a dated backup is kept):")
                        .font(.plex(size: 11.5)).foregroundColor(NotchTheme.ink)
                    ScrollView {
                        Text(pendingJSON)
                            .font(.plex(size: 10.5))
                            .foregroundColor(NotchTheme.ink)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                    }
                    .frame(height: 160)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(NotchTheme.pill))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(NotchTheme.rule, lineWidth: 0.5))
                    HStack(spacing: 8) {
                        Button("Write it") { confirmInstall() }
                            .buttonStyle(HubButtonStyle(primary: true, small: true))
                        Button("Cancel") { self.pendingJSON = nil }
                            .buttonStyle(HubButtonStyle(small: true))
                    }
                }
            }

            if let message {
                Text(message).font(.plex(size: 11.5)).foregroundColor(NotchTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func install() {
        message = nil
        HookServer.shared.installHookScript()
        do {
            pendingJSON = try HookServer.shared.previewClaudeHooks()
        } catch {
            message = error.localizedDescription
        }
    }

    private func confirmInstall() {
        do {
            try HookServer.shared.writeClaudeHooks(confirmedByUser: true, caller: "AgentsPage.Write it")
            pendingJSON = nil
            message = "Hooks installed. New Claude Code sessions show up here."
            SoundEngine.shared.play("pop")
        } catch {
            message = error.localizedDescription
        }
        status.refresh()
    }

    private func uninstall() {
        message = nil
        pendingJSON = nil
        do {
            try HookServer.shared.uninstallClaudeHooks()
            message = "Hooks removed from ~/.claude/settings.json."
        } catch {
            message = error.localizedDescription
        }
        status.refresh()
    }

    /// Lines added and removed by the session so far.
    private func diff(for task: AgentTask) -> (Int, Int)? {
        guard let diffs = state.sessionDiffs[task.id], !diffs.isEmpty else { return nil }
        return (diffs.reduce(0) { $0 + $1.added }, diffs.reduce(0) { $0 + $1.removed })
    }
}

/// One worker: the mini avatar, the project, the state word, the last step, +N −M.
struct HubWorkerCard: View {
    let task: AgentTask
    let diff: (Int, Int)?
    let focused: Bool

    private var stateColor: Color {
        switch task.state {
        case .working, .thinking, .searching, .carrying: return NotchTheme.info
        case .approval, .question, .suspicious: return NotchTheme.warn
        case .error, .ratelimit, .dizzy:      return NotchTheme.accent
        case .scolding, .marching, .closing:  return NotchTheme.accent
        case .finished:                       return NotchTheme.ok
        case .idle, .sleeping, .walking, .watching, .strolling: return NotchTheme.muted
        case .waiting:                        return NotchTheme.warn
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            MiniAvatarHost(task: task)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle().fill(Color(hex: task.color)).frame(width: 7, height: 7)
                    Text(task.name)
                        .font(.plex(size: 12.5, weight: .semibold)).foregroundColor(NotchTheme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(task.state.rawValue)
                        .font(.plex(size: 10.5, weight: .medium))
                        .foregroundColor(stateColor)
                }
                if let step = task.finalLine ?? task.steps.last, !step.isEmpty {
                    Text(step)
                        .font(.plex(size: 11.5)).foregroundColor(NotchTheme.inkSoft)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("just arrived").font(.plex(size: 11.5)).foregroundColor(NotchTheme.muted)
                }
                HStack(spacing: 8) {
                    if let (added, removed) = diff {
                        Text(verbatim: "+\(added)").font(.plex(size: 10.5, weight: .medium)).foregroundColor(NotchTheme.ok)
                        Text(verbatim: "−\(removed)").font(.plex(size: 10.5, weight: .medium)).foregroundColor(NotchTheme.accent)
                    }
                    if let cwd = task.sessionCwd, !cwd.isEmpty {
                        Text(URL(fileURLWithPath: cwd).lastPathComponent)
                            .font(.plex(size: 10.5)).foregroundColor(NotchTheme.muted).lineLimit(1)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).fill(NotchTheme.faintFill))
        .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous)
            .strokeBorder(focused ? NotchTheme.rule : NotchTheme.faint, lineWidth: focused ? 1 : 0.5))
    }
}
