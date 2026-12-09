import Foundation

/// The clip list that comes out of Blender next to the model (`avatar.clips.json`).
///
/// A USD file holds one animation for a skeleton. So the export lays every animation end
/// to end on one timeline, and this says where each one starts and ends, in frames.
public struct ClipSheet: Codable, Equatable, Sendable {
    public struct Span: Codable, Equatable, Sendable {
        public var start: Int
        public var end: Int
        /// The frames where something lands in this clip, by kind, on the same timeline as
        /// `start` and `end`: {"hit": [314]}. A "hit" is a big one (a slam), a "tap" a light
        /// one (a stomp, a jab). They come from pose markers on the action in Blender.
        public var marks: [String: [Int]]?
        public init(start: Int, end: Int, marks: [String: [Int]]? = nil) {
            self.start = start
            self.end = end
            self.marks = marks
        }
    }

    /// One moment in a clip where something lands.
    public struct Mark: Equatable, Sendable {
        public var kind: String
        /// Seconds from the clip's start, as it was animated.
        public var at: Double
        /// The same, as a share of the clip: 0 at its start, 1 at its end.
        public var share: Double
    }

    public var version: Int
    public var fps: Double
    /// The timeline's first and last frame.
    public var first: Int
    public var last: Int
    public var clips: [String: Span]
    /// Where it came from, to show on the Avatar page.
    public var source: String?
    public var blender: String?
    public var exported: String?

    public init(fps: Double, first: Int, last: Int, clips: [String: Span]) {
        version = 1
        self.fps = fps
        self.first = first
        self.last = last
        self.clips = clips
    }

    public init(data: Data) throws {
        self = try JSONDecoder().decode(ClipSheet.self, from: data)
    }

    /// `octopus.usdz` has its list in `octopus.clips.json`, in the same folder.
    public static func url(beside model: URL) -> URL {
        model.deletingPathExtension().appendingPathExtension("clips.json")
    }

    /// Where a clip is on the timeline, in seconds from its start.
    public func seconds(of name: String) -> ClosedRange<Double>? {
        guard let span = clips[name], fps > 0, span.end > span.start else { return nil }
        return (Double(span.start - first) / fps)...(Double(span.end - first) / fps)
    }

    /// Where things land in a clip, in order. Empty when the clip has no marks.
    public func marks(of name: String) -> [Mark] {
        guard let span = clips[name], fps > 0, span.end > span.start else { return [] }
        var found: [Mark] = []
        for (kind, frames) in span.marks ?? [:] {
            for frame in frames where frame >= span.start && frame <= span.end {
                let share = Double(frame - span.start) / Double(span.end - span.start)
                found.append(Mark(kind: kind, at: Double(frame - span.start) / fps, share: share))
            }
        }
        return found.sorted { ($0.at, $0.kind) < ($1.at, $1.kind) }
    }

    /// What is wrong with it, in plain words. Empty when it is fine.
    public var problems: [String] {
        var found: [String] = []
        if fps <= 0 { found.append("The frame rate is \(fps). It has to be more than 0.") }
        if last <= first { found.append("The timeline ends (frame \(last)) before it starts (frame \(first)).") }
        let ordered = clips.sorted { $0.value.start < $1.value.start }
        for (name, span) in ordered {
            if span.end <= span.start { found.append("“\(name)” ends before it starts.") }
            if span.start < first || span.end > last {
                found.append("“\(name)” (frames \(span.start) to \(span.end)) is outside the timeline (\(first) to \(last)).")
            }
            for (kind, frames) in (span.marks ?? [:]).sorted(by: { $0.key < $1.key }) {
                for frame in frames where frame < span.start || frame > span.end {
                    found.append("“\(name)” has a \(kind) mark at frame \(frame), outside the clip (\(span.start) to \(span.end)).")
                }
            }
        }
        for (earlier, later) in zip(ordered, ordered.dropFirst()) where later.value.start <= earlier.value.end {
            found.append("“\(earlier.key)” and “\(later.key)” overlap.")
        }
        return found
    }
}
