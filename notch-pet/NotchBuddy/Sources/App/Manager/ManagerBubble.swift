import AppKit
import SwiftUI

/// What you can say back to him.
enum ManagerAnswer: String, CaseIterable {
    case fiveMore, thisIsWork, blockIt, reopen
    /// About the Desktop: leave the mess, or file it without waiting for the count.
    case leaveIt, doItNow

    /// The icon beside it on a tab.
    var symbol: String {
        switch self {
        case .fiveMore:   return "clock.fill"
        case .thisIsWork: return "briefcase.fill"
        case .blockIt:    return "hand.raised.fill"
        case .reopen:     return "arrow.uturn.backward"
        case .leaveIt:    return "hand.wave.fill"
        case .doItNow:    return "bolt.fill"
        }
    }
}

struct BubbleButton: Identifiable, Equatable {
    let answer: ManagerAnswer
    let title: String
    var id: String { answer.rawValue }
}

@MainActor
final class BubbleModel: ObservableObject {
    @Published var line = ""
    @Published var buttons: [BubbleButton] = []
    var onAnswer: (ManagerAnswer) -> Void = { _ in }
}

/// His words under the notch, on their own with no box behind them (Simon: "when it's speaking
/// no BG u just text on bg"), and your answers as round-ended buttons under them, as his call's
/// chat has them. A soft dark shadow keeps the words readable on whatever is behind. All of it
/// from NotchTheme.
struct BubbleView: View {
    @ObservedObject var model: BubbleModel

    var body: some View {
        VStack(spacing: 10) {
            Text(model.line)
                .font(NotchTheme.meetSay)
                .foregroundColor(NotchTheme.meetInk)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .meetLegible()
            if !model.buttons.isEmpty {
                MeetAnswers(replies: model.buttons, centred: true, choose: { model.onAnswer($0.answer) })
            }
        }
        .frame(width: ManagerBubble.width)
        // Room for the shadows inside the panel, which has none of its own.
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
    }
}

/// Your answers, as a video call's buttons: round-ended, the first in blue and the rest grey,
/// words only, as the desk box draws them. They go onto a second row if they will not fit in one.
struct MeetAnswers: View {
    let replies: [BubbleButton]
    var centred = false
    let choose: (BubbleButton) -> Void

    var body: some View {
        MeetWrap(spacing: 6, centred: centred) {
            ForEach(Array(replies.enumerated()), id: \.element.id) { place, reply in
                let first = place == 0
                Button { choose(reply) } label: {
                    Text(reply.title)
                    .font(NotchTheme.meetButton)
                    .foregroundColor(first ? NotchTheme.meetBlueInk : NotchTheme.meetInk)
                    .lineLimit(1)
                    .padding(.horizontal, 13)
                    .frame(height: NotchTheme.meetAnswerHeight)
                    .background(Capsule(style: .continuous).fill(first ? NotchTheme.meetBlue : NotchTheme.meetTile))
                    .shadow(color: NotchTheme.meetShadeSoft, radius: 3, y: 1)
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(MeetPressStyle())
            }
        }
    }
}

/// Lays things out in rows, as many to a row as fit, from the left or centred.
struct MeetWrap: Layout {
    var spacing: CGFloat = 6
    var centred = false

    private func rows(_ subviews: Subviews, width: CGFloat) -> [[(index: Int, size: CGSize)]] {
        var rows: [[(index: Int, size: CGSize)]] = [[]]
        var x: CGFloat = 0
        for (index, view) in subviews.enumerated() {
            var size = view.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if !rows[rows.count - 1].isEmpty, x + size.width > width {
                rows.append([])
                x = 0
            }
            rows[rows.count - 1].append((index, size))
            x += size.width + spacing
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = rows(subviews, width: width)
        let widest = rows.map { row in row.map(\.size.width).reduce(0, +) + spacing * CGFloat(max(0, row.count - 1)) }.max() ?? 0
        let height = rows.map { $0.map(\.size.height).max() ?? 0 }.reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: proposal.width ?? widest, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            let used = row.map(\.size.width).reduce(0, +) + spacing * CGFloat(max(0, row.count - 1))
            var x = centred ? bounds.minX + (bounds.width - used) / 2 : bounds.minX
            let tall = row.map(\.size.height).max() ?? 0
            for item in row {
                subviews[item.index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(item.size))
                x += item.size.width + spacing
            }
            y += tall + spacing
        }
    }
}

// The chrome parts below (the pane with its tab bar) are not used while the call and his words
// take the video call look. They stay for when the designed look comes back.

/// A pane with words (or the chat) on top and your answers as its tab bar along the bottom.
struct ChromeTabbedPane<Content: View>: View {
    let replies: [BubbleButton]
    let choose: (BubbleButton) -> Void
    var corner: CGFloat = NotchTheme.cornerBubble
    var lift: CGFloat = 0
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        VStack(spacing: 0) {
            content
            if !replies.isEmpty {
                ChromeTabs(replies: replies, choose: choose)
                    .transition(.opacity)
            }
        }
        .background(ChromePane(corner: corner, tray: replies.isEmpty ? 0 : ChromeTabs.height, edged: false))
        // The first tab's tongue reaches past the edge and is cut by it; the line goes on top.
        .clipShape(shape)
        .overlay(shape.stroke(NotchTheme.chromeEdge, lineWidth: NotchTheme.chromeLine))
        .background(shape.fill(NotchTheme.chromePanel).shadow(color: lift > 0 ? NotchTheme.chromeShadow : .clear,
                                                               radius: lift, y: lift * 0.4))
    }
}

/// Your answers, as the post's tab bar: they sit in the pane's sunk tray with thin lines between
/// them, and the picked one is a tongue cut out of the pane above, its words in the teal accent.
/// The tongue rests on the first answer and goes to whichever one the mouse is on.
/// If the answers will not fit, the words get smaller, and then only the first keeps its words.
struct ChromeTabs: View {
    let replies: [BubbleButton]
    let choose: (BubbleButton) -> Void

    /// How tall the tray is: the tabs, the room over them that the tongue reaches up through,
    /// and the tray left showing under it.
    static let height: CGFloat = rise + row + below
    static let rise: CGFloat = 4
    static let row: CGFloat = 32
    static let below: CGFloat = 6
    /// Less than the tongue's curve, so the first tab's tongue runs into the pane's edge.
    static let side: CGFloat = 10

    @State private var hovered: String?
    @Namespace private var tongue

    private var picked: String? { hovered ?? replies.first?.id }

    private enum Fit { case full, small, icons }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(.full)
            row(.small)
            row(.icons)
        }
        .padding(.horizontal, Self.side)
        .padding(.top, Self.rise)
        .padding(.bottom, Self.below)
        .frame(height: Self.height)
    }

    private func row(_ fit: Fit) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(replies.enumerated()), id: \.element.id) { place, reply in
                if place > 0 {
                    // A thin line between two tabs, never beside the tongue.
                    Rectangle()
                        .fill(NotchTheme.chromeDivider)
                        .frame(width: 1, height: 16)
                        .opacity(reply.id == picked || replies[place - 1].id == picked ? 0 : 1)
                }
                tab(reply, words: fit != .icons || place == 0, small: fit == .small, fit: fit)
            }
            Spacer(minLength: 0)
        }
        .frame(height: Self.row)
    }

    private func tab(_ reply: BubbleButton, words: Bool, small: Bool, fit: Fit) -> some View {
        let isPicked = reply.id == picked
        return Button { choose(reply) } label: {
            HStack(spacing: 5) {
                Image(systemName: reply.answer.symbol)
                    .font(NotchTheme.chromeIcon(small ? 11 : 12))
                if words { Text(reply.title) }
            }
            .font(small ? NotchTheme.chromeTabSmall : NotchTheme.chromeTab)
            .foregroundColor(isPicked ? NotchTheme.chromeAccent : NotchTheme.chromeTabInk)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, small ? 9 : 13)
            .frame(height: Self.row)
            .background(alignment: .top) {
                if isPicked {
                    ChromeTongue()
                        .padding(.horizontal, -ChromeTongue.flare)
                        .padding(.top, -Self.rise)
                        .matchedGeometryEffect(id: "tongue-\(fit)", in: tongue)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(ChromeTabPress())
        .help(words ? "" : reply.title)
        .onHover { inside in
            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                if inside { hovered = reply.id } else if hovered == reply.id { hovered = nil }
            }
        }
    }
}

/// A tab sinks a little when pressed. Its hover is the tongue coming to it.
private struct ChromeTabPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// A click on a button lands the first time, even though the panel never becomes the window in front.
private final class BubbleHostingView: NSHostingView<BubbleView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// What he says, in a small card under the notch. It never takes the keyboard and never
/// brings this app to the front.
@MainActor
final class ManagerBubble {
    static let width: CGFloat = 330

    private let model = BubbleModel()
    private var panel: NSPanel?
    private var hosting: BubbleHostingView?
    private var turn = 0

    var onAnswer: (ManagerAnswer) -> Void {
        get { model.onAnswer }
        set { model.onAnswer = newValue }
    }

    /// Show a line. With `seconds` it goes away by itself, otherwise it stays until the next line or `hide()`.
    func show(_ line: String, buttons: [BubbleButton] = [], for seconds: TimeInterval? = nil) {
        model.line = line
        model.buttons = buttons
        let panel = self.panel ?? make()
        place(panel)
        panel.orderFrontRegardless()
        // SwiftUI sizes the card a moment after the words change.
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.place(panel) }
        }
        turn += 1
        let mine = turn
        guard let seconds else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.turn == mine else { return }
                self.hide()
            }
        }
    }

    func hide() {
        turn += 1
        panel?.orderOut(nil)
    }

    var isShowing: Bool { panel?.isVisible ?? false }

    private func make() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // No box: his words and the answers carry their own soft shadows, drawn in the view.
        panel.hasShadow = false
        // Above the island (the main menu's level + 3), so an open island never hides what he says.
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 5)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        let hosting = BubbleHostingView(rootView: BubbleView(model: model))
        panel.contentView = hosting
        self.panel = panel
        self.hosting = hosting
        return panel
    }

    /// Centred under the notch (or under the menu bar on a screen without one).
    private func place(_ panel: NSPanel) {
        guard let screen = NSScreen.screens.first, let hosting else { return }
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.fittingSize
        let top = screen.frame.maxY - max(screen.safeAreaInsets.top, 30) - 10
        panel.setFrame(NSRect(x: screen.frame.midX - size.width / 2, y: top - size.height, width: size.width, height: size.height), display: true)
    }
}
