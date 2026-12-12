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
    /// The character. Named for the sprite sheet it started as.
    let sprite: CharacterView
    let box = TextBox()
    private(set) var dock: Dock?
    /// His spot on the Dock: the frame of his view when he is at home.
    private(set) var home = NSRect.zero
    /// The line he stands on: the top of the Dock, in the window's coordinates. With a
    /// full-screen app in front there is no Dock, and it is the bottom of the screen.
    private(set) var floor: CGFloat = 0
    /// Where the Dock's right end was when it was last there, so he stays under it when a
    /// full-screen app takes the Dock away.
    private var dockEnd: CGFloat?
    /// The line moved while he was standing on it at home (a full-screen app came to the
    /// front, or left). Called in place of putting him straight on the new line, with the
    /// frame he had, so whoever runs him can drop him onto it.
    var onFloorMoved: ((NSRect) -> Void)?
    /// The name in his right-click menu.
    private let appName: String
    /// True while he is out walking. His home spot still follows the Dock, but he is not pulled back to it.
    var isAway = false
    /// True while the manager has him out on a window: the box sits beside him, not by the Dock.
    var boxFollowsHim = false
    private var monitors: [Any] = []

    /// The right-click menu's "put it back".
    var onPutBack: (() -> Void)?
    /// A click on him.
    var onClick: (() -> Void)?
    /// How many files the last tidy moved. 0 means nothing to put back.
    var lastTidyCount: () -> Int = { 0 }

    init(character: CharacterView? = nil, appName: String = "Octopus") {
        sprite = character ?? RedCircle()
        self.appName = appName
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
        // On every Space, full-screen apps too. There is no Dock there, so he stands on the
        // bottom of the screen (`place`).
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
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
        menu.addItem(withTitle: "Quit \(appName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        sprite.menu = menu
        // A click on him. Clicks only reach the stage while the pointer is over him or his box.
        sprite.addGestureRecognizer(NSClickGestureRecognizer(target: self, action: #selector(clicked)))

        // Re-place when the screen or the Dock size changes.
        NotificationCenter.default.addObserver(
            self, selector: #selector(place),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        // Going to another Space, or an app going full screen, takes the Dock away or
        // brings it back. Looked at again a moment later, once the slide has finished.
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(spaceChanged),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil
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

    @objc private func clicked() { onClick?() }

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
        sprite.stageChanged(showing: true)
    }

    func disappear() {
        box.isHidden = true
        window.orderOut(nil)
        sprite.stageChanged(showing: false)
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

    @objc private func spaceChanged() {
        place()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            MainActor.assumeIsolated { self?.place() }
        }
    }

    /// Fit the window to the main screen and stand him on the Dock.
    @objc func place() {
        guard let screen = NSScreen.screens.first else { return }
        var found = Dock.find(on: screen)
        if found.source != .corner { dockEnd = found.rightEnd }
        // A full-screen app in front: nothing to stand on but the bottom of the screen,
        // straight under where he stands on the Dock.
        if Dock.isCovered(screen) {
            found = Dock(top: screen.frame.minY, rightEnd: dockEnd ?? found.rightEnd, source: .gone)
        }
        let before = home
        if found != dock || window.frame != screen.frame {
            dock = found
            // The stage is always exactly the size of the screen.
            window.minSize = screen.frame.size
            window.maxSize = screen.frame.size
            window.setFrame(screen.frame, display: true)
            // His body, not his whole view, stands on the Dock at its right end.
            let size = sprite.size, body = sprite.bodyRect
            floor = found.top - screen.frame.minY
            home = NSRect(
                x: found.rightEnd - body.maxX - screen.frame.minX,
                y: floor - body.minY,
                width: size.width,
                height: size.height
            )
        }
        if !isAway {
            // At home with the line gone from under him, or back: he is dropped onto the
            // new one, not just put there.
            let moved = window.isVisible && before != .zero && before.size == home.size
                && abs(before.minY - home.minY) > 1 && sprite.frame == before
            if moved, let onFloorMoved { onFloorMoved(before) } else { sprite.frame = home }
        }
        placeBox()
    }

    /// The box sits just left of him, resting a little above the Dock.
    func placeBox() {
        let size = box.wantedSize
        let body = sprite.bodyRect
        if boxFollowsHim {
            // Beside him wherever he stands: on his left, or on his right when there is no room.
            let him = sprite.frame
            let gap = DeskStyle.current.boxGap
            var x = him.minX + body.minX - gap - size.width
            if x < 8 { x = him.minX + body.maxX + gap }
            box.frame = NSRect(x: x, y: him.minY + body.midY - size.height / 2, width: size.width, height: size.height)
            updateMouse()
            return
        }
        let lift = max(0, (body.height - size.height) / 2)
        box.frame = NSRect(
            x: max(8, home.minX + body.minX - DeskStyle.current.boxGap - size.width),
            y: floor + lift,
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
