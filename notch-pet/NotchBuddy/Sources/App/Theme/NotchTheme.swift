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
    // Simon's pick (10 Dec 2026, from a picture of a phone's music player on X): a light Y2K
    // "chrome" look, kept crisp (11 Dec, after a review against the post): near-white panes
    // with one thin grey line round each part, a sunk lavender tray for the tabs with the
    // picked tab a white tongue cut out of the pane above, almost no drop shadow, and pink on
    // two things only: the picked tab and the one strong pink button.
    // The call (Manager/ManagerCallView), the bubble under the notch (ManagerBubble) and his
    // box on the desk (DeskPetHost.applyStyle) all take these.
    static let chromePanel    = Color(red: 0.984, green: 0.973, blue: 0.992)       // #FBF8FD a pane, and the tongue
    static let chromeTop      = Color.white                                         // a bar: white at the top
    static let chromeBottom   = Color(red: 0.945, green: 0.925, blue: 0.965)       // #F1ECF6 going lavender at the bottom
    static let chromeTray     = Color(red: 0.918, green: 0.894, blue: 0.941)       // #EAE4F0 the sunk tray the tabs sit in
    static let chromeRim      = Color.white                                         // the lit inside of a top edge
    static let chromeEdge     = Color(red: 0.663, green: 0.643, blue: 0.682)       // #A9A4AE the thin line round every part
    static let chromeSunk     = Color(red: 0.420, green: 0.380, blue: 0.478).opacity(0.22) // inside a sunk tray's top edge
    static let chromeShadow   = Color(red: 0.227, green: 0.204, blue: 0.259).opacity(0.10) // the little there is, under a knob
    static let chromeKnobTop    = Color.white                                       // raised parts: knobs, his lines, the name tag
    static let chromeKnobBottom = Color(red: 0.953, green: 0.937, blue: 0.965)     // #F3EFF6

    static let chromeInk      = Color(red: 0.075, green: 0.067, blue: 0.086)       // #131116 titles
    static let chromeText     = Color(red: 0.180, green: 0.173, blue: 0.196)       // #2E2C32 what he says
    static let chromeTabInk   = Color(red: 0.333, green: 0.318, blue: 0.357)       // #55515B a tab not picked, a knob's icon
    static let chromeMuted    = Color(red: 0.522, green: 0.506, blue: 0.549)       // #85818C under the title, the call's own lines
    static let chromeDivider  = Color(red: 0.812, green: 0.788, blue: 0.839)       // #CFC9D6 between tabs
    static let chromeBadge    = Color(red: 0.580, green: 0.565, blue: 0.604)       // #94909A the small tag by his name
    static let chromeRingTrack = Color(red: 0.796, green: 0.780, blue: 0.812)      // #CBC7CF the dial's horseshoe
    static let chromeRing     = Color(red: 0.431, green: 0.416, blue: 0.455)       // #6E6A74 the part of it left, and its numbers
    static let chromeArtEdge  = Color(red: 0.231, green: 0.212, blue: 0.251).opacity(0.6) // the dark line round his picture

    static let chromePink       = Color(red: 0.918, green: 0.267, blue: 0.471)     // #EA4478 the picked tab
    static let chromePinkTop    = Color(red: 0.969, green: 0.463, blue: 0.624)     // #F7769F the pink button, lit from the top
    static let chromePinkBottom = Color(red: 0.910, green: 0.282, blue: 0.498)     // #E8487F
    static let chromePinkRim    = Color(red: 1.000, green: 0.620, blue: 0.753)     // #FF9EC0 the lighter ring just inside its edge
    static let chromePinkEdge   = Color(red: 0.702, green: 0.094, blue: 0.298)     // #B3184C its thin dark outline
    static let chromePinkInk    = Color(red: 0.545, green: 0.078, blue: 0.149)     // #8B1426 the big icon pressed into it

    /// His picture's ground, until the office scene from Blender goes there: pale sky to lilac.
    static let chromeArtTop     = Color(red: 0.851, green: 0.910, blue: 0.984)     // #D9E8FB
    static let chromeArtBottom  = Color(red: 0.949, green: 0.851, blue: 0.957)     // #F2D9F4

    /// The thin line round every part.
    static let chromeLine: CGFloat = 0.75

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

/// The one pink button, as the post's play button: a strong pink dome lit from the top, a
/// lighter ring just inside its edge and a thin dark-pink line round it, and a big deep-red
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
                    .fill(LinearGradient(colors: [NotchTheme.chromePinkTop, NotchTheme.chromePinkBottom],
                                         startPoint: .top, endPoint: .bottom))
                Circle()
                    .strokeBorder(NotchTheme.chromePinkRim.opacity(0.85), lineWidth: 1.5)
                    .padding(0.75)
                Circle()
                    .strokeBorder(NotchTheme.chromePinkEdge, lineWidth: 0.9)
                Image(systemName: symbol)
                    .font(NotchTheme.chromeIcon(size * 0.42))
                    .foregroundStyle(NotchTheme.chromePinkInk.shadow(.inner(color: .black.opacity(0.4), radius: 1.2, y: 1.2)))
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
