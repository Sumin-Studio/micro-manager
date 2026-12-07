import AppKit
import SwiftUI

/// What you can say back to him.
enum ManagerAnswer: String, CaseIterable {
    case fiveMore, thisIsWork, blockIt, reopen
    /// About the Desktop: leave the mess, or file it without waiting for the count.
    case leaveIt, doItNow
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

/// Placeholder look: a paper card with his words and the answers. All of it from NotchTheme.
struct BubbleView: View {
    @ObservedObject var model: BubbleModel

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(model.line)
                .font(.plex(size: 12.5, weight: .medium))
                .foregroundColor(NotchTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !model.buttons.isEmpty {
                // Three answers do not fit on one line: they wrap.
                HubWrap(spacing: 6) {
                    ForEach(model.buttons) { button in
                        Button(button.title) { model.onAnswer(button.answer) }
                            .buttonStyle(HubButtonStyle(small: true))
                    }
                }
            }
        }
        .padding(12)
        .frame(width: ManagerBubble.width, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).fill(NotchTheme.paper))
        .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).strokeBorder(NotchTheme.rule, lineWidth: 0.5))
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
        panel.hasShadow = true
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
