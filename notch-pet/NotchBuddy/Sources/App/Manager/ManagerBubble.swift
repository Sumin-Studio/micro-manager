import AppKit
import ManagerKit
import SwiftUI

/// What you can say back to him.
enum ManagerAnswer: String, CaseIterable {
    case fiveMore, thisIsWork, blockIt, reopen
    /// "I quit": you are done working for today, and he stops watching.
    case quit
    /// About the Desktop: leave the mess, or file it without waiting for the count.
    case leaveIt, doItNow
    /// A pick from a list he gave, by its place: the setup call's answers and the call you
    /// ask for. What each one means is up to whoever gave the list (`ManagerHost.picked`).
    case pick1, pick2, pick3, pick4

    /// The pick for a place in a list, counted from 0.
    static func pick(_ place: Int) -> ManagerAnswer {
        [.pick1, .pick2, .pick3, .pick4][min(max(place, 0), 3)]
    }

    /// Its place in the list, counted from 0. nil for an answer that is not a pick.
    var place: Int? {
        switch self {
        case .pick1: return 0
        case .pick2: return 1
        case .pick3: return 2
        case .pick4: return 3
        default:     return nil
        }
    }

    /// The icon beside it on a tab.
    var symbol: String {
        switch self {
        case .fiveMore:   return "clock.fill"
        case .thisIsWork: return "briefcase.fill"
        case .blockIt:    return "hand.raised.fill"
        case .reopen:     return "arrow.uturn.backward"
        case .quit:       return "moon.fill"
        case .leaveIt:    return "hand.wave.fill"
        case .doItNow:    return "bolt.fill"
        case .pick1, .pick2, .pick3, .pick4: return "chevron.right"
        }
    }
}

struct BubbleButton: Identifiable, Equatable {
    let answer: ManagerAnswer
    let title: String
    var id: String { answer.rawValue }

    /// What you said, as it shows on your side of a call's chat. A pick says its own title.
    var said: String { answer.place == nil ? answer.yourWords : title + "." }

    /// A list of picks, in order.
    static func picks(_ titles: [String]) -> [BubbleButton] {
        titles.prefix(4).enumerated().map { BubbleButton(answer: .pick($0.offset), title: $0.element) }
    }
}

@MainActor
final class BubbleModel: ObservableObject {
    @Published var line = ""
    @Published var buttons: [BubbleButton] = []
    var onAnswer: (ManagerAnswer) -> Void = { _ in }
}

/// His words under the notch, in his cosy speech bubble (Simon's Figma "Speech bubble"): soft
/// cream, his name tag on its corner, and when you can answer, the coral arrow and your answers
/// in a cream card hanging off its bottom right. All of it from the cosy system in NotchTheme.
struct BubbleView: View {
    @ObservedObject var model: BubbleModel
    /// How far the answers' card hangs past the bubble's right edge, and up into it.
    static let cardOut: CGFloat = 23
    static let cardUp: CGFloat = 8

    var body: some View {
        VStack(alignment: .trailing, spacing: -Self.cardUp) {
            CosySpeechBubble(line: model.line, name: Lines.caller, more: !model.buttons.isEmpty, width: ManagerBubble.width)
                .padding(.horizontal, Self.cardOut)
            if !model.buttons.isEmpty {
                CosyChoices(replies: model.buttons, choose: { model.onAnswer($0.answer) })
                    .transition(.opacity)
            }
        }
        // Room for the name tag above and the soft shadows round it, inside the panel, which
        // draws no shadow of its own.
        .padding(.top, 22)
        .padding(.horizontal, 6)
        .padding(.bottom, 12)
    }
}

/// Your answers, as a cosy dialogue's choices: a cream card, one answer to a line, and a coral
/// pointer by the picked one (the first, or the one under the mouse), whose words go dark.
struct CosyChoices: View {
    let replies: [BubbleButton]
    let choose: (BubbleButton) -> Void
    /// On its cream card, as under the notch and on the desk. In the call, where the chat is
    /// its card already, the pointer and the words alone (the user: "without bg the border").
    var card = true
    @State private var hovered: String?

    private var picked: String? { hovered ?? replies.first?.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(replies) { reply in
                let isPicked = reply.id == picked
                Button { choose(reply) } label: {
                    HStack(spacing: Cosy.Space.choiceGap) {
                        CosyPointer()
                            .fill(Cosy.Colour.mark)
                            .frame(width: Cosy.Size.pointer.width, height: Cosy.Size.pointer.height)
                            .opacity(isPicked ? 1 : 0)
                            .offset(x: isPicked ? 0 : -3)
                        Text(reply.title)
                            .font(Cosy.Words.line)
                            .foregroundColor(isPicked ? Cosy.Colour.ink : Cosy.Colour.inkSoft)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .padding(card ? Cosy.Space.choicePad : Cosy.Space.choicePadPlain)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(CosyChoicePress())
                .onHover { inside in
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                        if inside { hovered = reply.id } else if hovered == reply.id { hovered = nil }
                    }
                }
            }
        }
        .padding(card ? Cosy.Space.choicesPad : EdgeInsets())
        .fixedSize()
        .background {
            if card {
                let shape = RoundedRectangle(cornerRadius: Cosy.Corner.choices, style: Cosy.Corner.bubbleStyle)
                CosyDrop(shape: shape, shadow: Cosy.Effect.bubbleDrop)
                shape.fill(Cosy.Colour.bubble)
            }
        }
    }
}

/// An answer nudges along when pressed.
private struct CosyChoicePress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(x: configuration.isPressed ? 2 : 0)
            .opacity(configuration.isPressed ? 0.8 : 1)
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
    static let width: CGFloat = 340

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
        // The bubble and the answers' card draw their own soft shadows.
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
