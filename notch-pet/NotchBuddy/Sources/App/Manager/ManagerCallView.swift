import ManagerKit
import SwiftUI

// His call, drawn in the island in the cosy system (Simon's Figma "Island", 11 Dec 2026): the
// island goes frosted cream glass; his picture on the left with big round corners, his yellow
// name tag leaning on its corner and the call's buttons under it (your mic and camera in pale
// glass, the hang-up in glossy red); and on the right the chat pane, near white, with its
// picked tab growing out of its top beside the notch. In the chat his lines are yellow bubbles
// with the corner nearest him square, yours are plain words on the right, and your answers are
// a cream card with a coral pointer, as under the notch.
// There is no closing countdown here: he can only close a tab from your window, out on the desk.
// Two layers, because he sits between them: the island's one BotPlacement draws him over
// `ManagerCallView` and under `ManagerCallFront`, in the frames `CallLayout` gives. Every colour,
// font and size is a `Cosy` token in NotchTheme, and the shared parts (`CosyNameTag`,
// `CosyGlassButton`, `CosyAccentButton`, `CosyTabPaneShape`, `CosyLineShape`) are at the bottom
// of that file. `docs/DESIGN-SYSTEM.md` lists them against the Figma.

/// Under him: the ring, or the call with its picture, buttons and chat.
struct ManagerCallView: View {
    @ObservedObject var call: ManagerCall
    let view: IslandView
    /// What to keep clear in the middle of the top band: the notch, on a Mac with one.
    let notchGap: CGFloat

    var body: some View {
        if view == .incoming {
            CallRinging(call: call)
        } else {
            CallWindow(call: call)
        }
    }
}

/// Over him: his picture's thin line, his name tag on its corner, a teal line while he talks,
/// and "Call ended". No picture of you: he is the only one on screen.
struct ManagerCallFront: View {
    @ObservedObject var call: ManagerCall
    let view: IslandView

    var body: some View {
        let tile = CallLayout.tile, photo = CallLayout.photo
        ZStack(alignment: .topLeading) {
            if view == .incoming {
                RoundedRectangle(cornerRadius: CallLayout.photoCorner, style: Cosy.Corner.callStyle)
                    .strokeBorder(Cosy.Colour.pictureLine, lineWidth: Cosy.Line.picture)
                    .frame(width: photo.width, height: photo.height)
                    .offset(x: photo.minX, y: photo.minY)
            }
            if view == .call {
                if let made = call.call, made.phase == .over {
                    CallEndedCurtain(length: made.length(at: Date()))
                        .frame(width: tile.width, height: tile.height)
                        .offset(x: tile.minX, y: tile.minY)
                        .transition(.opacity)
                }
                RoundedRectangle(cornerRadius: CallLayout.tileCorner, style: Cosy.Corner.callStyle)
                    .strokeBorder(call.typing ? Cosy.Colour.accentPicked : Cosy.Colour.pictureLine,
                                  lineWidth: call.typing ? 2.5 : Cosy.Line.picture)
                    .frame(width: tile.width, height: tile.height)
                    .offset(x: tile.minX, y: tile.minY)
                CosyNameTag(name: Lines.caller)
                    .offset(x: CallLayout.nameTag.x, y: CallLayout.nameTag.y)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.25), value: call.call?.phase)
        .animation(.easeOut(duration: 0.2), value: call.typing)
    }
}

// MARK: - Ringing

/// While it rings: a frosted pill with his small picture, his name and what the meeting is, a
/// glass decline whose ring runs out, and the teal pick up.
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
            .font(Cosy.Words.small)
            .foregroundColor(Cosy.Colour.tab)
            .padding(.horizontal, 26)
            .frame(width: size.width, height: CallLayout.ringBand)

            if !missed {
                RingPulse()
                    .frame(width: photo.width * 2, height: photo.height * 2)
                    .offset(x: photo.midX - photo.width, y: photo.midY - photo.height)
            }
            CallBackdrop(corner: CallLayout.photoCorner)
                .frame(width: photo.width, height: photo.height)
                .offset(x: photo.minX, y: photo.minY)

            HStack(spacing: Cosy.Space.gap) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(Lines.caller)
                        .font(Cosy.Words.title)
                        .foregroundColor(Cosy.Colour.title)
                    Text(missed ? Lines.missedCall : call.call?.topic ?? Lines.ringing)
                        .font(Cosy.Words.small)
                        .foregroundColor(Cosy.Colour.tab)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 4)
                if !missed {
                    // Saying no is allowed. It makes no difference, except on a ring
                    // that can be refused (`ManagerCall.canRefuse`).
                    Button { call.decline() } label: {
                        RingsOut(call: call)
                    }
                    .buttonStyle(CosyPressStyle())
                    .help("Decline")
                    CosyAccentButton(symbol: "phone.fill", help: "Answer") { call.pickUp() }
                }
            }
            .padding(.leading, photo.maxX + 14)
            .padding(.trailing, 22)
            .frame(width: size.width, height: photo.height)
            .offset(y: photo.minY)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .animation(.easeOut(duration: 0.2), value: missed)
    }
}

/// The decline: a glass button whose thin ring runs out as the call rings out and he picks up
/// for you.
private struct RingsOut: View {
    @ObservedObject var call: ManagerCall
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { timeline in
            let rang = call.call?.rang ?? timeline.date
            let left = 1 - timeline.date.timeIntervalSince(rang) / (call.ringsFor / max(call.speed, 1))
            CosyGlassKnob(symbol: "phone.down.fill", ring: calm ? 1 : left)
        }
        .frame(width: Cosy.Size.button, height: Cosy.Size.button)
    }
}

/// Soft teal lines going out from his picture while it rings.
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
                    let ring = picture.insetBy(dx: -grow, dy: -grow)
                    context.stroke(Path(roundedRect: ring, cornerRadius: CallLayout.photoCorner + grow, style: Cosy.Corner.callStyle),
                                   with: .color(Cosy.Colour.accentPicked.opacity(0.55 * (1 - t))), lineWidth: 1.5)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - The call

private struct CallWindow: View {
    @ObservedObject var call: ManagerCall

    var body: some View {
        let tile = CallLayout.tile, pane = CallLayout.pane, controls = CallLayout.controls
        ZStack(alignment: .topLeading) {
            CallBackdrop(corner: CallLayout.tileCorner)
                .frame(width: tile.width, height: tile.height)
                .offset(x: tile.minX, y: tile.minY)

            CallControls(call: call)
                .frame(width: controls.width, height: controls.height)
                .offset(x: controls.minX, y: controls.minY)

            CallPane(call: call)
                .frame(width: pane.width, height: pane.height)
                .offset(x: pane.minX, y: pane.minY)
        }
        .frame(width: CallLayout.callSize.width, height: CallLayout.callSize.height, alignment: .topLeading)
    }
}

/// Under his picture: your mic and camera in pale glass, and the hang-up in glossy red.
private struct CallControls: View {
    @ObservedObject var call: ManagerCall

    var body: some View {
        HStack(spacing: Cosy.Space.gap) {
            CosyGlassButton(symbol: "mic.slash.fill", help: "Muted by the host") { call.pressMic() }
                .modifier(Shake(presses: CGFloat(call.micPresses)))
                .animation(.linear(duration: 0.4), value: call.micPresses)
            // Your camera stays off: there is no picture of you.
            CosyGlassKnob(symbol: "video.slash.fill")
                .help("Camera off")
            CosyAccentButton(symbol: "phone.down.fill", help: "Hang up on him", tone: .stop) { call.leave() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .disabled(call.call?.phase != .live)
        .opacity(call.call?.phase == .over ? 0.55 : 1)
        .animation(.easeOut(duration: 0.2), value: call.call?.phase)
    }
}

/// His picture's ground until the office scene from Blender is made: a blue-grey wall and a
/// warm desk under him, as in Simon's picture.
private struct CallBackdrop: View {
    let corner: CGFloat

    var body: some View {
        GeometryReader { box in
            VStack(spacing: 0) {
                LinearGradient(colors: [Cosy.Colour.wallTop, Cosy.Colour.wallBottom], startPoint: .top, endPoint: .bottom)
                LinearGradient(colors: [Cosy.Colour.floorTop, Cosy.Colour.floorBottom], startPoint: .top, endPoint: .bottom)
                    .frame(height: box.size.height * 0.24)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: Cosy.Corner.callStyle))
    }
}

// MARK: - The pane

/// The tabs on the pane, picked one first.
private enum PaneTab: Int, CaseIterable {
    case chat, about

    var title: String { self == .chat ? "Chat" : "Settings" }
    var symbol: String { self == .chat ? "clock.fill" : "briefcase.fill" }
}

/// The chat pane on the right: near white, its picked tab growing out of its top, the chat (or
/// the app's settings) inside it.
private struct CallPane: View {
    @ObservedObject var call: ManagerCall
    @State private var tab: PaneTab = ManagerCall.shared.opensOnSettings ? .about : .chat

    var body: some View {
        let pane = CallLayout.pane, count = PaneTab.allCases.count
        ZStack(alignment: .topLeading) {
            CosyTabPaneShape(tabX: CallLayout.tabX(tab.rawValue, of: count))
                .fill(Cosy.Colour.pane)

            ForEach(PaneTab.allCases, id: \.self) { each in
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { tab = each }
                    // Reading the settings is not silence: he stays on the line for longer.
                    call.onSettings = each == .about
                    call.stay()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: each.symbol)
                            .font(Cosy.Words.tabIcon)
                            .foregroundColor(each == tab ? Cosy.Colour.accentPicked : Cosy.Colour.tab)
                        Text(each.title)
                            .font(Cosy.Words.tab)
                            .foregroundColor(each == tab ? Cosy.Colour.title : Cosy.Colour.tab)
                    }
                    .frame(width: Cosy.Size.tabWidth, height: Cosy.Size.tabHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .offset(x: CallLayout.tabX(each.rawValue, of: count))
            }

            Group {
                switch tab {
                case .chat: CallChat(call: call)
                case .about: CallSettings(call: call)
                }
            }
            .frame(width: pane.width, height: pane.height - Cosy.Size.tabHeight, alignment: .top)
            .clipShape(RoundedRectangle(cornerRadius: Cosy.Corner.pane, style: Cosy.Corner.callStyle))
            .offset(y: Cosy.Size.tabHeight)
        }
        .frame(width: pane.width, height: pane.height, alignment: .topLeading)
    }
}

/// The chat: his lines in yellow on the left, yours as plain words on the right, the call's
/// own in small soft words in the middle, and your answers under them at the bottom right, the
/// coral pointer by the picked one, with no card: the chat is their card.
private struct CallChat: View {
    @ObservedObject var call: ManagerCall
    /// The chat keeps the last few lines, and shows as many of the newest as fit whole.
    private static let kept = 6
    /// Between the lines and your answers.
    private static let gap: CGFloat = 14
    /// How the chat moves: every line slides the same way, with no bounce.
    private static let move = Animation.spring(duration: 0.4, bounce: 0)
    /// The room your answers took the last time there were any, the gap above them too.
    /// It stays kept for them while there are none (you have just picked, he is typing),
    /// so the lines only ever move up. Given back to the lines each time, older lines slid
    /// down into the room and straight back out again as his next question came, and the
    /// user (12 Dec 2026): "It moves up, but it doesn't move up smoothly ... something
    /// weird happens there."
    @State private var answersRoom: CGFloat = 0

    var body: some View {
        let lines = Array((call.call?.messages ?? []).suffix(Self.kept))
        // A line is there in full from the first line's place down, and gone by the time
        // it has lifted `fade` above it: see `ChatColumn`.
        let top = Cosy.Space.paneTop, fade = ChatColumn.lift / 2, space = "chat"
        VStack(spacing: Self.gap) {
            ChatColumn(top: top, spacing: Cosy.Space.lineGap,
                       kept: call.replies.isEmpty ? answersRoom : 0) {
                ForEach(lines) { line in
                    CallLine(message: line)
                        .visualEffect { content, place in
                            content.opacity(Double(min(1, max(0, 1 - (top - place.frame(in: .named(space)).minY) / fade))))
                        }
                        .transition(.asymmetric(insertion: .offset(y: 10).combined(with: .opacity), removal: .identity))
                }
                if call.typing {
                    TypingDots()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.opacity)
                }
            }
            .coordinateSpace(.named(space))
            .clipped()
            if !call.replies.isEmpty {
                CosyChoices(replies: call.replies, choose: { call.choose($0) }, card: false)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { answersRoom = $0 + Self.gap }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .transition(.opacity.combined(with: .offset(y: 6)))
            }
        }
        .padding(.horizontal, Cosy.Space.paneSide)
        .padding(.bottom, Cosy.Space.paneSide)
        .animation(Self.move, value: lines.last?.id)
        .animation(Self.move, value: call.typing)
        .animation(Self.move, value: call.replies)
    }
}

/// The chat's lines from the top down, the first `top` below the pane's edge, as long as they
/// fit. Once they do not, the newest stay at the bottom and only the lines that fit whole are
/// shown: no line is ever cut at the pane's edge. `kept` at the bottom is not for lines.
///
/// A line that no longer fits lifts `lift` from the first line's place and stays there,
/// still inside the pane, and `CallChat` fades it to nothing over the first half of that
/// lift. So the oldest line goes out whole where it stands as the rest move up into its
/// place. (It used to slide up and out through the pane's top edge. The user, 12 Dec 2026:
/// "it's going out of the white panel. It's going on top and fading away, which is why it
/// feels so weird.")
private struct ChatColumn: Layout {
    let top: CGFloat
    let spacing: CGFloat
    var kept: CGFloat = 0
    /// How far a line that no longer fits lifts as it goes. Less than `top`, so it never
    /// reaches the pane's edge.
    static let lift: CGFloat = 12

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 300
        let heights = self.heights(subviews, width: width)
        return CGSize(width: width, height: proposal.height ?? top + heights.reduce(0, +) + spacing * CGFloat(max(0, heights.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let heights = self.heights(subviews, width: bounds.width)
        // From the newest back, as many as fit whole under the top.
        var shown = 0, used: CGFloat = 0
        for height in heights.reversed() {
            let more = used + height + (shown > 0 ? spacing : 0)
            if more > bounds.height - top - kept { break }
            used = more
            shown += 1
        }
        if shown == 0, !heights.isEmpty { shown = 1; used = heights.last! }
        let first = heights.count - shown
        // Older lines have lifted a little from the first line's place and faded there.
        for place in 0..<first {
            subviews[place].place(at: CGPoint(x: bounds.minX, y: bounds.minY + top - Self.lift),
                                  proposal: ProposedViewSize(width: bounds.width, height: heights[place]))
        }
        var y = bounds.minY + top
        for place in first..<heights.count {
            subviews[place].place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(width: bounds.width, height: heights[place]))
            y += heights[place] + spacing
        }
    }

    private func heights(_ subviews: Subviews, width: CGFloat) -> [CGFloat] {
        subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
    }
}

/// One line of the chat: his in a yellow bubble with its corner by him square, yours as plain
/// words on the right, the call's own small and soft in the middle.
private struct CallLine: View {
    let message: Call.Message

    var body: some View {
        switch message.who {
        case .call:
            Text(message.text)
                .font(Cosy.Words.small)
                .foregroundColor(Cosy.Colour.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        case .him:
            Text(message.text)
                .font(Cosy.Words.line)
                .lineSpacing(Cosy.Words.lineSpacing)
                .foregroundColor(Cosy.Colour.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(Cosy.Space.linePad)
                .background(CosyLineShape().fill(Cosy.Colour.tag))
                .padding(.trailing, 72)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .you:
            Text(message.text)
                .font(Cosy.Words.line)
                .lineSpacing(Cosy.Words.lineSpacing)
                .foregroundColor(Cosy.Colour.ink)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 72)
                .padding(.trailing, Cosy.Space.yourSide - Cosy.Space.paneSide)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

/// He is typing: three dots in a small yellow line of his.
private struct TypingDots: View {
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { dot in
                    let wave = calm ? 0 : max(0, sin((t * 2 * .pi / 1.1) - Double(dot) * 0.7))
                    Circle()
                        .fill(Cosy.Colour.tagInk)
                        .frame(width: 6, height: 6)
                        .opacity(0.35 + 0.5 * wave)
                        .offset(y: -2 * wave)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 36)
            .background(CosyLineShape().fill(Cosy.Colour.tag))
        }
        .fixedSize()
    }
}

/// The second tab: the app's settings. The user (12 Dec 2026): "This screen for the
/// settings is where the configurations should be ... It's an actual settings page for you
/// to configure this app." Your pet (the cat, or a 3D model of your own), today's hours,
/// the banned sites, and what macOS lets him see.
/// Every change is kept as it is made: there is nothing to save. (It used to list made-up
/// facts about the call, "Muted by the host" and so on, with nothing to change.)
private struct CallSettings: View {
    @ObservedObject var call: ManagerCall
    @ObservedObject private var host = ManagerHost.shared
    @State private var adding = ""
    @State private var sights: [ManagerHost.Sight] = []
    @State private var pet = PetPicker.picked
    @State private var petTrouble: String?
    @FocusState private var typing: Bool
    /// A picture cannot draw a scrolling view, so there the rows are drawn bare.
    @Environment(\.islandPicture) private var picture

    var body: some View {
        Group {
            if picture {
                // `-islandPicturesDown 300` on a picture launch draws the page as if it
                // had been scrolled that far, to check what is under the fold.
                rows.fixedSize(horizontal: false, vertical: true)
                    .offset(y: -UserDefaults.standard.double(forKey: "islandPicturesDown"))
            } else {
                ScrollView(.vertical, showsIndicators: false) { rows }
            }
        }
        .task { sights = await host.sights() }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: Cosy.Space.settingGap) {
            setting("Your pet") {
                CosyFlow {
                    Button("Cat") {
                        guard !host.practice else { return }
                        PetPicker.useCat()
                        pet = nil
                        petTrouble = nil
                        call.stay()
                    }
                    .buttonStyle(CosyChipStyle(strong: pet == nil))
                    if let pet {
                        // The one in use: nothing to press.
                        Text(pet)
                            .font(Cosy.Words.small)
                            .foregroundColor(Cosy.Colour.tagInk)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 150)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(Cosy.Space.chipPad)
                            .background(Capsule().fill(Cosy.Colour.tag))
                    }
                    Button("Upload your own") {
                        guard !host.practice else { return }
                        call.stay()
                        PetPicker.upload { trouble in
                            petTrouble = trouble
                            pet = PetPicker.picked
                            call.stay()
                        }
                    }
                    .buttonStyle(CosyChipStyle())
                }
                if let petTrouble {
                    Text(petTrouble)
                        .font(Cosy.Words.small)
                        .foregroundColor(Cosy.Colour.mark)
                }
            }
            setting("Working today") {
                Text(today)
                    .font(Cosy.Words.line)
                    .foregroundColor(Cosy.Colour.ink)
                CosyFlow {
                    ForEach(Hours.choices(now: Date()), id: \.title) { hours in
                        Button(hours.title) {
                            host.work(until: hours.ends)
                            call.stay()
                        }
                        .buttonStyle(CosyChipStyle())
                    }
                }
            }
            setting("Banned") {
                CosyFlow {
                    ForEach(host.blockList, id: \.self) { entry in
                        Button {
                            host.unblock(entry)
                            call.stay()
                        } label: {
                            HStack(spacing: 6) {
                                Text(entry)
                                Image(systemName: "xmark")
                                    .font(Cosy.Words.icon(8))
                                    .foregroundColor(Cosy.Colour.muted)
                            }
                        }
                        .buttonStyle(CosyChipStyle())
                        .help("Take \(entry) off the list")
                    }
                }
                HStack(spacing: Cosy.Space.chipGap) {
                    Group {
                        if picture {
                            // A picture cannot draw a box to type in: its words stand in.
                            Text(Self.addHint)
                                .foregroundColor(Cosy.Colour.muted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            TextField(Self.addHint, text: $adding)
                                .textFieldStyle(.plain)
                                .foregroundColor(Cosy.Colour.ink)
                                .focused($typing)
                                .onSubmit(add)
                                .onChange(of: adding) { _, _ in call.stay() }
                        }
                    }
                    .font(Cosy.Words.small)
                    .padding(Cosy.Space.chipPad)
                    .background(Capsule().fill(Cosy.Colour.field))
                    .contentShape(Capsule())
                    .simultaneousGesture(TapGesture().onEnded {
                        NotificationCenter.default.post(name: .islandTakeKeys, object: nil)
                        typing = true
                    })
                    Button("Add", action: add)
                        .buttonStyle(CosyChipStyle(strong: true))
                        .disabled(BlockList.tidy(adding) == nil)
                }
            }
            setting("He can see") {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(sights) { sight in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(sight.name)
                                .foregroundColor(Cosy.Colour.ink)
                            Spacer(minLength: 8)
                            Text(sight.state)
                                .foregroundColor(sight.canAsk ? Cosy.Colour.mark : Cosy.Colour.accentPicked)
                        }
                        .font(Cosy.Words.small)
                    }
                }
                if sights.contains(where: \.canAsk) {
                    Button("Ask macOS") {
                        host.letHimSee()
                        call.stay()
                        // macOS waits for your click on each: look again a few times.
                        Task { @MainActor in
                            for _ in 0..<6 {
                                try? await Task.sleep(for: .seconds(2.5))
                                sights = await host.sights()
                            }
                        }
                    }
                    .buttonStyle(CosyChipStyle())
                }
            }
            // The scenes the user films. Each is the real thing, and starts once this
            // call has folded away.
            setting("Run-through") {
                Text("Each one is real. A click on him stops it.")
                    .font(Cosy.Words.small)
                    .foregroundColor(Cosy.Colour.muted)
                CosyFlow {
                    Button("All of it") { host.play(.morningRing, all: true) }
                        .buttonStyle(CosyChipStyle(strong: true))
                    ForEach(RunThrough.Scene.allCases, id: \.self) { scene in
                        Button(scene.title) { host.play(scene) }
                            .buttonStyle(CosyChipStyle())
                    }
                }
            }
        }
        .padding(.horizontal, Cosy.Space.paneSide)
        .padding(.vertical, Cosy.Space.paneTop)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private static let addHint = "Add a site, like x.com"

    /// "Watching until 6 pm", or that he is not.
    private var today: String {
        guard let day = host.day, day.isOn(at: Date()) else { return "Not watching" }
        return "Watching until " + Hours.clock(day.ends)
    }

    private func add() {
        guard host.block(adding) else { return }
        adding = ""
        call.stay()
    }

    private func setting<Content: View>(_ name: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Cosy.Space.settingName) {
            Text(name)
                .font(Cosy.Words.small)
                .foregroundColor(Cosy.Colour.tab)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct IslandPictureKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True while the island is being drawn into a picture (`IslandRenderer`).
    var islandPicture: Bool {
        get { self[IslandPictureKey.self] }
        set { self[IslandPictureKey.self] = newValue }
    }
}

// MARK: - Over his picture

private struct CallEndedCurtain: View {
    let length: TimeInterval

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "phone.down.fill")
                .font(Cosy.Words.icon(15))
                .foregroundColor(Cosy.Colour.tab)
            Text(Lines.callEnded)
                .font(Cosy.Words.title)
                .foregroundColor(Cosy.Colour.title)
            Text(Call.clock(length))
                .font(Cosy.Words.small)
                .foregroundColor(Cosy.Colour.tab)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Solid: he has left the picture, as people do when a call ends.
        .background(RoundedRectangle(cornerRadius: CallLayout.tileCorner, style: Cosy.Corner.callStyle).fill(Cosy.Colour.bubble))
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
