import SwiftUI

/// The left column: the avatar and the name, the pages, and two status lines at the bottom.
struct HubSidebar: View {
    @ObservedObject var router: HubRouter
    @ObservedObject private var status = HubStatus.shared
    @Environment(\.hubVisible) private var visible
    @Namespace private var pillSpace

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                IdleAvatarView(colorHex: "#F5F6F8", active: visible)
                    .frame(width: 40, height: 40)
                Text(verbatim: "Meow-ager")
                    .font(.plex(size: 14, weight: .semibold))
                    .foregroundColor(NotchTheme.ink)
            }
            .padding(.horizontal, 10)
            // Below the window's traffic lights.
            .padding(.top, 44)
            .padding(.bottom, 22)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(HubPage.shown) { page in
                    HubSidebarItem(page: page, selected: router.page == page, namespace: pillSpace) {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.76)) { router.page = page }
                    }
                }
            }

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 4) {
                HubStatusLine(label: "claude:", value: status.claude.word, color: status.claude.color)
                if Features.agents {
                    HubStatusLine(label: "hooks:", value: status.hooksInstalled ? (status.hooksOutdated ? "outdated" : "installed") : "not installed",
                                  color: status.hooksInstalled ? (status.hooksOutdated ? NotchTheme.warn : NotchTheme.ok) : NotchTheme.muted)
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 12)
        .frame(width: 220)
        .frame(maxHeight: .infinity)
        .onAppear { status.refresh() }
        .onReceive(Timer.publish(every: 5, on: .main, in: .common).autoconnect()) { _ in
            if visible { status.refresh() }
        }
    }
}

private struct HubSidebarItem: View {
    let page: HubPage
    let selected: Bool
    let namespace: Namespace.ID
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(page.title)
                .font(.plex(size: 12.5, weight: selected ? .medium : .regular))
                .foregroundColor(selected ? NotchTheme.ink : NotchTheme.inkSoft)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 30)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: NotchTheme.cornerPill, style: .continuous)
                            .fill(NotchTheme.pill)
                            .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerPill, style: .continuous)
                                .strokeBorder(NotchTheme.rule, lineWidth: 0.5))
                            .matchedGeometryEffect(id: "pill", in: namespace)
                    } else if hover {
                        RoundedRectangle(cornerRadius: NotchTheme.cornerPill, style: .continuous).fill(NotchTheme.hover)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}
