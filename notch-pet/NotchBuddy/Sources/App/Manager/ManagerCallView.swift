import ManagerKit
import SwiftUI

// His call, drawn in the island as a dark video call (Simon, 11 Dec 2026: "replicate google meets
// calling UI for now"): his picture on the left with his name on it, the chat beside it as plain
// lines with no bubbles ("when it's speaking no BG u just text on bg"), and a row along the
// bottom with the time and the meeting on the left and the round buttons in the middle: your mic
// and camera, both off in red, and the red hang-up.
// There is no closing countdown here: he can only close a tab from your window, out on the desk.
// Two layers, because he sits between them: the island's one BotPlacement draws him over
// `ManagerCallView` and under `ManagerCallFront`, in the frames `CallLayout` gives. Every colour
// and font is a `meet…` token in NotchTheme, and the shared parts (`MeetRoundButton`,
// `MeetPressStyle`, `meetLegible`) are at the bottom of that file.

/// Under him: the ring, or the call window with its picture, chat and buttons.
struct ManagerCallView: View {
    @ObservedObject var call: ManagerCall
    let view: IslandView
    /// What to keep clear in the middle of the top band: the notch, on a Mac with one.
    let notchGap: CGFloat

    var body: some View {
        if view == .incoming {
            CallRinging(call: call)
        } else {
            CallWindow(call: call, notchGap: notchGap)
        }
    }
}

/// Over him: his name on his picture, the blue line round it while he talks, and "Call ended".
/// No picture of you: he is the only one on screen.
struct ManagerCallFront: View {
    @ObservedObject var call: ManagerCall
    let view: IslandView

    var body: some View {
        let tile = CallLayout.tile
        ZStack(alignment: .topLeading) {
            if view == .call, call.call?.phase != .over {
                // His name at the bottom left of his picture, where a call puts it.
                Text(Lines.caller)
                    .font(NotchTheme.meetName)
                    .foregroundColor(.white)
                    .meetLegible()
                    .frame(width: tile.width - 24, height: tile.height - 20, alignment: .bottomLeading)
                    .offset(x: tile.minX + 12, y: tile.minY + 10)
                    .transition(.opacity)
                if call.typing {
                    // He is talking: a line round his picture and a moving sign in its corner.
                    RoundedRectangle(cornerRadius: CallLayout.tileCorner, style: .continuous)
                        .strokeBorder(NotchTheme.meetSpeaking, lineWidth: 3)
                        .frame(width: tile.width, height: tile.height)
                        .offset(x: tile.minX, y: tile.minY)
                        .transition(.opacity)
                    TalkingSign()
                        .offset(x: tile.maxX - 10 - 26, y: tile.minY + 10)
                        .transition(.opacity)
                }
            }
            if view == .call, let made = call.call, made.phase == .over {
                CallEndedCurtain(length: made.length(at: Date()))
                    .frame(width: tile.width, height: tile.height)
                    .offset(x: tile.minX, y: tile.minY)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.25), value: call.call?.phase)
        .animation(.easeOut(duration: 0.2), value: call.typing)
    }
}

// MARK: - Ringing

private struct CallRinging: View {
    @ObservedObject var call: ManagerCall

    private var missed: Bool { call.call?.phase == .over }

    var body: some View {
        let photo = CallLayout.photo, size = CallLayout.ringSize
        ZStack(alignment: .topLeading) {
            // The band beside the notch: what this is, and why it will not stop ringing.
            HStack {
                Text("Incoming call")
                Spacer()
                Text("Auto-answer on")
            }
            .font(NotchTheme.meetSmall)
            .foregroundColor(NotchTheme.meetMuted)
            .padding(.horizontal, 24)
            .frame(width: size.width, height: CallLayout.ringBand)

            if !missed {
                RingPulse()
                    .frame(width: photo.width * 2, height: photo.height * 2)
                    .offset(x: photo.midX - photo.width, y: photo.midY - photo.height)
            }
            CallBackdrop(corner: CallLayout.photoCorner)
                .frame(width: photo.width, height: photo.height)
                .offset(x: photo.minX, y: photo.minY)

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Lines.caller)
                        .font(NotchTheme.meetTitle)
                        .foregroundColor(NotchTheme.meetInk)
                    Text(missed ? Lines.missedCall : call.call?.topic ?? Lines.ringing)
                        .font(NotchTheme.meetSmall)
                        .foregroundColor(NotchTheme.meetMuted)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 4)
                if !missed {
                    // Saying no is allowed. It makes no difference.
                    Button { call.decline() } label: {
                        RingsOut(call: call)
                    }
                    .buttonStyle(MeetPressStyle())
                    .help("Decline")
                    MeetRoundButton(symbol: "phone.fill", fill: NotchTheme.meetGreen, help: "Answer") { call.pickUp() }
                }
            }
            .padding(.leading, photo.maxX + 12)
            .padding(.trailing, 20)
            .frame(width: size.width, height: photo.height)
            .offset(y: photo.minY)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .animation(.easeOut(duration: 0.2), value: missed)
    }
}

/// The decline button: a red disc whose thin ring runs out as the call rings out and he picks
/// up for you.
private struct RingsOut: View {
    @ObservedObject var call: ManagerCall
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let size = NotchTheme.meetButtonSize
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { timeline in
            let rang = call.call?.rang ?? timeline.date
            let left = 1 - timeline.date.timeIntervalSince(rang) / (Call.ringsFor / max(call.speed, 1))
            ZStack {
                Circle().fill(NotchTheme.meetRed)
                Circle()
                    .trim(from: 0, to: calm ? 1 : max(0, min(1, left)))
                    .stroke(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(3)
                Image(systemName: "phone.down.fill")
                    .font(NotchTheme.meetIcon(size * 0.36))
                    .foregroundColor(.white)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
    }
}

/// Rings going out from his round picture while it rings.
private struct RingPulse: View {
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { timeline in
            Canvas { context, size in
                // The frame is twice his picture: the picture is the middle half.
                let picture = CGRect(origin: .zero, size: size).insetBy(dx: size.width / 4, dy: size.height / 4)
                let time = timeline.date.timeIntervalSinceReferenceDate
                for wave in 0..<2 {
                    let t = (time / 1.4 + Double(wave) * 0.5).truncatingRemainder(dividingBy: 1)
                    let grow = CGFloat(t) * picture.width * 0.3
                    context.stroke(Path(ellipseIn: picture.insetBy(dx: -grow, dy: -grow)),
                                   with: .color(NotchTheme.meetBlue.opacity(0.6 * (1 - t))), lineWidth: 1.5)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - The call window

private struct CallWindow: View {
    @ObservedObject var call: ManagerCall
    let notchGap: CGFloat

    var body: some View {
        let tile = CallLayout.tile, chat = CallLayout.chat, controls = CallLayout.controls
        ZStack(alignment: .topLeading) {
            CallBand(call: call, notchGap: notchGap)
                .frame(width: CallLayout.callSize.width, height: CallLayout.band)

            CallBackdrop(corner: CallLayout.tileCorner)
                .frame(width: tile.width, height: tile.height)
                .offset(x: tile.minX, y: tile.minY)

            CallChat(call: call)
                .frame(width: chat.width, height: chat.height)
                .offset(x: chat.minX, y: chat.minY)

            CallControls(call: call)
                .frame(width: controls.width, height: controls.height)
                .offset(x: controls.minX, y: controls.minY)
        }
        .frame(width: CallLayout.callSize.width, height: CallLayout.callSize.height, alignment: .topLeading)
    }
}

/// The top band, either side of the notch: his notes on the left, how long the call has run on
/// the right.
private struct CallBand: View {
    @ObservedObject var call: ManagerCall
    let notchGap: CGFloat

    var body: some View {
        HStack(spacing: 8) {
            NotesSign()
            Spacer(minLength: notchGap)
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                Text(Call.clock(call.call?.length(at: timeline.date) ?? 0))
                    .monospacedDigit()
            }
            .fixedSize()
        }
        .font(NotchTheme.meetSmall)
        .foregroundColor(NotchTheme.meetMuted)
        .padding(.horizontal, 20)
        .opacity(call.call?.phase == .over ? 0.45 : 1)
        .animation(.easeOut(duration: 0.2), value: call.call?.phase)
    }
}

/// His notes, always on: a red dot that breathes, as a call shows it is being kept.
private struct NotesSign: View {
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        HStack(spacing: 6) {
            TimelineView(.animation(minimumInterval: 1.0 / 15, paused: calm)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Circle()
                    .fill(NotchTheme.meetRed)
                    .frame(width: 7, height: 7)
                    .opacity(calm ? 1 : 0.55 + 0.45 * (0.5 + 0.5 * cos(t * 2 * .pi / 1.6)))
            }
            .frame(width: 7, height: 7)
            Text("Taking notes")
        }
        .fixedSize()
    }
}

/// The call's row along the bottom: the time and the meeting on the left, your mic, your camera
/// and the hang-up in the middle, and the chat (open) on the right.
private struct CallControls: View {
    @ObservedObject var call: ManagerCall

    var body: some View {
        let live = call.call?.phase == .live
        ZStack {
            HStack(spacing: 0) {
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    HStack(spacing: 10) {
                        Text(timeline.date, format: .dateTime.hour().minute())
                            .fixedSize()
                        Rectangle()
                            .fill(NotchTheme.meetMuted.opacity(0.6))
                            .frame(width: 1, height: 14)
                        Text(call.call?.topic ?? "")
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .font(NotchTheme.meetClock)
                .foregroundColor(NotchTheme.meetInk)
                .frame(width: 196, alignment: .leading)
                Spacer(minLength: 0)
                HStack(spacing: 18) {
                    Image(systemName: "person.2.fill")
                        .foregroundColor(NotchTheme.meetInk)
                    Image(systemName: "message.fill")
                        .foregroundColor(NotchTheme.meetBlue)
                }
                .font(NotchTheme.meetIcon(15))
                .help("Chat is open")
            }
            .padding(.horizontal, 22)

            HStack(spacing: 10) {
                MeetRoundButton(symbol: "mic.slash.fill", fill: NotchTheme.meetRed, help: "Muted by the host") { call.pressMic() }
                    .modifier(Shake(presses: CGFloat(call.micPresses)))
                    .animation(.linear(duration: 0.4), value: call.micPresses)
                // Your camera stays off: there is no picture of you.
                Image(systemName: "video.slash.fill")
                    .font(NotchTheme.meetIcon(NotchTheme.meetButtonSize * 0.4))
                    .foregroundColor(.white)
                    .frame(width: NotchTheme.meetButtonSize, height: NotchTheme.meetButtonSize)
                    .background(Circle().fill(NotchTheme.meetRed))
                    .help("Camera off")
                MeetRoundButton(symbol: "phone.down.fill", fill: NotchTheme.meetRed, wide: true, help: "Hang up on him") { call.leave() }
            }
            .disabled(!live)
        }
        .opacity(call.call?.phase == .over ? 0.55 : 1)
        .animation(.easeOut(duration: 0.2), value: call.call?.phase)
    }
}

/// His picture's ground. The office scene goes here once it is made.
private struct CallBackdrop: View {
    let corner: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .fill(LinearGradient(colors: [NotchTheme.meetTile, NotchTheme.meetTileDeep], startPoint: .top, endPoint: .bottom))
    }
}

// MARK: - The chat

/// The chat beside his picture: plain lines with a name and a time over each run of them, no
/// bubbles and no pane, and your answers along the bottom.
private struct CallChat: View {
    @ObservedObject var call: ManagerCall
    /// The chat shows the last few lines. Older ones slide up and fade out under the top edge.
    private static let shown = 6

    var body: some View {
        let lines = Array((call.call?.messages ?? []).suffix(Self.shown))
        VStack(alignment: .leading, spacing: 8) {
            Text("In-call messages")
                .font(NotchTheme.meetName)
                .foregroundColor(NotchTheme.meetMuted)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(lines.enumerated()), id: \.element.id) { place, line in
                    // A name and a time only where the talker changes, as a chat groups them.
                    CallLine(message: line, named: place == 0 || lines[place - 1].who != line.who)
                        .transition(.asymmetric(insertion: .offset(y: 10).combined(with: .opacity), removal: .opacity))
                }
                if call.typing {
                    TypingDots()
                        .transition(.opacity)
                }
            }
            // minHeight 0 lets the lines run past the top, where they are cut and faded,
            // instead of making the chat taller than his picture.
            .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .bottomLeading)
            .clipped()
            .mask(
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2)],
                               startPoint: .top, endPoint: .bottom)
            )
            if !call.replies.isEmpty {
                MeetAnswers(replies: call.replies, choose: { call.choose($0) })
                    .transition(.opacity)
            }
        }
        .frame(width: CallLayout.chat.width, height: CallLayout.chat.height, alignment: .topLeading)
        .animation(.spring(response: 0.35, dampingFraction: 0.82), value: lines.last?.id)
        .animation(.easeOut(duration: 0.2), value: call.typing)
        .animation(.easeOut(duration: 0.2), value: call.replies)
    }
}

/// One line of the chat, as plain words: his and yours under a name and a time, the call's own
/// in grey.
private struct CallLine: View {
    let message: Call.Message
    let named: Bool

    var body: some View {
        switch message.who {
        case .call:
            Text(message.text)
                .font(NotchTheme.meetSmall)
                .foregroundColor(NotchTheme.meetMuted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .him, .you:
            VStack(alignment: .leading, spacing: 2) {
                if named {
                    HStack(spacing: 6) {
                        Text(message.who == .him ? Lines.caller : "You")
                            .font(NotchTheme.meetName)
                            .foregroundColor(NotchTheme.meetInk)
                        Text(message.at, format: .dateTime.hour().minute())
                            .font(NotchTheme.meetSmall)
                            .foregroundColor(NotchTheme.meetMuted)
                    }
                }
                Text(message.text)
                    .font(NotchTheme.meetText)
                    .foregroundColor(NotchTheme.meetInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, named ? 2 : 0)
        }
    }
}

/// He is typing: three dots, with nothing behind them.
private struct TypingDots: View {
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { dot in
                    let wave = calm ? 0 : max(0, sin((t * 2 * .pi / 1.1) - Double(dot) * 0.7))
                    Circle()
                        .fill(NotchTheme.meetMuted)
                        .frame(width: 5, height: 5)
                        .opacity(0.4 + 0.5 * wave)
                        .offset(y: -2 * wave)
                }
            }
        }
        .frame(height: 16)
    }
}

// MARK: - Over his picture

/// He is talking: a blue disc in the corner of his picture with three bars going up and down.
private struct TalkingSign: View {
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2.5) {
                ForEach(0..<3, id: \.self) { bar in
                    let up = calm ? 0.5 : 0.5 + 0.5 * sin(t * 2 * .pi / 0.7 + Double(bar) * 1.3)
                    Capsule()
                        .fill(Color.white)
                        .frame(width: 3, height: 4 + 7 * (bar == 1 ? up : up * 0.7))
                }
            }
            .frame(width: 26, height: 26)
            .background(Circle().fill(NotchTheme.meetSpeaking))
        }
        .frame(width: 26, height: 26)
    }
}

private struct CallEndedCurtain: View {
    let length: TimeInterval

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "phone.down.fill")
                .font(NotchTheme.meetIcon(15))
                .foregroundColor(NotchTheme.meetMuted)
            Text(Lines.callEnded)
                .font(NotchTheme.meetTitle)
                .foregroundColor(NotchTheme.meetInk)
            Text(Call.clock(length))
                .font(NotchTheme.meetSmall)
                .foregroundColor(NotchTheme.meetMuted)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Solid: he has left the picture, as people do when a call ends.
        .background(RoundedRectangle(cornerRadius: CallLayout.tileCorner, style: .continuous).fill(NotchTheme.meetTile))
    }
}

// MARK: - Buttons

/// A short side-to-side shake each time `presses` goes up.
private struct Shake: GeometryEffect {
    var presses: CGFloat
    var animatableData: CGFloat {
        get { presses }
        set { presses = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let wobble = sin(presses.truncatingRemainder(dividingBy: 1) * .pi * 6) * 3
        return ProjectionTransform(CGAffineTransform(translationX: wobble, y: 0))
    }
}
