import AppKit

/// How the character looks. For now it is a plain red circle.
/// Simon's sprite sheet plugs in here later (one PNG plus a small JSON file
/// that names each pose). Nothing else in the app knows what he looks like.
final class Sprite: NSView {
    /// Size on screen, in points.
    static let size = CGSize(width: 48, height: 48)

    private let red = NSColor(srgbRed: 0.93, green: 0.11, blue: 0.14, alpha: 1)

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ dirtyRect: NSRect) {
        red.setFill()
        NSBezierPath(ovalIn: bounds).fill()
    }

    /// True if the point (in this view's own coordinates) is on the character.
    /// Clicks anywhere else go through to whatever is underneath.
    func covers(_ point: NSPoint) -> Bool {
        let radius = bounds.width / 2
        return hypot(point.x - bounds.midX, point.y - bounds.midY) <= radius
    }

    /// What he is doing. These are the poses the sprite sheet will have.
    /// The red circle only shows one of them: it pulses while he thinks.
    enum Pose { case idle, listen, think, walk, grab, carry, drop, bow }

    var pose = Pose.idle {
        didSet { isBusy = pose == .think }
    }

    /// The sprites face right. Walking left will flip them.
    var facesLeft = false

    private var isBusy = false {
        didSet {
            guard isBusy != oldValue else { return }
            if isBusy {
                let pulse = CABasicAnimation(keyPath: "opacity")
                pulse.fromValue = 1
                pulse.toValue = 0.35
                pulse.duration = 0.55
                pulse.autoreverses = true
                pulse.repeatCount = .infinity
                layer?.add(pulse, forKey: "busy")
            } else {
                layer?.removeAnimation(forKey: "busy")
            }
        }
    }
}
