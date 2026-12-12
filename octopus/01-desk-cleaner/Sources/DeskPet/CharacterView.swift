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
        /// The manager's: he has seen something he does not like. The side-eye, standing
        /// where he is, with nothing said.
        case suspect
        /// What he stood on has gone from under him (a full-screen app took the Dock away):
        /// a surprised look for a moment, before he drops.
        case startle
    }

    /// Size of the whole view on screen, in points.
    open var size: CGSize { CGSize(width: 48, height: 48) }

    /// Where his body is inside the view, for a view of `size`. His feet are its
    /// bottom edge, so that is the part that stands on the Dock.
    open var bodyRect: NSRect { NSRect(origin: .zero, size: size) }

    open var pose = Pose.idle

    /// He faces right. Walking left flips him.
    open var facesLeft = false

    /// Where he holds a thing he carries, in this view's own points: the space between
    /// his paws, as wide as he holds them apart and as tall as that gap is when he faces
    /// you. nil: he has no paws to hold it with, so it rides on his head.
    open var hold: NSRect? { nil }

    /// How fast he walks and marches, in points a second, and how high he hops every 48
    /// points of a walk. The stand-in scoots and hops; a character with legs can go at a
    /// pace that suits his steps, with no hop on top of his own walk.
    open var walkSpeed: CGFloat { 520 }
    open var marchSpeed: CGFloat { 760 }
    open var hopHeight: CGFloat { 7 }

    /// Where his paw comes down when he bonks something, in this view's own points. The
    /// manager sends him to a window's close button: he stands so his paw lands on it.
    /// nil: his middle goes there.
    open var slamSpot: NSPoint? { nil }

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
