import AppKit

/// How the character looks on the desk. The stage, the walk and the text box only
/// know this much about him, so the look can be swapped without touching them.
///
/// Stand-alone he is `RedCircle`. Inside Micro Manager the app hands over its own
/// subclass, which draws the same avatar as the notch.
open class CharacterView: NSView {
    /// What he is doing. One animation per pose is what a finished character needs.
    public enum Pose: Sendable {
        case idle, listen, think, walk, grab, carry, drop, bow
        /// The manager's: coming over, telling you off, shutting the tab.
        case march, scold, close
        /// The manager's: dropping out of the notch, springing back up into it.
        case emerge, retreat
        /// The manager's calm visits: walking the floor, looking at your window, arms
        /// crossed after a close, "I'm watching you", holding up the report card.
        case stroll, watch, wait, point, present
    }

    /// Size of the whole view on screen, in points.
    open var size: CGSize { CGSize(width: 48, height: 48) }

    /// Where his body is inside the view, for a view of `size`. His feet are its
    /// bottom edge, so that is the part that stands on the Dock.
    open var bodyRect: NSRect { NSRect(origin: .zero, size: size) }

    open var pose = Pose.idle

    /// He faces right. Walking left flips him.
    open var facesLeft = false

    /// True if the point (in this view's own coordinates) is on the character.
    /// Clicks anywhere else go through to whatever is underneath.
    open func covers(_ point: NSPoint) -> Bool {
        let body = bodyRect
        guard body.width > 0, body.height > 0 else { return false }
        let x = (point.x - body.midX) / (body.width / 2)
        let y = (point.y - body.midY) / (body.height / 2)
        return x * x + y * y <= 1
    }

    /// The stage came on screen or went away. Stop animating while it is away.
    open func stageChanged(showing: Bool) {}
}

/// The stand-in: a plain red circle. It only shows one pose: it pulses while he thinks.
public final class RedCircle: CharacterView {
    public override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    public required init?(coder: NSCoder) { fatalError("not used") }

    public override func draw(_ dirtyRect: NSRect) {
        DeskStyle.current.standInBody.setFill()
        NSBezierPath(ovalIn: bounds).fill()
    }

    public override var pose: Pose {
        didSet { isBusy = pose == .think }
    }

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
