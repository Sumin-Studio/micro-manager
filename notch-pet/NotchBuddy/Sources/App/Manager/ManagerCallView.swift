import ManagerKit
import SwiftUI

// His call, drawn in the island. Two layers, because he sits between them: the island's one
// BotPlacement draws him over `ManagerCallView` and under `ManagerCallFront`, in the frames
// `CallLayout` gives. A first look, all from NotchTheme: the user designs the real one.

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

/// Over him: his name, the countdown and "Call ended". No picture of you: he is the only one on screen.
struct ManagerCallFront: View {
    @ObservedObject var call: ManagerCall
    let view: IslandView

    var body: some View {
        if view == .call {
            let tile = CallLayout.tile
            ZStack(alignment: .topLeading) {
                CallNameTag(talking: call.typing)
                    .offset(x: tile.minX + 8, y: tile.maxY - 8 - 22)
                if let countdown = call.countdown {
                    CallCountdownPill(countdown: countdown)
                        .frame(width: tile.width)
                        .offset(x: tile.minX, y: tile.minY + 10)
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                }
                if let made = call.call, made.phase == .over {
                    CallEndedCurtain(length: made.length(at: Date()))
                        .frame(width: tile.width, height: tile.height)
                        .offset(x: tile.minX, y: tile.minY)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .animation(.spring(response: 0.32, dampingFraction: 0.75), value: call.countdown)
            .animation(.easeOut(duration: 0.25), value: call.call?.phase)
        }
    }
}

// MARK: - Ringing

private struct CallRinging: View {
    @ObservedObject var call: ManagerCall

    private var missed: Bool { call.call?.phase == .over }

    var body: some View {
        let photo = CallLayout.photo
        ZStack(alignment: .topLeading) {
            // The band beside the notch: what this is, and why it will not stop ringing.
            HStack {
                Text("Incoming call")
                Spacer()
                Text("Auto-answer on")
            }
            .font(NotchTheme.callSmall)
            .foregroundColor(NotchTheme.callMuted)
            .padding(.horizontal, 22)
            .frame(height: 30)

            if !missed {
                RingPulse()
                    .frame(width: photo.width * 2, height: photo.height * 2)
                    .offset(x: photo.midX - photo.width, y: photo.midY - photo.height)
            }
            Circle()
                .fill(NotchTheme.callTile)
                .frame(width: photo.width, height: photo.height)
                .offset(x: photo.minX, y: photo.minY)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Lines.caller)
                        .font(NotchTheme.callName)
                        .foregroundColor(NotchTheme.callInk)
                    Text(missed ? Lines.missedCall : call.call?.topic ?? Lines.ringing)
                        .font(NotchTheme.callText)
                        .foregroundColor(NotchTheme.callMuted)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 4)
                if !missed {
                    CallRoundButton(symbol: "phone.down.fill", fill: NotchTheme.callRed, help: "Decline") { call.decline() }
                    CallRoundButton(symbol: "phone.fill", fill: NotchTheme.callGreen, help: "Answer") { call.pickUp() }
                }
            }
            .padding(.leading, photo.maxX + 14)
            .padding(.trailing, 18)
            .frame(width: CallLayout.ringSize.width, height: photo.height)
            .offset(y: photo.minY)
        }
        .frame(width: CallLayout.ringSize.width, height: CallLayout.ringSize.height, alignment: .topLeading)
        .animation(.easeOut(duration: 0.2), value: missed)
    }
}

/// Rings going out from his picture while it rings.
private struct RingPulse: View {
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { timeline in
            Canvas { context, size in
                let middle = CGPoint(x: size.width / 2, y: size.height / 2)
                let inner = size.width / 4
                let time = timeline.date.timeIntervalSinceReferenceDate
                for wave in 0..<2 {
                    let t = (time / 1.4 + Double(wave) * 0.5).truncatingRemainder(dividingBy: 1)
                    // Out to a third again his picture's size: the pill's bottom edge is that close.
                    let radius = inner + CGFloat(t) * inner * 0.32
                    let ring = Path(ellipseIn: CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2))
                    context.stroke(ring, with: .color(NotchTheme.callGreen.opacity(0.55 * (1 - t))), lineWidth: 2)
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
        ZStack(alignment: .topLeading) {
            CallBand(call: call, notchGap: notchGap)
                .frame(width: CallLayout.callSize.width, height: CallLayout.band)

            CallBackdrop()
                .frame(width: CallLayout.tile.width, height: CallLayout.tile.height)
                .offset(x: CallLayout.tile.minX, y: CallLayout.tile.minY)

            CallChat(call: call)
                .frame(width: CallLayout.chat.width, height: CallLayout.chat.height)
                .offset(x: CallLayout.chat.minX, y: CallLayout.chat.minY)
        }
        .frame(width: CallLayout.callSize.width, height: CallLayout.callSize.height, alignment: .topLeading)
    }
}

/// The top band: what the call is on the left, the clock and the buttons on the right,
/// and the notch in between.
private struct CallBand: View {
    @ObservedObject var call: ManagerCall
    let notchGap: CGFloat

    var body: some View {
        HStack(spacing: 8) {
            NotesChip()
            Text(call.call?.topic ?? "")
                .font(NotchTheme.callSmall)
                .foregroundColor(NotchTheme.callMuted)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: notchGap)
            CallClock(call: call.call)
            Button { call.pressMic() } label: {
                CallIcon(symbol: "mic.slash.fill", fill: NotchTheme.callRed)
            }
            .buttonStyle(CallPressStyle())
            .modifier(Shake(presses: CGFloat(call.micPresses)))
            .animation(.linear(duration: 0.4), value: call.micPresses)
            .help("Muted by the host")
            CallIcon(symbol: "video.slash.fill", fill: NotchTheme.callFaint)
                .help("Camera off")
            Button { call.leave() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "phone.down.fill").font(.system(size: 10, weight: .bold))
                    Text("Leave").font(NotchTheme.callSmall)
                }
                .foregroundColor(NotchTheme.callInk)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Capsule().fill(NotchTheme.callRed))
            }
            .buttonStyle(CallPressStyle())
            .help("Hang up on him")
        }
        .padding(.horizontal, 14)
        .disabled(call.call?.phase != .live)
        .opacity(call.call?.phase == .over ? 0.45 : 1)
        .animation(.easeOut(duration: 0.2), value: call.call?.phase)
    }
}

/// His notes, always on. A red dot that breathes.
private struct NotesChip: View {
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        HStack(spacing: 5) {
            TimelineView(.animation(minimumInterval: 1.0 / 15, paused: calm)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Circle()
                    .fill(NotchTheme.callRed)
                    .frame(width: 6, height: 6)
                    .opacity(calm ? 1 : 0.55 + 0.45 * (0.5 + 0.5 * cos(t * 2 * .pi / 1.6)))
            }
            .frame(width: 6, height: 6)
            Text("Taking notes")
                .font(NotchTheme.callSmall)
                .foregroundColor(NotchTheme.callInk)
        }
        .padding(.horizontal, 8)
        .frame(height: 20)
        .background(Capsule().fill(NotchTheme.callRed.opacity(0.18)))
        .fixedSize()
    }
}

private struct CallClock: View {
    let call: Call?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            Text(Call.clock(call?.length(at: timeline.date) ?? 0))
                .font(NotchTheme.callSmall)
                .foregroundColor(NotchTheme.callMuted)
                .monospacedDigit()
        }
        .fixedSize()
    }
}

/// His picture's ground. The office scene goes here once it is made.
private struct CallBackdrop: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: NotchTheme.cornerTile, style: .continuous)
        shape
            .fill(NotchTheme.callTile)
            .overlay(
                RadialGradient(colors: [NotchTheme.callInk.opacity(0.07), .clear],
                               center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: CallLayout.tile.width * 0.6)
                    .clipShape(shape)
            )
            .overlay(shape.strokeBorder(NotchTheme.callFaint, lineWidth: 0.5))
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
            // instead of making the chat taller than his picture.
            .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .bottom)
            .clipped()
            .mask(
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.16)],
                               startPoint: .top, endPoint: .bottom)
            )

            if !call.replies.isEmpty {
                HubWrap(spacing: 6) {
                    ForEach(call.replies) { reply in
                        Button(reply.title) { call.choose(reply) }
                            .buttonStyle(CallChipStyle())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .padding(10)
        .frame(width: CallLayout.chat.width, height: CallLayout.chat.height)
        .background(RoundedRectangle(cornerRadius: NotchTheme.cornerTile, style: .continuous).fill(NotchTheme.callPanel))
        .animation(.spring(response: 0.35, dampingFraction: 0.82), value: lines.last?.id)
        .animation(.easeOut(duration: 0.2), value: call.typing)
        .animation(.easeOut(duration: 0.2), value: call.replies)
    }
}

/// One line of the chat: his on the left, yours on the right, the call's own in the middle.
private struct CallLine: View {
    let message: Call.Message

    var body: some View {
        switch message.who {
        case .call:
            Text(message.text)
                .font(NotchTheme.callSmall)
                .foregroundColor(NotchTheme.callMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        case .him:
            HStack(spacing: 0) {
                bubble(NotchTheme.callHim)
                Spacer(minLength: 36)
            }
        case .you:
            HStack(spacing: 0) {
                Spacer(minLength: 36)
                bubble(NotchTheme.callYou)
            }
        }
    }

    private func bubble(_ fill: Color) -> some View {
        Text(message.text)
            .font(NotchTheme.callText)
            .foregroundColor(NotchTheme.callInk)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(fill))
    }
}

/// He is typing: three dots in a bubble of his.
private struct TypingDots: View {
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { dot in
                    let wave = calm ? 0 : max(0, sin((t * 2 * .pi / 1.1) - Double(dot) * 0.7))
                    Circle()
                        .fill(NotchTheme.callInk)
                        .frame(width: 5, height: 5)
                        .opacity(0.35 + 0.5 * wave)
                        .offset(y: -2 * wave)
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(NotchTheme.callHim))
    }
}

// MARK: - Over his picture

private struct CallNameTag: View {
    let talking: Bool

    var body: some View {
        HStack(spacing: 5) {
            TalkBars(active: talking)
            Text(Lines.caller)
                .font(NotchTheme.callSmall)
                .foregroundColor(NotchTheme.callInk)
        }
        .padding(.horizontal, 7)
        .frame(height: 22)
        .background(Capsule().fill(NotchTheme.callSurface.opacity(0.55)))
        .fixedSize()
    }
}

/// Three bars that move while he talks, as a call app shows who is speaking.
private struct TalkBars: View {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !active || calm)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 1.5) {
                ForEach(0..<3, id: \.self) { bar in
                    let lift = active && !calm ? 0.5 + 0.5 * sin(t * 9 + Double(bar) * 1.9) : 0
                    Capsule()
                        .fill(active ? NotchTheme.callGreen : NotchTheme.callMuted)
                        .frame(width: 2, height: 3 + 6 * lift)
                }
            }
        }
        .frame(width: 10, height: 10)
    }
}

private struct CallCountdownPill: View {
    let countdown: CallCountdown

    var body: some View {
        HStack(spacing: 6) {
            Text("Closing \(countdown.what) in")
                .font(NotchTheme.callSmall)
                .lineLimit(1)
                .truncationMode(.middle)
            Text("\(countdown.seconds)")
                .font(NotchTheme.callCount)
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
        }
        .foregroundColor(NotchTheme.callInk)
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(Capsule().fill(NotchTheme.callRed))
        .frame(maxWidth: CallLayout.tile.width - 24)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: countdown.seconds)
    }
}

private struct CallEndedCurtain: View {
    let length: TimeInterval

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "phone.down.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(NotchTheme.callRed)
            Text(Lines.callEnded)
                .font(NotchTheme.callName)
                .foregroundColor(NotchTheme.callInk)
            Text(Call.clock(length))
                .font(NotchTheme.callSmall)
                .foregroundColor(NotchTheme.callMuted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Solid: he has left the picture, as people do when a call ends.
        .background(RoundedRectangle(cornerRadius: NotchTheme.cornerTile, style: .continuous).fill(NotchTheme.callTile))
        .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerTile, style: .continuous).strokeBorder(NotchTheme.callFaint, lineWidth: 0.5))
    }
}

// MARK: - Buttons

private struct CallRoundButton: View {
    let symbol: String
    let fill: Color
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(NotchTheme.callInk)
                .frame(width: 34, height: 34)
                .background(Circle().fill(fill))
        }
        .buttonStyle(CallPressStyle())
        .help(help)
    }
}

private struct CallIcon: View {
    let symbol: String
    let fill: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(NotchTheme.callInk)
            .frame(width: 24, height: 24)
            .background(Circle().fill(fill))
    }
}

/// Pressed buttons sink a little.
private struct CallPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// An answer, as a chip under the chat.
private struct CallChipStyle: ButtonStyle {
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(NotchTheme.callSmall)
            .foregroundColor(NotchTheme.callInk)
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(Capsule().fill(configuration.isPressed ? NotchTheme.callFaint : NotchTheme.callHim))
            .overlay(Capsule().strokeBorder(NotchTheme.callFaint, lineWidth: 0.5))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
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
