import AppKit
import Security
import SwiftUI

// MARK: - The paper sheet and its pieces
//
// Everything in the hub goes through NotchTheme: ink on paper, IBM Plex Mono, one thermal red.

/// The content area: one sheet of paper over the frosted window.
struct HubSheet<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: NotchTheme.cornerPanel, style: .continuous).fill(NotchTheme.paper))
            .clipShape(RoundedRectangle(cornerRadius: NotchTheme.cornerPanel, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerPanel, style: .continuous).strokeBorder(NotchTheme.rule, lineWidth: 0.5))
            .shadow(color: .black.opacity(0.08), radius: 18, y: 6)
    }
}

/// A page: its title, a line under it, and the content below, scrolling or not.
struct HubPageHeader: View {
    let page: HubPage
    var trailing: AnyView? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(page.title)
                    .font(.plex(size: 17, weight: .semibold))
                    .foregroundColor(NotchTheme.ink)
                Text(page.subtitle)
                    .font(.plex(size: 12))
                    .foregroundColor(NotchTheme.muted)
            }
            Spacer(minLength: 0)
            if let trailing { trailing }
        }
    }
}

/// A scrolling page with the standard header and paddings.
struct HubScrollPage<Content: View>: View {
    let page: HubPage
    var trailing: AnyView? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HubPageHeader(page: page, trailing: trailing)
                content()
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.automatic)
    }
}

/// "HISTORY": the small capitals above a group.
struct HubLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.plex(size: 10.5, weight: .semibold))
            .tracking(1.2)
            .foregroundColor(NotchTheme.muted)
    }
}

/// A card on the paper: a faint fill and a hairline.
struct HubCard<Content: View>: View {
    var padding: CGFloat = 14
    var wash: Color? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous)
                .fill(wash.map { NotchTheme.wash($0) } ?? NotchTheme.faintFill))
            .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).strokeBorder(NotchTheme.faint, lineWidth: 0.5))
    }
}

/// A row of a settings card: the label on the left, the control on the right.
struct HubRow<Control: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder var control: () -> Control

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.plex(size: 12.5, weight: .medium)).foregroundColor(NotchTheme.ink)
                if let detail {
                    Text(detail)
                        .font(.plex(size: 11))
                        .foregroundColor(NotchTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            control()
        }
        .padding(.vertical, 3)
    }
}

struct HubDivider: View {
    var body: some View { Rectangle().fill(NotchTheme.faint).frame(height: 1) }
}

/// Ink (primary) or paper (secondary) button, Plex Mono.
struct HubButtonStyle: ButtonStyle {
    var primary = false
    var small = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.plex(size: small ? 11.5 : 12.5, weight: .medium))
            .foregroundColor(primary ? NotchTheme.paper : NotchTheme.ink)
            .padding(.horizontal, small ? 10 : 14)
            .frame(height: small ? 24 : 30)
            .background(RoundedRectangle(cornerRadius: NotchTheme.cornerPill, style: .continuous)
                .fill(primary ? NotchTheme.ink : NotchTheme.pill))
            .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerPill, style: .continuous)
                .strokeBorder(primary ? Color.clear : NotchTheme.rule, lineWidth: 0.5))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}

/// A small chip (a target format, an action).
struct HubChip: View {
    let title: String
    var selected = false
    var accent = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.plex(size: 11.5, weight: selected ? .semibold : .regular))
                .foregroundColor(selected && accent ? NotchTheme.paper : NotchTheme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(selected ? (accent ? NotchTheme.ink : NotchTheme.pill) : (hover ? NotchTheme.hover : NotchTheme.faintFill)))
                .overlay(Capsule().strokeBorder(selected ? NotchTheme.rule : NotchTheme.faint, lineWidth: 0.5))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// A text field drawn like the rest of the window.
struct HubField: View {
    let placeholder: String
    @Binding var text: String
    var secure = false
    var onSubmit: () -> Void = {}

    var body: some View {
        Group {
            if secure {
                SecureField(placeholder, text: $text)
            } else {
                TextField(placeholder, text: $text)
            }
        }
        .textFieldStyle(.plain)
        .font(.plex(size: 12.5))
        .foregroundColor(NotchTheme.ink)
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: NotchTheme.cornerPill, style: .continuous).fill(NotchTheme.pill))
        .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerPill, style: .continuous).strokeBorder(NotchTheme.rule, lineWidth: 0.5))
        .onSubmit(onSubmit)
    }
}

/// A coloured dot and a word: "installed", "not found".
struct HubStatusLine: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label).font(.plex(size: 12)).foregroundColor(NotchTheme.muted)
            Text(value).font(.plex(size: 12, weight: .medium)).foregroundColor(NotchTheme.ink)
        }
    }
}

/// A menu drawn as a pill: the current value and a chevron.
struct HubMenuLabel: View {
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Text(text).font(.plex(size: 11.5, weight: .medium)).foregroundColor(NotchTheme.ink)
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .semibold)).foregroundColor(NotchTheme.muted)
        }
        .padding(.horizontal, 9)
        .frame(height: 24)
        .background(Capsule().fill(NotchTheme.pill))
        .overlay(Capsule().strokeBorder(NotchTheme.rule, lineWidth: 0.5))
        .contentShape(Capsule())
    }
}

/// The hub's switches: ink on paper, small.
struct HubToggle: View {
    @Binding var on: Bool

    var body: some View {
        Toggle("", isOn: $on)
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(NotchTheme.ink)
    }
}

/// A multi-line text box on paper.
struct HubTextBox: View {
    @Binding var text: String
    var placeholder: String
    var minHeight: CGFloat = 120

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .font(.plex(size: 12.5))
                    .foregroundColor(NotchTheme.muted)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .allowsHitTesting(false)
            }
            TextEditor(text: $text)
                .font(.plex(size: 12.5))
                .foregroundColor(NotchTheme.ink)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 7).padding(.vertical, 6)
        }
        .frame(minHeight: minHeight)
        .background(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).fill(NotchTheme.pill))
        .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).strokeBorder(NotchTheme.rule, lineWidth: 0.5))
    }
}

/// Lays its children out in rows, wrapping to the next row when one is full.
struct HubWrap: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

extension NSPasteboard {
    /// Copies plain text, as the copy buttons of the window do.
    @MainActor static func copyText(_ text: String) {
        general.clearContents()
        general.setString(text, forType: .string)
    }

    /// Copies a file, so it can be pasted in the Finder or dropped in a chat.
    @MainActor static func copyFile(_ url: URL) {
        general.clearContents()
        general.writeObjects([url as NSURL])
    }
}

// MARK: - Claude and hooks status

/// What the sidebar and Settings say about `claude`.
enum HubClaudeStatus: Equatable {
    case notFound, found, loggedIn

    var word: String {
        switch self {
        case .notFound: return "not found"
        case .found:    return "not logged in"
        // What is checked is that a login is kept on this Mac, not that Claude still takes it.
        case .loggedIn: return "login found"
        }
    }

    var color: Color {
        switch self {
        case .notFound: return NotchTheme.accent
        case .found:    return NotchTheme.warn
        case .loggedIn: return NotchTheme.ok
        }
    }

    /// The one-line fix for Settings.
    var fix: String? {
        switch self {
        case .notFound: return "Install Claude Code: npm i -g @anthropic-ai/claude-code"
        case .found:    return "Run `claude /login` once in a terminal."
        case .loggedIn: return nil
        }
    }

    /// Reads the disk (fast): the binary, then the Claude Code login kept in the Keychain or in
    /// ~/.claude/.credentials.json. Only the Keychain item's attributes are read, never its data,
    /// so macOS does not ask.
    @MainActor static func current() -> HubClaudeStatus {
        guard ClaudeCLI.isAvailable else { return .notFound }
        let home = FileManager.default.homeDirectoryForCurrentUser
        if FileManager.default.fileExists(atPath: home.appendingPathComponent(".claude/.credentials.json").path) {
            return .loggedIn
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Claude Code-credentials",
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess { return .loggedIn }
        return .found
    }
}

/// The sidebar's status lines, refreshed when the window shows and every few seconds while it does.
@MainActor
final class HubStatus: ObservableObject {
    static let shared = HubStatus()
    @Published private(set) var claude: HubClaudeStatus = .notFound
    @Published private(set) var hooksInstalled = false
    @Published private(set) var hooksOutdated = false

    func refresh() {
        let c = HubClaudeStatus.current()
        if c != claude { claude = c }
        let h = HookServer.claudeHooksInstalled()
        if h != hooksInstalled { hooksInstalled = h }
        let o = HookServer.hooksNeedUpdate()
        if o != hooksOutdated { hooksOutdated = o }
    }
}
