import ManagerKit
import SwiftUI

// His call, drawn in the island in the chrome look Simon picked from a phone's music player
// (Y2K), laid out as a call: his picture on the left with his name on it, the chat on the
// right, and the call's buttons in a bar along the bottom, the glossy pink hang-up among them.
// Two layers, because he sits between them: the island's one BotPlacement draws him over
// `ManagerCallView` and under `ManagerCallFront`, in the frames `CallLayout` gives. Every colour
// and font is a `chrome…` token in NotchTheme, and the parts (`ChromeSurface`, `ChromeDial`…)
// are there too.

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

/// Over him: his picture's white edge, his name on it (or the closing countdown in its place),
/// and "Call ended". No picture of you: he is the only one on screen.
struct ManagerCallFront: View {
    @ObservedObject var call: ManagerCall
    let view: IslandView

    var body: some View {
        let art = view == .incoming ? (CallLayout.photo, CallLayout.photoCorner) : (CallLayout.tile, CallLayout.tileCorner)
        ZStack(alignment: .topLeading) {
            if view.isCall {
                RoundedRectangle(cornerRadius: art.1, style: .continuous)
                    .strokeBorder(NotchTheme.chromeRim, lineWidth: view == .incoming ? 1.5 : 2.5)
                    .frame(width: art.0.width, height: art.0.height)
                    .offset(x: art.0.minX, y: art.0.minY)
            }
            if view == .call, call.call?.phase != .over {
                // His name at the bottom left of his picture, where a call puts it, and the
                // closing countdown at the top, over his head rather than over him.
                CallNameTag()
                    .frame(width: art.0.width - 16, height: art.0.height - 16, alignment: .bottomLeading)
                    .offset(x: art.0.minX + 8, y: art.0.minY + 8)
                if let countdown = call.countdown {
                    CallCountdownTag(countdown: countdown)
                        .frame(width: art.0.width - 16, alignment: .topLeading)
                        .offset(x: art.0.minX + 8, y: art.0.minY + 8)
                        .transition(.scale(scale: 0.85, anchor: .topLeading).combined(with: .opacity))
                }
            }
            if view == .call, let made = call.call, made.phase == .over {
                CallEndedCurtain(length: made.length(at: Date()))
                    .frame(width: art.0.width, height: art.0.height)
                    .offset(x: art.0.minX, y: art.0.minY)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(.easeOut(duration: 0.25), value: call.call?.phase)
        .animation(.spring(response: 0.32, dampingFraction: 0.75), value: call.countdown == nil)
    }
}

// MARK: - Ringing

private struct CallRinging: View {
    @ObservedObject var call: ManagerCall

    private var missed: Bool { call.call?.phase == .over }

    var body: some View {
        let bar = CallLayout.ringBar, photo = CallLayout.photo
        ZStack(alignment: .topLeading) {
            // The band beside the notch: what this is, and why it will not stop ringing.
            HStack {
                Text("Incoming call")
                Spacer()
                Text("Auto-answer on")
            }
            .font(NotchTheme.chromeSmall)
            .foregroundColor(NotchTheme.chromeMuted)
            .padding(.horizontal, 24)
            .frame(width: CallLayout.ringSize.width, height: bar.minY)

            ChromeSurface(shape: Capsule(style: .continuous), lift: 4, glow: 150)
                .frame(width: bar.width, height: bar.height)
                .offset(x: bar.minX, y: bar.minY)

            if !missed {
                RingPulse(corner: CallLayout.photoCorner)
                    .frame(width: photo.width * 2, height: photo.height * 2)
                    .offset(x: photo.midX - photo.width, y: photo.midY - photo.height)
            }
            CallBackdrop(corner: CallLayout.photoCorner)
                .frame(width: photo.width, height: photo.height)
                .offset(x: photo.minX, y: photo.minY)

            HStack(spacing: 8) {
                CallTitle(line: missed ? Lines.missedCall : call.call?.topic ?? Lines.ringing)
                Spacer(minLength: 4)
                if !missed {
                    // Saying no is allowed. It makes no difference.
                    Button { call.decline() } label: {
                        RingsOut(call: call)
                    }
                    .buttonStyle(ChromePressStyle())
                    .help("Decline")
                    ChromeGlossButton(symbol: "phone.fill", size: 42, help: "Answer") { call.pickUp() }
                }
            }
            .padding(.leading, photo.maxX + 12)
            .padding(.trailing, CallLayout.ringSize.width - bar.maxX + 7)
            .frame(width: CallLayout.ringSize.width, height: bar.height)
            .offset(y: bar.minY)
        }
        .frame(width: CallLayout.ringSize.width, height: CallLayout.ringSize.height, alignment: .topLeading)
        .animation(.easeOut(duration: 0.2), value: missed)
    }
}

/// The decline button, a dial whose ring runs out as the call rings out and he picks up for you.
private struct RingsOut: View {
    @ObservedObject var call: ManagerCall
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { timeline in
            let rang = call.call?.rang ?? timeline.date
            let left = 1 - timeline.date.timeIntervalSince(rang) / (Call.ringsFor / max(call.speed, 1))
            ChromeDial(left: calm ? 1 : left, size: 42) {
                Image(systemName: "phone.down.fill")
                    .font(NotchTheme.chromeIcon(13))
                    .foregroundColor(NotchTheme.chromeMuted)
            }
        }
        .frame(width: 42, height: 42)
    }
}

/// Rings going out from his picture while it rings.
private struct RingPulse: View {
    let corner: CGFloat
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { timeline in
            Canvas { context, size in
                // The frame is twice his picture: the picture is the middle half.
                let picture = CGRect(origin: .zero, size: size).insetBy(dx: size.width / 4, dy: size.height / 4)
                let time = timeline.date.timeIntervalSinceReferenceDate
                for wave in 0..<2 {
                    let t = (time / 1.4 + Double(wave) * 0.5).truncatingRemainder(dividingBy: 1)
                    let grow = CGFloat(t) * picture.width * 0.18
                    let ring = Path(roundedRect: picture.insetBy(dx: -grow, dy: -grow), cornerRadius: corner + grow, style: .continuous)
                    context.stroke(ring, with: .color(NotchTheme.chromePink.opacity(0.5 * (1 - t))), lineWidth: 2)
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

/// The top band, beside the notch: his notes, always on.
private struct CallBand: View {
    @ObservedObject var call: ManagerCall
    let notchGap: CGFloat

    var body: some View {
        HStack(spacing: 8) {
            NotesChip()
            Spacer(minLength: notchGap)
        }
        .padding(.horizontal, 16)
        .opacity(call.call?.phase == .over ? 0.45 : 1)
        .animation(.easeOut(duration: 0.2), value: call.call?.phase)
    }
}

/// His notes, always on. A pink dot that breathes.
private struct NotesChip: View {
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        HStack(spacing: 6) {
            TimelineView(.animation(minimumInterval: 1.0 / 15, paused: calm)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Circle()
                    .fill(NotchTheme.chromePink)
                    .frame(width: 6, height: 6)
                    .opacity(calm ? 1 : 0.55 + 0.45 * (0.5 + 0.5 * cos(t * 2 * .pi / 1.6)))
            }
            .frame(width: 6, height: 6)
            Text("Taking notes")
                .font(NotchTheme.chromeSmall)
                .foregroundColor(NotchTheme.chromeMuted)
        }
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(ChromeRaised(shape: Capsule(style: .continuous)))
        .fixedSize()
    }
}

/// The call's buttons, where a call app keeps them: a bar along the bottom with your mic, your
/// camera and the glossy pink hang-up in the middle, the meeting's name on the left and its
/// clock on the right.
private struct CallControls: View {
    @ObservedObject var call: ManagerCall

    var body: some View {
        let live = call.call?.phase == .live
        ZStack {
            HStack(spacing: 8) {
                Text(call.call?.topic ?? "")
                    .font(NotchTheme.chromeSmall)
                    .foregroundColor(NotchTheme.chromeMuted)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: CallLayout.controls.width / 2 - 100, alignment: .leading)
                Spacer(minLength: 0)
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    Text(Call.clock(call.call?.length(at: timeline.date) ?? 0))
                        .font(NotchTheme.chromeSmall)
                        .foregroundColor(NotchTheme.chromeMuted)
                        .monospacedDigit()
                }
                .fixedSize()
            }
            .padding(.horizontal, 20)

            HStack(spacing: 12) {
                Button { call.pressMic() } label: {
                    CallKnob(symbol: "mic.slash.fill", tint: NotchTheme.chromePink)
                }
                .buttonStyle(ChromePressStyle())
                .modifier(Shake(presses: CGFloat(call.micPresses)))
                .animation(.linear(duration: 0.4), value: call.micPresses)
                .help("Muted by the host")
                CallKnob(symbol: "video.slash.fill", tint: NotchTheme.chromeMuted)
                    .help("Camera off")
                ChromeGlossButton(symbol: "phone.down.fill", size: 44, help: "Hang up on him") { call.leave() }
            }
            .disabled(!live)
        }
        .frame(width: CallLayout.controls.width, height: CallLayout.controls.height)
        .background(ChromeSurface(shape: Capsule(style: .continuous), lift: 5, glow: 220))
        .opacity(call.call?.phase == .over ? 0.55 : 1)
        .animation(.easeOut(duration: 0.2), value: call.call?.phase)
    }
}

/// His name with its tag, as the post's song title with its "E", and a line under it.
private struct CallTitle: View {
    let line: String
    var tint: Color = NotchTheme.chromeMuted

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Text(Lines.caller)
                    .font(NotchTheme.chromeTitle)
                    .foregroundColor(NotchTheme.chromeInk)
                CallKindTag()
            }
            Text(line)
                .font(NotchTheme.chromeBody)
                .foregroundColor(tint)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}

/// What kind of meeting this is, in a small grey tag as the post's "E".
private struct CallKindTag: View {
    var body: some View {
        Text("1:1")
            .font(NotchTheme.chromeTag)
            .foregroundColor(NotchTheme.chromeTop)
            .padding(.horizontal, 3.5)
            .frame(height: 14)
            .background(RoundedRectangle(cornerRadius: 3.5, style: .continuous).fill(NotchTheme.chromeBadge))
    }
}

/// His picture's ground, as the post's album art. The office scene goes here once it is made.
private struct CallBackdrop: View {
    let corner: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .fill(LinearGradient(colors: [NotchTheme.chromeArtTop, NotchTheme.chromeArtBottom], startPoint: .top, endPoint: .bottom))
            .shadow(color: NotchTheme.chromeShadow, radius: 6, y: 3)
    }
}

// MARK: - The chat

private struct CallChat: View {
    @ObservedObject var call: ManagerCall
    /// The chat shows the last few lines. Older ones slide up and fade out under the top edge.
    private static let shown = 6

    var body: some View {
        let lines = Array((call.call?.messages ?? []).suffix(Self.shown))
        VStack(spacing: 8) {
            VStack(spacing: 6) {
                ForEach(lines) { line in
                    CallLine(message: line)
                        .transition(.asymmetric(insertion: .offset(y: 10).combined(with: .opacity), removal: .opacity))
                }
                if call.typing {
                    HStack {
                        TypingDots()
                        Spacer(minLength: 0)
                    }
                    .transition(.opacity)
                }
            }
            // minHeight 0 lets the lines run past the top, where they are cut and faded,
            // instead of making the chat taller than his picture. The padding keeps room
            // for the raised lines' shadows inside the cut.
            .padding(.horizontal, 2)
            .padding(.bottom, 3)
            .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .bottom)
            .clipped()
            .mask(
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18)],
                               startPoint: .top, endPoint: .bottom)
            )

            if !call.replies.isEmpty {
                ChromeAnswers(replies: call.replies) { call.choose($0) }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .padding(8)
        .frame(width: CallLayout.chat.width, height: CallLayout.chat.height)
        .background(ChromeSunk(shape: RoundedRectangle(cornerRadius: NotchTheme.cornerBubble, style: .continuous)))
        .animation(.spring(response: 0.35, dampingFraction: 0.82), value: lines.last?.id)
        .animation(.easeOut(duration: 0.2), value: call.typing)
        .animation(.easeOut(duration: 0.2), value: call.replies)
    }
}

/// One line of the chat: his on the left, standing up in white; yours on the right in pink;
/// the call's own in the middle.
private struct CallLine: View {
    let message: Call.Message

    var body: some View {
        switch message.who {
        case .call:
            Text(message.text)
                .font(NotchTheme.chromeSmall)
                .foregroundColor(NotchTheme.chromeMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        case .him:
            HStack(spacing: 0) {
                words(NotchTheme.chromeText)
                    .background(ChromeRaised(shape: RoundedRectangle(cornerRadius: 13, style: .continuous)))
                Spacer(minLength: 36)
            }
        case .you:
            HStack(spacing: 0) {
                Spacer(minLength: 36)
                words(NotchTheme.chromeGlossInk)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(NotchTheme.chromeGlossHalo))
            }
        }
    }

    private func words(_ ink: Color) -> some View {
        Text(message.text)
            .font(NotchTheme.chromeBody)
            .foregroundColor(ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
    }
}

/// He is typing: three dots in a line of his.
private struct TypingDots: View {
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { dot in
                    let wave = calm ? 0 : max(0, sin((t * 2 * .pi / 1.1) - Double(dot) * 0.7))
                    Circle()
                        .fill(NotchTheme.chromeMuted)
                        .frame(width: 5, height: 5)
                        .opacity(0.4 + 0.5 * wave)
                        .offset(y: -2 * wave)
                }
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 26)
        .background(ChromeRaised(shape: RoundedRectangle(cornerRadius: 13, style: .continuous)))
    }
}

// MARK: - Over his picture

/// His name on his picture, as a call shows who is talking.
private struct CallNameTag: View {
    var body: some View {
        HStack(spacing: 5) {
            Text(Lines.caller)
                .font(NotchTheme.chromeTab)
                .foregroundColor(NotchTheme.chromeInk)
            CallKindTag()
        }
        .padding(.horizontal, 11)
        .frame(height: 28)
        .background(ChromeRaised(shape: Capsule(style: .continuous)))
        .fixedSize()
    }
}

/// While he counts down to closing something: in place of his name, the time left in a dial
/// whose pink ring runs out, and what he is about to close.
private struct CallCountdownTag: View {
    let countdown: CallCountdown

    var body: some View {
        HStack(spacing: 8) {
            ChromeDial(left: Double(countdown.seconds) / Double(max(countdown.from, 1)), tint: NotchTheme.chromePink, size: 34) {
                Text("\(countdown.seconds)")
                    .font(NotchTheme.chromeCount)
                    .foregroundColor(NotchTheme.chromePink)
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
            }
            Text("Closing \(countdown.what)")
                .font(NotchTheme.chromeTab)
                .foregroundColor(NotchTheme.chromePink)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.leading, 3)
        .padding(.trailing, 12)
        .frame(height: 40)
        .background(ChromeRaised(shape: Capsule(style: .continuous)))
        .frame(maxWidth: CallLayout.tile.width - 16, alignment: .leading)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: countdown.seconds)
    }
}

private struct CallEndedCurtain: View {
    let length: TimeInterval

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "phone.down.fill")
                .font(NotchTheme.chromeIcon(15))
                .foregroundColor(NotchTheme.chromeGlossBottom)
            Text(Lines.callEnded)
                .font(NotchTheme.chromeTitle)
                .foregroundColor(NotchTheme.chromeInk)
            Text(Call.clock(length))
                .font(NotchTheme.chromeSmall)
                .foregroundColor(NotchTheme.chromeMuted)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Solid: he has left the picture, as people do when a call ends.
        .background(ChromeSurface(shape: RoundedRectangle(cornerRadius: CallLayout.tileCorner, style: .continuous), lift: 0, glow: 200))
    }
}

// MARK: - Buttons

/// A raised white knob with an icon, for your mic and camera.
private struct CallKnob: View {
    let symbol: String
    let tint: Color

    var body: some View {
        Image(systemName: symbol)
            .font(NotchTheme.chromeIcon(13))
            .foregroundColor(tint)
            .frame(width: 38, height: 38)
            .background(ChromeRaised(shape: Circle()))
    }
}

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
