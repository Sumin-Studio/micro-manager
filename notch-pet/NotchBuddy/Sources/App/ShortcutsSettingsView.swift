import SwiftUI
import AppKit

// MARK: - ShortcutsSettingsView

/// The Shortcuts group of the hub's Settings page: Plex Mono, ink on paper.
struct ShortcutsSettingsView: View {
    // Conflicts detected by HotKeyCenter (system already owns that combo)
    @State private var systemConflicts: Set<ShortcutAction> = []
    // Internal duplicates (two shortcuts share the same combo)
    @State private var internalDups: Set<ShortcutAction> = []

    // Per-action state (enabled flag + current spec)
    @State private var enabled:  [ShortcutAction: Bool]          = [:]
    @State private var specs:    [ShortcutAction: ShortcutSpec]  = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            globalSection
            islandSection
        }
        .onAppear { reload() }
    }

    // MARK: - Global shortcuts

    private var globalSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "shortcut.group.global"))
                .font(.plex(size: 11, weight: .medium))
                .foregroundColor(NotchTheme.muted)
                .padding(.bottom, 6)
            ForEach(globalActions, id: \.self) { action in
                shortcutRow(action)
                if action != globalActions.last {
                    Rectangle().fill(NotchTheme.faint).frame(height: 1).padding(.leading, 28)
                }
            }
            HStack {
                Spacer()
                Button(String(localized: "shortcut.reset-defaults")) { resetAll() }
                    .buttonStyle(HubButtonStyle(small: true))
            }
            .padding(.top, 8)
        }
    }

    /// Shortcuts listed here. The App Store build hides the ones it can't run.
    private var globalActions: [ShortcutAction] {
        #if APPSTORE
        ShortcutAction.allCases.filter { !$0.isNonAppStore }
        #else
        ShortcutAction.allCases
        #endif
    }

    @ViewBuilder
    private func shortcutRow(_ action: ShortcutAction) -> some View {
        let isEnabled    = enabled[action] ?? action.enabledByDefault
        let hasSysConf   = systemConflicts.contains(action)
        let hasIntConf   = internalDups.contains(action)

        HStack(spacing: 10) {
            Toggle("", isOn: Binding(
                get: { isEnabled },
                set: { v in toggleAction(action, enabled: v) }
            ))
            .labelsHidden()
            .toggleStyle(.checkbox)
            .tint(NotchTheme.ink)
            .frame(width: 18)

            Text(action.displayName)
                .font(.plex(size: 12))
                .foregroundColor(NotchTheme.ink)
                .frame(minWidth: 160, alignment: .leading)

            Spacer(minLength: 4)

            if hasSysConf {
                conflictTag(String(localized: "shortcut.conflict.system"), color: NotchTheme.warn)
            } else if hasIntConf {
                conflictTag(String(localized: "shortcut.conflict.duplicate"), color: NotchTheme.accent)
            }

            ShortcutRecorderButton(flags: specFlagsBinding(action), code: specCodeBinding(action))
                .disabled(!isEnabled)
                .onChange(of: specs[action]) { _, _ in specChanged(action) }
        }
        .padding(.vertical, 6)
        .opacity(isEnabled ? 1 : 0.5)
    }

    private func conflictTag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.plex(size: 10, weight: .medium))
            .foregroundColor(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(NotchTheme.wash(color)))
    }

    // MARK: - Island-local shortcuts (read-only)

    private var islandSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "shortcut.group.island"))
                .font(.plex(size: 11, weight: .medium))
                .foregroundColor(NotchTheme.muted)
                .padding(.bottom, 6)
            ForEach(Array(ShortcutLogic.islandShortcuts.enumerated()), id: \.offset) { _, pair in
                HStack(spacing: 10) {
                    Text(pair.key)
                        .font(.plex(size: 11.5, weight: .medium))
                        .foregroundColor(NotchTheme.ink)
                        .frame(width: 90, alignment: .leading)
                    Text(pair.description)
                        .font(.plex(size: 12))
                        .foregroundColor(NotchTheme.muted)
                    Spacer()
                }
                .padding(.vertical, 5)
                if pair.key != ShortcutLogic.islandShortcuts.last?.key {
                    Rectangle().fill(NotchTheme.faint).frame(height: 1).padding(.leading, 100)
                }
            }
        }
    }

    // MARK: - Bindings

    private func specFlagsBinding(_ action: ShortcutAction) -> Binding<UInt> {
        Binding(
            get: { (specs[action] ?? ShortcutLogic.defaults[action]!).nsFlags },
            set: { v in
                var s = specs[action] ?? ShortcutLogic.defaults[action]!
                s.nsFlags = v
                specs[action] = s
            }
        )
    }

    private func specCodeBinding(_ action: ShortcutAction) -> Binding<UInt16> {
        Binding(
            get: { (specs[action] ?? ShortcutLogic.defaults[action]!).keyCode },
            set: { v in
                var s = specs[action] ?? ShortcutLogic.defaults[action]!
                s.keyCode = v
                specs[action] = s
            }
        )
    }

    // MARK: - Actions

    private func reload() {
        for action in ShortcutAction.allCases {
            enabled[action] = ShortcutLogic.isEnabled(action)
            specs[action]   = ShortcutLogic.hotKey(for: action)
        }
        systemConflicts = HotKeyCenter.shared.conflicts
        updateInternalDups()
    }

    private func toggleAction(_ action: ShortcutAction, enabled v: Bool) {
        enabled[action] = v
        ShortcutLogic.setEnabled(v, for: action)
        HotKeyCenter.shared.reregister(action)
        systemConflicts = HotKeyCenter.shared.conflicts
    }

    private func specChanged(_ action: ShortcutAction) {
        guard let s = specs[action] else { return }
        ShortcutLogic.save(s, for: action)
        HotKeyCenter.shared.reregister(action)
        systemConflicts = HotKeyCenter.shared.conflicts
        updateInternalDups()
    }

    private func resetAll() {
        for action in ShortcutAction.allCases {
            ShortcutLogic.resetToDefault(action)
            HotKeyCenter.shared.reregister(action)
        }
        reload()
    }

    private func updateInternalDups() {
        var all: [ShortcutAction: ShortcutSpec] = [:]
        for action in ShortcutAction.allCases {
            if ShortcutLogic.isEnabled(action) {
                all[action] = ShortcutLogic.hotKey(for: action)
            }
        }
        internalDups = ShortcutLogic.duplicates(in: all)
    }
}

// MARK: - Shortcut recorder button

/// Click, press the keys: the combo is recorded.
struct ShortcutRecorderButton: View {
    @Binding var flags: UInt
    @Binding var code: UInt16
    @State private var isRecording = false

    var body: some View {
        Button {
            guard !isRecording else { return }
            isRecording = true
            var token: Any?
            token = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                let mods = event.modifierFlags.intersection([.command, .control, .option, .shift])
                guard !mods.isEmpty else { return event }
                DispatchQueue.main.async {
                    self.flags = mods.rawValue
                    self.code = event.keyCode
                    self.isRecording = false
                    if let t = token { NSEvent.removeMonitor(t) }
                }
                return nil
            }
        } label: {
            Text(isRecording ? "Press keys…" : shortcutLabel)
                .font(.plex(size: 11.5, weight: .medium))
                .foregroundColor(isRecording ? NotchTheme.accent : NotchTheme.ink)
                .padding(.horizontal, 9).frame(height: 24)
                .background(RoundedRectangle(cornerRadius: NotchTheme.cornerPill, style: .continuous)
                    .fill(isRecording ? NotchTheme.wash(NotchTheme.accent) : NotchTheme.pill))
                .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerPill, style: .continuous)
                    .strokeBorder(isRecording ? NotchTheme.accent : NotchTheme.rule, lineWidth: 0.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var shortcutLabel: String {
        let f = NSEvent.ModifierFlags(rawValue: flags)
        var s = ""
        if f.contains(.control) { s += "⌃" }
        if f.contains(.option)  { s += "⌥" }
        if f.contains(.shift)   { s += "⇧" }
        if f.contains(.command) { s += "⌘" }
        s += keyChar(code)
        return s.isEmpty ? "None" : s
    }

    private func keyChar(_ c: UInt16) -> String {
        let map: [UInt16: String] = [
            0:"A", 1:"S", 2:"D", 3:"F", 4:"H", 5:"G", 6:"Z", 7:"X", 8:"C", 9:"V",
            11:"B", 12:"Q", 13:"W", 14:"E", 15:"R", 16:"Y", 17:"T", 31:"O", 32:"U",
            34:"I", 37:"L", 38:"J", 40:"K", 45:"N", 46:"M", 49:"Space", 50:"`", 27:"-"
        ]
        return map[c] ?? "·"
    }
}
