import AppKit

/// A panel that can take typing without making Octopus the app in front.
final class StagePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// The stage: one see-through window the size of the screen, floating just
/// above the Dock. It holds the character and his text box. Clicks pass
/// through everywhere except on those two. Hidden until he is summoned.
@MainActor
final class Stage: NSObject, NSMenuDelegate {
    let window: StagePanel
    let sprite = Sprite()
    let box = TextBox()
    private(set) var dock: Dock?
    /// His spot on the Dock.
    private(set) var home = NSRect.zero
    /// True while he is out walking. His home spot still follows the Dock, but he is not pulled back to it.
    var isAway = false
    private var monitors: [Any] = []

    /// The right-click menu's "put it back".
    var onPutBack: (() -> Void)?
    /// How many files the last tidy moved. 0 means nothing to put back.
    var lastTidyCount: () -> Int = { 0 }

    override init() {
        window = StagePanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()

        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)
        // On every normal Space, but not over full-screen apps (no Dock there).
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.becomesKeyOnlyIfNeeded = false

        let content = NSView()
        content.addSubview(sprite)
        content.addSubview(box)
        window.contentView = content
        box.isHidden = true
        box.onResize = { [weak self] in self?.placeBox() }

        // Right-click on the character.
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        putBackItem.target = self
        trashItem.target = self
        menu.addItem(putBackItem)
        menu.addItem(trashItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Octopus", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        sprite.menu = menu

        // Re-place when the screen or the Dock size changes.
        NotificationCenter.default.addObserver(
            self, selector: #selector(place),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        // The Dock also grows and shrinks as apps open and close, with no
        // notice from macOS. A slow check keeps him at the right end.
        Timer.scheduledTimer(timeInterval: 2, target: self, selector: #selector(place), userInfo: nil, repeats: true)

        // Turn clicks on only while the mouse is over him or his box.
        let moved: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: moved, handler: { [weak self] _ in
            self?.updateMouse()
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: moved, handler: { [weak self] event in
            self?.updateMouse()
            return event
        }) { monitors.append(local) }
    }

    // MARK: Menu

    private let putBackItem = NSMenuItem(title: "Put it back", action: #selector(putBack), keyEquivalent: "")

    /// Without Accessibility his spot is a guess and can be a couple of icons
    /// off. This item asks macOS for it. It hides once it is allowed.
    private let trashItem = NSMenuItem(
        title: "Stand right by the Trash (asks for Accessibility)",
        action: #selector(askToSeeTrash), keyEquivalent: ""
    )

    @objc private func putBack() { onPutBack?() }

    @objc private func askToSeeTrash() { Dock.askToSeeTrash() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let count = lastTidyCount()
        putBackItem.title = count == 0 ? "Nothing to put back" : "Put back the last tidy (\(count))"
        putBackItem.isEnabled = count > 0
        trashItem.isHidden = Dock.canSeeTrash
    }

    // MARK: Show and hide

    var isShowing: Bool { window.isVisible }

    func appear() {
        place()
        window.orderFrontRegardless()
    }

    func disappear() {
        box.isHidden = true
        window.orderOut(nil)
    }

    /// Send typing to the text box.
    func takeKeys() {
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(box.field)
    }

    /// Hand typing back to the app the user was in.
    func giveKeysBack() {
        guard window.isKeyWindow else { return }
        window.makeFirstResponder(nil)
        window.orderOut(nil)
        window.orderFrontRegardless()
    }

    // MARK: Places

    /// Fit the window to the main screen and stand him on the Dock.
    @objc func place() {
        guard let screen = NSScreen.screens.first else { return }
        let found = Dock.find(on: screen)
        if found != dock || window.frame != screen.frame {
            dock = found
            // The stage is always exactly the size of the screen.
            window.minSize = screen.frame.size
            window.maxSize = screen.frame.size
            window.setFrame(screen.frame, display: true)
            home = NSRect(
                x: found.rightEnd - Sprite.size.width - screen.frame.minX,
                y: found.top - screen.frame.minY,
                width: Sprite.size.width,
                height: Sprite.size.height
            )
        }
        if !isAway { sprite.frame = home }
        placeBox()
    }

    /// The box sits just left of him, resting a little above the Dock.
    private func placeBox() {
        let size = box.wantedSize
        let lift = max(0, (home.height - size.height) / 2)
        box.frame = NSRect(
            x: max(8, home.minX - 10 - size.width),
            y: home.minY + lift,
            width: size.width,
            height: size.height
        )
        updateMouse()
    }

    /// True if a click at this screen point should land on him or his box.
    func wantsMouse(at screenPoint: NSPoint) -> Bool {
        guard window.isVisible else { return false }
        let inWindow = window.convertPoint(fromScreen: screenPoint)
        if !box.isHidden, box.frame.contains(inWindow) { return true }
        return sprite.covers(sprite.convert(inWindow, from: nil))
    }

    private func updateMouse() {
        let over = wantsMouse(at: NSEvent.mouseLocation)
        if window.ignoresMouseEvents == over {
            window.ignoresMouseEvents = !over
        }
    }
}
