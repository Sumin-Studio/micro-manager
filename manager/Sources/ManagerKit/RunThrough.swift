import Foundation

/// The run-through the user films. The user (12 Dec 2026): "I'm going to film content on
/// this, so I need to almost have a concept run, a content run-through that I can run
/// through", started from the settings page, so that he "can record it happening without
/// having to fake it". Each scene is the real thing: a real call rings, a real tab is
/// shut, real files are filed.
///
/// One scene can be played on its own, for a retake, or all of them one after another.
public struct RunThrough: Equatable, Sendable {
    public enum Scene: Int, CaseIterable, Sendable {
        /// "The morning ring will be really good as well": the setup call, where the day's
        /// hours and banned sites are set.
        case morningRing = 1
        /// "I'll be starting off in the desktop. I'll run, and I'll close a tab." He is at
        /// his spot. Open a banned site and he comes for it.
        case closeATab
        /// "They'll call me, and then it'll [berate] me for taking too long."
        case theCall
        /// "He keeps calling, we keep hanging up, and eventually he jumps out and he starts
        /// stamping his feet."
        case ignored
        /// "Them at my desktop, cleaning up files."
        case tidy
        /// "Them kind of smoking on the corner and then telling me to get back to work."
        case smoke

        public var title: String {
            switch self {
            case .morningRing: return "Morning ring"
            case .closeATab:   return "Close a tab"
            case .theCall:     return "The call"
            case .ignored:     return "Hang up on him"
            case .tidy:        return "Tidy up"
            case .smoke:       return "Smoke break"
            }
        }

        /// A scene that has not ended by itself after this long is given up on, so a run
        /// never hangs: nobody opened a banned site, or Claude never answered.
        public var longest: TimeInterval {
            switch self {
            case .morningRing: return 240
            case .closeATab:   return 180
            case .theCall:     return 90
            case .ignored:     return 120
            case .tidy:        return 600
            case .smoke:       return 40
            }
        }
    }

    public private(set) var scene: Scene
    /// The scenes after this one follow by themselves.
    public let all: Bool

    public init(from scene: Scene, all: Bool) {
        self.scene = scene
        self.all = all
    }

    /// The scene on now is over. Returns the next one to play, or nil when the run is done.
    public mutating func over() -> Scene? {
        guard all, let next = Scene(rawValue: scene.rawValue + 1) else { return nil }
        scene = next
        return next
    }

    /// The scene where you keep hanging up on him. In a real day nobody says no to him: a
    /// ring you decline is picked up anyway. Here the red button really hangs up, and so
    /// does letting it ring out.
    public struct Ignored: Equatable, Sendable {
        public enum Next: Equatable, Sendable {
            case ringsAgain
            /// He has had enough: out of the notch, stamping.
            case comesOut
        }

        /// How many rings you get to hang up on.
        public static let rings = 3
        /// Each ring lasts this long, so there is time to reach the red button.
        public static let ringsFor: TimeInterval = 6
        /// From one hang-up to the next ring.
        public static let beat: TimeInterval = 1.2

        /// Which ring is on, or next: the first is 1.
        public private(set) var ring = 1

        public init() {}

        /// You hung up, or let it ring out.
        public mutating func hungUpOn() -> Next {
            guard ring < Self.rings else { return .comesOut }
            ring += 1
            return .ringsAgain
        }
    }

    /// How long he smokes at his spot before he speaks, in the last scene.
    public static let smokesFor: TimeInterval = 8
    /// Before a scene starts: after the settings page's call has folded away, and between
    /// two scenes of a whole run.
    public static let pause: TimeInterval = 2
    /// Between two of his lines on the call, so each can be read.
    public static let betweenLines: TimeInterval = 1.7
}
