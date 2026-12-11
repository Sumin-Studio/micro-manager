import AppKit
import SwiftUI

// MARK: - Notch Pet chrome: Receipt Day's frosted mono
//
// Taken from FUN/receipt-day/design.md and its panel.css: a frosted acrylic panel over the
// desktop, IBM Plex Mono, muted ink, one thermal-receipt red, and cards that read as paper.
// Every island view goes through these tokens; the hub window keeps upstream's look for now.

enum NotchTheme {
    // Ink
    static let ink    = Color(red: 0.169, green: 0.169, blue: 0.165)            // #2B2B2A
    static let inkSoft = ink.opacity(0.8)
    static let muted  = Color(red: 0.541, green: 0.541, blue: 0.525)            // #8A8A86
    static let faint  = ink.opacity(0.10)                                        // hairlines, rings
    static let faintFill = ink.opacity(0.045)                                    // tab strip, secondary fills
    static let hover  = ink.opacity(0.07)

    // Surfaces
    static let pill   = Color.white.opacity(0.85)                                // active tab, inputs
    static let paper  = Color(red: 0.984, green: 0.980, blue: 0.969)            // #FBFAF7 (cards)
    static let paperBack = Color(red: 0.945, green: 0.937, blue: 0.918)         // #F1EFEA
    static let rule   = Color(red: 0.847, green: 0.839, blue: 0.816)            // #D8D6D0
    static let glassWash = Color(red: 0.973, green: 0.969, blue: 0.957).opacity(0.68) // rgba(248,247,244,.68)

    // Accents
    static let accent = Color(red: 0.851, green: 0.278, blue: 0.169)            // #D9472B thermal red
    static let ok     = Color(red: 0.231, green: 0.502, blue: 0.325)            // muted green on paper
    static let warn   = Color(red: 0.776, green: 0.541, blue: 0.129)            // amber on paper
    static let info   = Color(red: 0.271, green: 0.400, blue: 0.651)            // blue on paper

    /// Status tints for card washes: faint so the paper stays paper.
    static func wash(_ c: Color) -> Color { c.opacity(0.10) }

    /// The dot that stands in for him in a picture of an effect. The effects' own colours
    /// and font are not here: each effect keeps its own (see `Effect`).
    static let effectInk    = Color.black

    // Type
    static let fontFamily = "IBM Plex Mono"
    static let cornerPanel: CGFloat = 14
    static let cornerCard: CGFloat = 10
    static let cornerPill: CGFloat = 7

    // MARK: Chrome: his call and his speech bubbles
    //
    // Simon's pick (10 Dec 2026, from a picture of a phone's music player on X): the "chrome"
    // shapes, kept crisp (11 Dec, after a review against the post): panes with one line round
    // each part, a sunk tray for the tabs with the picked tab a tongue cut out of the pane
    // above, almost no drop shadow, and the accent on two things only: the picked tab and the
    // one round button. Its colours were then toned down to a cosy village game's (below).
    // The call (Manager/ManagerCallView), the bubble under the notch (ManagerBubble) and his
    // box on the desk (DeskPetHost.applyStyle) all take these.
    // Soft and warm, after the cosy village game's menus the user gave as the look (11 Dec 2026):
    // cream panes, a warm tan line round each part, brown ink in place of near-black, and
    // one teal accent (the picked tab and the one round button) in place of pink.
    static let chromePanel    = Color(red: 1.000, green: 0.984, blue: 0.937)       // #FFFBEF a pane, and the tongue
    static let chromeTop      = Color(red: 1.000, green: 0.992, blue: 0.965)       // #FFFDF6 a bar: near white at the top
    static let chromeBottom   = Color(red: 0.957, green: 0.933, blue: 0.863)       // #F4EEDC going warm cream at the bottom
    static let chromeTray     = Color(red: 0.937, green: 0.902, blue: 0.812)       // #EFE6CF the sunk tray the tabs sit in
    static let chromeRim      = Color.white                                         // the lit inside of a top edge
    static let chromeEdge     = Color(red: 0.718, green: 0.659, blue: 0.557)       // #B7A88E the warm line round every part
    static let chromeSunk     = Color(red: 0.420, green: 0.333, blue: 0.227).opacity(0.20) // inside a sunk tray's top edge
    static let chromeShadow   = Color(red: 0.290, green: 0.231, blue: 0.169).opacity(0.10) // the little there is, under a knob
    static let chromeKnobTop    = Color(red: 1.000, green: 0.996, blue: 0.980)     // raised parts: knobs, his lines, the name tag
    static let chromeKnobBottom = Color(red: 0.965, green: 0.941, blue: 0.878)     // #F6F0E0

    static let chromeInk      = Color(red: 0.290, green: 0.231, blue: 0.169)       // #4A3B2B titles: cocoa, never black
    static let chromeText     = Color(red: 0.353, green: 0.282, blue: 0.212)       // #5A4836 what he says
    static let chromeTabInk   = Color(red: 0.478, green: 0.416, blue: 0.333)       // #7A6A55 a tab not picked, a knob's icon
    static let chromeMuted    = Color(red: 0.627, green: 0.565, blue: 0.478)       // #A0907A under the title, the call's own lines
    static let chromeDivider  = Color(red: 0.863, green: 0.812, blue: 0.706)       // #DCCFB4 between tabs
    static let chromeBadge    = Color(red: 0.725, green: 0.663, blue: 0.553)       // #B9A98D the small tag by his name
    static let chromeRingTrack = Color(red: 0.878, green: 0.835, blue: 0.745)      // #E0D5BE the dial's horseshoe
    static let chromeRing     = Color(red: 0.549, green: 0.478, blue: 0.384)       // #8C7A62 the part of it left, and its numbers
    static let chromeArtEdge  = Color(red: 0.420, green: 0.333, blue: 0.227).opacity(0.55) // the warm line round his picture

    static let chromeAccent       = Color(red: 0.165, green: 0.616, blue: 0.565)   // #2A9D90 the picked tab
    static let chromeAccentTop    = Color(red: 0.373, green: 0.780, blue: 0.710)   // #5FC7B5 the round button, lit from the top
    static let chromeAccentBottom = Color(red: 0.188, green: 0.651, blue: 0.592)   // #30A697
    static let chromeAccentRim    = Color(red: 0.639, green: 0.886, blue: 0.839)   // #A3E2D6 the lighter ring just inside its edge
    static let chromeAccentEdge   = Color(red: 0.141, green: 0.478, blue: 0.439)   // #247A70 its thin dark outline
    static let chromeAccentInk    = Color(red: 1.000, green: 0.984, blue: 0.937)   // #FFFBEF its icon, in cream

    // His picture's ground, until the office scene from Blender is behind him.
    static let chromeArtTop     = Color(red: 0.863, green: 0.937, blue: 0.894)     // #DCEFE4 a soft mint sky
    static let chromeArtBottom  = Color(red: 0.957, green: 0.922, blue: 0.827)     // #F4EBD3

    static let chromeLine: CGFloat = 1

    static let chromeTitle = Font.system(size: 15.5, weight: .heavy)
    static let chromeSay   = Font.system(size: 13, weight: .semibold)               // his words in a bubble
    static let chromeBody  = Font.system(size: 12.5, weight: .medium)               // the chat's lines
    static let chromeSmall = Font.system(size: 11, weight: .semibold)
    static let chromeTab   = Font.system(size: 13, weight: .heavy)
    static let chromeTabSmall = Font.system(size: 11.5, weight: .heavy)            // tabs, when the full size will not fit
    static let chromeCount = Font.system(size: 13, weight: .bold).width(.condensed) // the call's clock, a dial's numbers
    static let chromeTag   = Font.system(size: 8.5, weight: .black)
    /// An icon on a knob or button, sized to it.
    static func chromeIcon(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy) }
    /// The same for the desk box, which is AppKit.
    static var chromeSayNS: NSFont { .systemFont(ofSize: 13, weight: .semibold) }
    static var chromeSmallNS: NSFont { .systemFont(ofSize: 11, weight: .semibold) }
    static var chromeTabNS: NSFont { .systemFont(ofSize: 13, weight: .heavy) }
    static var chromeTabSmallNS: NSFont { .systemFont(ofSize: 11.5, weight: .heavy) }

    static let cornerBubble: CGFloat = 18

    // MARK: The video call look: his call and his words
    //
    // Simon, 11 Dec 2026: "replicate google meets calling UI for now and when it's speaking no
    // BG u just text on bg". So the call is a dark video call laid out as the usual meeting app
    // has it (his picture, the round mic and camera buttons with the red hang-up in a row along
    // the bottom, the chat at the side with no bubbles), and whatever he says, under the notch,
    // on the desk or in the chat, is words alone with no box behind them. Words that can land
    // on anything (the notch, the desk) carry a soft dark shadow so they read on any picture.
    // Plain greys and the usual call colours, nothing taken from another app's art or font.
    // The chrome tokens above stay for when the designed look comes back.
    static let meetSurface  = Color(red: 0.125, green: 0.129, blue: 0.141)          // #202124 the call's ground
    static let meetTile     = Color(red: 0.235, green: 0.251, blue: 0.263)          // #3C4043 his picture's ground, a button
    static let meetTileDeep = Color(red: 0.176, green: 0.184, blue: 0.192)          // #2D2F31 the bottom of his picture
    static let meetHover    = Color(red: 0.290, green: 0.306, blue: 0.318)          // #4A4E51 a button under the mouse
    static let meetInk      = Color(red: 0.910, green: 0.918, blue: 0.929)          // #E8EAED words
    static let meetMuted    = Color(red: 0.604, green: 0.627, blue: 0.651)          // #9AA0A6 times, the call's own lines
    static let meetRed      = Color(red: 0.918, green: 0.263, blue: 0.208)          // #EA4335 hang up, mic and camera off, decline
    static let meetGreen    = Color(red: 0.118, green: 0.557, blue: 0.243)          // #1E8E3E pick up
    static let meetBlue     = Color(red: 0.541, green: 0.706, blue: 0.973)          // #8AB4F8 the first answer, the open chat, the ring
    static let meetBlueInk  = meetSurface                                            // words on the blue
    static let meetSpeaking = Color(red: 0.102, green: 0.451, blue: 0.910)          // #1A73E8 round him while he talks
    static let meetShade    = Color.black.opacity(0.75)                              // round words that can land on anything
    static let meetShadeSoft = Color.black.opacity(0.35)

    static let meetTitle  = Font.system(size: 15, weight: .semibold)                // his name while it rings
    static let meetName   = Font.system(size: 12.5, weight: .semibold)              // a name in the chat, on his picture
    static let meetText   = Font.system(size: 12.5, weight: .regular)               // a chat line
    static let meetSay    = Font.system(size: 14.5, weight: .semibold)              // his words on their own, under the notch
    static let meetSmall  = Font.system(size: 11.5, weight: .medium)                // times, the call's own lines, the band
    static let meetButton = Font.system(size: 12.5, weight: .semibold)              // an answer
    static let meetClock  = Font.system(size: 13, weight: .medium).monospacedDigit() // the time, bottom left
    static func meetIcon(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold) }
    /// The same for the desk box, which is AppKit.
    static var meetSayNS: NSFont { .systemFont(ofSize: 14.5, weight: .semibold) }
    static var meetSmallNS: NSFont { .systemFont(ofSize: 11.5, weight: .medium) }
    static var meetButtonNS: NSFont { .systemFont(ofSize: 12.5, weight: .semibold) }
    /// How tall an answer is, and a round button.
    static let meetAnswerHeight: CGFloat = 30
    static let meetButtonSize: CGFloat = 40
}

extension NSFont {
    /// The system font, rounded (SF Pro Rounded), as on the post's tabs.
    static func rounded(size: CGFloat, weight: NSFont.Weight) -> NSFont {
        let plain = NSFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = plain.fontDescriptor.withDesign(.rounded) else { return plain }
        return NSFont(descriptor: descriptor, size: size) ?? plain
    }
}

extension Font {
    /// IBM Plex Mono at the given size and weight (Regular, Medium, SemiBold are bundled; other
    /// weights snap to the nearest). Falls back to the system monospace if the font isn't loaded.
    static func plex(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        let name: String
        switch weight {
        case .ultraLight, .thin, .light, .regular: name = "IBMPlexMono-Regular"
        case .medium: name = "IBMPlexMono-Medium"
        default: name = "IBMPlexMono-SemiBold"
        }
        if plexAvailable { return .custom(name, size: size) }
        return .system(size: size, weight: weight, design: .monospaced)
    }
    /// Looked up once: the bundled TTFs register at launch through ATSApplicationFontsPath.
    private static let plexAvailable: Bool = NSFont(name: "IBMPlexMono-Regular", size: 12) != nil
}

/// macOS vibrancy under the island when it is expanded (Receipt Day: `vibrancy: 'under-window'`).
struct FrostedBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover
        v.blendingMode = .behindWindow
        v.state = .active
        v.isEmphasized = false
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// The island's expanded surface: vibrancy, a paper-white wash with a soft highlight at the top,
/// and a half-point inner rim, clipped to the island shape.
struct FrostedPanel<S: Shape>: View {
    let shape: S
    var body: some View {
        ZStack {
            // The shadow is its own layer: SwiftUI cannot rasterise the AppKit backdrop into a shadow.
            shape.fill(Color.black.opacity(0.001)).shadow(color: .black.opacity(0.18), radius: 18, y: 8)
            ZStack {
                FrostedBackdrop()
                NotchTheme.glassWash
                RadialGradient(colors: [Color.white.opacity(0.42), .clear], center: .top, startRadius: 0, endRadius: 420)
            }
            .clipShape(shape)
            .overlay(shape.stroke(Color.white.opacity(0.55), lineWidth: 0.5))
        }
    }
}

// MARK: - Chrome parts (the call and his speech bubbles)

/// A bar, crisp: white at the top going lavender, the inside of its top edge lit, and one thin
/// grey line round it. `lift` is a shadow under it, 0 (the default) for none: the post has
/// almost none.
struct ChromeSurface<S: Shape>: View {
    let shape: S
    var lift: CGFloat = 0

    var body: some View {
        shape
            .fill(LinearGradient(colors: [NotchTheme.chromeTop, NotchTheme.chromeBottom], startPoint: .top, endPoint: .bottom))
            .overlay(shape.stroke(LinearGradient(colors: [NotchTheme.chromeRim, NotchTheme.chromeRim.opacity(0)],
                                                 startPoint: .top, endPoint: .center), lineWidth: 3).clipShape(shape))
            .overlay(shape.stroke(NotchTheme.chromeEdge, lineWidth: NotchTheme.chromeLine))
            .shadow(color: lift > 0 ? NotchTheme.chromeShadow : .clear, radius: lift, y: lift * 0.4)
    }
}

/// Something standing up off a pane: a white knob, his lines, the name tag. A thin grey line
/// and the faintest shadow.
struct ChromeRaised<S: Shape>: View {
    let shape: S

    var body: some View {
        shape
            .fill(LinearGradient(colors: [NotchTheme.chromeKnobTop, NotchTheme.chromeKnobBottom], startPoint: .top, endPoint: .bottom))
            .overlay(shape.stroke(NotchTheme.chromeEdge, lineWidth: NotchTheme.chromeLine))
            .shadow(color: NotchTheme.chromeShadow, radius: 1, y: 0.75)
    }
}

/// Something pressed into a pane: the tray the tabs sit in, your lines in the chat.
struct ChromeSunk<S: Shape>: View {
    let shape: S

    var body: some View {
        shape
            .fill(NotchTheme.chromeTray.shadow(.inner(color: NotchTheme.chromeSunk, radius: 2, y: 1.25)))
            .overlay(shape.stroke(NotchTheme.chromeEdge, lineWidth: NotchTheme.chromeLine))
    }
}

/// A pane with a tray along its bottom for tabs, as the post's screen over its tab bar: the
/// pane near white, the tray sunk and lavender, one thin grey line round the whole and along
/// the tray's top. The picked tab's `ChromeTongue` is cut out of the pane above it.
/// `tray` is the tray's height, 0 for none. `edged: false` leaves the line round it to the
/// caller, to draw over what sits in the pane.
struct ChromePane: View {
    var corner: CGFloat = NotchTheme.cornerBubble
    var tray: CGFloat = 0
    var lift: CGFloat = 0
    var edged = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        ZStack(alignment: .bottom) {
            shape.fill(NotchTheme.chromePanel)
            if tray > 0 {
                // Wider and deeper than the pane, so its sunk shadow only shows along the top.
                Rectangle()
                    .fill(NotchTheme.chromeTray.shadow(.inner(color: NotchTheme.chromeSunk, radius: 2.5, y: 1.5)))
                    .padding(.horizontal, -6)
                    .padding(.bottom, -6)
                    .frame(height: tray)
                    .overlay(alignment: .top) {
                        // Centred on the tray's top, where the tongue's own line meets it.
                        Rectangle().fill(NotchTheme.chromeEdge).frame(height: NotchTheme.chromeLine)
                            .offset(y: -NotchTheme.chromeLine / 2)
                    }
            }
        }
        .clipShape(shape)
        .overlay(shape.stroke(NotchTheme.chromeEdge, lineWidth: NotchTheme.chromeLine).opacity(edged ? 1 : 0))
        .shadow(color: lift > 0 ? NotchTheme.chromeShadow : .clear, radius: lift, y: lift * 0.4)
    }
}

/// The picked tab: the pane above flowing down into the tray as a tongue, with soft inward
/// curves where it leaves the tray's top line. Drawn as the picked tab's background, widened by
/// `flare` each side and reaching up to the tray's top. On the first tab its left curve runs
/// past the pane's edge and is cut by it, so the pane flows straight down into the tongue, as
/// the post's "Home" does.
struct ChromeTongue: View {
    static let flare: CGFloat = 15
    var flare: CGFloat = ChromeTongue.flare
    var corner: CGFloat = 12

    var body: some View {
        ZStack {
            TongueShape(flare: flare, corner: corner, closed: true).fill(NotchTheme.chromePanel)
            TongueShape(flare: flare, corner: corner, closed: false)
                .stroke(NotchTheme.chromeEdge, style: StrokeStyle(lineWidth: NotchTheme.chromeLine, lineCap: .round))
        }
    }
}

/// The tongue's outline: down from the tray's top line on the left, round the bottom and back
/// up on the right. `closed` closes it along the top (and a hair above it, to cover the line).
struct TongueShape: Shape {
    var flare: CGFloat
    var corner: CGFloat
    var closed: Bool

    func path(in r: CGRect) -> Path {
        let left = r.minX + flare, right = r.maxX - flare, top = r.minY, bottom = r.maxY
        let round = min(corner, (right - left) / 2, (bottom - top - flare))
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: top))
        p.addCurve(to: CGPoint(x: left, y: top + flare), control1: CGPoint(x: r.minX + flare * 0.62, y: top),
                   control2: CGPoint(x: left, y: top + flare * 0.38))
        p.addLine(to: CGPoint(x: left, y: bottom - round))
        p.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left + round, y: bottom), radius: round)
        p.addLine(to: CGPoint(x: right - round, y: bottom))
        p.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right, y: bottom - round), radius: round)
        p.addLine(to: CGPoint(x: right, y: top + flare))
        p.addCurve(to: CGPoint(x: r.maxX, y: top), control1: CGPoint(x: right, y: top + flare * 0.38),
                   control2: CGPoint(x: r.maxX - flare * 0.62, y: top))
        if closed {
            p.addLine(to: CGPoint(x: r.maxX, y: top - 1))
            p.addLine(to: CGPoint(x: r.minX, y: top - 1))
            p.closeSubpath()
        }
        return p
    }
}

/// The one round accent button, as the post's play button: a teal dome lit from the top, a
/// lighter ring just inside its edge and a thin dark-teal line round it, and a big cream
/// icon pressed into it. No shine.
struct ChromeGlossButton: View {
    let symbol: String
    var size: CGFloat = 46
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [NotchTheme.chromeAccentTop, NotchTheme.chromeAccentBottom],
                                         startPoint: .top, endPoint: .bottom))
                Circle()
                    .strokeBorder(NotchTheme.chromeAccentRim.opacity(0.85), lineWidth: 1.5)
                    .padding(0.75)
                Circle()
                    .strokeBorder(NotchTheme.chromeAccentEdge, lineWidth: 0.9)
                Image(systemName: symbol)
                    .font(NotchTheme.chromeIcon(size * 0.42))
                    .foregroundStyle(NotchTheme.chromeAccentInk.shadow(.drop(color: NotchTheme.chromeAccentEdge.opacity(0.6), radius: 0.6, y: 0.8)))
            }
            .frame(width: size, height: size)
            .shadow(color: NotchTheme.chromeShadow, radius: 1.5, y: 1)
            .contentShape(Circle())
        }
        .buttonStyle(ChromePressStyle())
        .help(help)
    }
}

/// A raised white knob with a thick horseshoe gauge round it, open at the bottom, as the post's
/// time-left dial. The dark part is `left` of the whole, from the bottom left round.
struct ChromeDial<Label: View>: View {
    let left: Double
    var tint: Color = NotchTheme.chromeRing
    var size: CGFloat = 46
    @ViewBuilder let label: Label

    var body: some View {
        let width = size * 0.1, sweep = 0.75
        ZStack {
            ChromeRaised(shape: Circle())
            Circle()
                .trim(from: 0, to: sweep)
                .stroke(NotchTheme.chromeRingTrack, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(135))
                .padding(size * 0.15)
            Circle()
                .trim(from: 0, to: sweep * max(0, min(1, left)))
                .stroke(tint, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(135))
                .padding(size * 0.15)
            label
        }
        .frame(width: size, height: size)
    }
}

/// Buttons lift a touch under the mouse and sink when pressed.
struct ChromePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ChromePressed(configuration: configuration)
    }
}

private struct ChromePressed: View {
    let configuration: ButtonStyle.Configuration
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        configuration.label
            .brightness(hovering && enabled && !configuration.isPressed ? 0.03 : 0)
            .scaleEffect(configuration.isPressed ? 0.93 : hovering && enabled ? 1.04 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .onHover { hovering = $0 }
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: hovering)
    }
}

// MARK: - Video call parts (the call and his words)

extension View {
    /// Words with no box behind them, readable on any picture, light ones too: a thin dark edge
    /// close round the letters (two tight shadows) and a soft one wider out, as captions have.
    func meetLegible() -> some View {
        shadow(color: NotchTheme.meetShade, radius: 1)
            .shadow(color: NotchTheme.meetShade, radius: 1.2)
            .shadow(color: NotchTheme.meetShadeSoft, radius: 6)
    }
}

/// A round call button: a grey disc (red when it is off) with a white icon. `wide` makes it the
/// hang-up's pill.
struct MeetRoundButton: View {
    let symbol: String
    var fill: Color = NotchTheme.meetTile
    var wide = false
    let help: String
    let action: () -> Void

    var body: some View {
        let size = NotchTheme.meetButtonSize
        Button(action: action) {
            Image(systemName: symbol)
                .font(NotchTheme.meetIcon(size * 0.4))
                .foregroundColor(.white)
                .frame(width: wide ? size * 1.4 : size, height: size)
                .background(Capsule(style: .continuous).fill(fill))
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(MeetPressStyle())
        .help(help)
    }
}

/// Buttons go a touch lighter under the mouse and sink when pressed.
struct MeetPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        MeetPressed(configuration: configuration)
    }
}

private struct MeetPressed: View {
    let configuration: ButtonStyle.Configuration
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        configuration.label
            .brightness(hovering && enabled && !configuration.isPressed ? 0.06 : 0)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .onHover { hovering = $0 }
            .animation(.spring(response: 0.2, dampingFraction: 0.75), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.15), value: hovering)
    }
}
