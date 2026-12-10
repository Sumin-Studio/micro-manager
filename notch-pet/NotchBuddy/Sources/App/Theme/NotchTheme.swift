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
    // "chrome" look. Pearly white going lavender and pink, raised white knobs with a lit top
    // edge, one glossy pink button, and a tab bar whose picked tab stands up and goes pink.
    // The call (Manager/ManagerCallView), the bubble under the notch (ManagerBubble) and his
    // box on the desk (DeskPetHost.applyStyle) all take these.
    static let chromeTop      = Color(red: 0.996, green: 0.992, blue: 1.000)       // #FEFDFF pearl
    static let chromeBottom   = Color(red: 0.933, green: 0.914, blue: 0.957)       // #EEE9F4 pale lavender
    static let chromeBlush    = Color(red: 0.984, green: 0.851, blue: 0.918)       // #FBD9EA the pink glow low on the right
    static let chromeRim      = Color.white                                         // the lit top edge
    static let chromeEdge     = Color(red: 0.827, green: 0.800, blue: 0.863)       // #D3CCDC the shaded bottom edge
    static let chromeSunk     = Color(red: 0.588, green: 0.541, blue: 0.651).opacity(0.38) // inside a sunk panel's top edge
    static let chromeShadow   = Color(red: 0.333, green: 0.278, blue: 0.408).opacity(0.20) // under anything raised
    static let chromeKnobTop    = Color.white                                       // raised parts: knobs, his lines, tabs
    static let chromeKnobBottom = Color(red: 0.929, green: 0.914, blue: 0.941)     // #EDE9F0

    static let chromeInk      = Color(red: 0.067, green: 0.063, blue: 0.075)       // #111013 titles
    static let chromeText     = Color(red: 0.180, green: 0.173, blue: 0.196)       // #2E2C32 what he says
    static let chromeMuted    = Color(red: 0.522, green: 0.506, blue: 0.549)       // #85818C under the title, icons
    static let chromeDivider  = Color(red: 0.820, green: 0.800, blue: 0.847)       // #D1CCD8 between tabs
    static let chromeBadge    = Color(red: 0.694, green: 0.678, blue: 0.718)       // #B1ADB7 the small tag by his name
    static let chromeRingTrack = Color(red: 0.882, green: 0.867, blue: 0.898)      // #E1DDE5
    static let chromeRing     = Color(red: 0.490, green: 0.475, blue: 0.518)       // #7D7984 the clock's ring

    static let chromePink       = Color(red: 0.918, green: 0.267, blue: 0.471)     // #EA4478 the picked tab, your lines, the countdown
    static let chromeGlossTop   = Color(red: 1.000, green: 0.573, blue: 0.690)     // #FF92B0 the glossy button
    static let chromeGlossBottom = Color(red: 0.890, green: 0.192, blue: 0.392)    // #E33164
    static let chromeGlossHalo  = Color(red: 0.988, green: 0.835, blue: 0.878)     // #FCD5E0 the pale ring round it
    static let chromeGlossInk   = Color(red: 0.537, green: 0.071, blue: 0.188)     // #891230 the icon on it
    static let chromeShine      = Color.white.opacity(0.62)                         // the highlight on anything glossy

    /// His picture's ground, until the office scene from Blender goes there: pale sky to lilac.
    static let chromeArtTop     = Color(red: 0.851, green: 0.910, blue: 0.984)     // #D9E8FB
    static let chromeArtBottom  = Color(red: 0.949, green: 0.851, blue: 0.957)     // #F2D9F4

    static let chromeTitle = Font.system(size: 15, weight: .bold)
    static let chromeSay   = Font.system(size: 13, weight: .medium)                 // his words in a bubble
    static let chromeBody  = Font.system(size: 12.5, weight: .regular)              // the chat's lines
    static let chromeSmall = Font.system(size: 11, weight: .medium)
    static let chromeTab   = Font.system(size: 12.5, weight: .bold, design: .rounded)
    static let chromeCount = Font.system(size: 12.5, weight: .bold).width(.condensed)
    static let chromeTag   = Font.system(size: 8.5, weight: .heavy, design: .rounded)
    /// An icon on a knob or button, sized to it.
    static func chromeIcon(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy) }
    /// The same for the desk box, which is AppKit.
    static var chromeSayNS: NSFont { .systemFont(ofSize: 13, weight: .medium) }
    static var chromeSmallNS: NSFont { .systemFont(ofSize: 11, weight: .medium) }
    static var chromeTabNS: NSFont { .rounded(size: 12, weight: .bold) }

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

/// A pearly surface: white at the top going lavender, a pink glow low on the right, a lit top
/// edge and a shaded bottom one. `lift` is the soft shadow under it (0 for none), `glow` how
/// far the pink reaches.
struct ChromeSurface<S: Shape>: View {
    let shape: S
    var lift: CGFloat = 14
    var glow: CGFloat = 260

    var body: some View {
        shape
            .fill(LinearGradient(colors: [NotchTheme.chromeTop, NotchTheme.chromeBottom], startPoint: .top, endPoint: .bottom))
            .overlay(shape.fill(RadialGradient(colors: [NotchTheme.chromeBlush, NotchTheme.chromeBlush.opacity(0)],
                                               center: UnitPoint(x: 0.94, y: 1.15), startRadius: 0, endRadius: glow)))
            .overlay(shape.stroke(LinearGradient(colors: [NotchTheme.chromeRim, NotchTheme.chromeEdge],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .shadow(color: lift > 0 ? NotchTheme.chromeShadow : .clear, radius: lift, y: lift * 0.45)
    }
}

/// Something standing up off the surface: a white knob, a tab, his lines.
struct ChromeRaised<S: Shape>: View {
    let shape: S

    var body: some View {
        shape
            .fill(LinearGradient(colors: [NotchTheme.chromeKnobTop, NotchTheme.chromeKnobBottom], startPoint: .top, endPoint: .bottom))
            .overlay(shape.stroke(LinearGradient(colors: [NotchTheme.chromeRim, NotchTheme.chromeEdge],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 0.75))
            .shadow(color: NotchTheme.chromeShadow, radius: 3, y: 1.5)
    }
}

/// Something pressed into the surface: the chat's ground.
struct ChromeSunk<S: Shape>: View {
    let shape: S

    var body: some View {
        shape
            .fill(NotchTheme.chromeBottom.shadow(.inner(color: NotchTheme.chromeSunk, radius: 3, y: 1.5)))
            .overlay(shape.stroke(LinearGradient(colors: [NotchTheme.chromeEdge, NotchTheme.chromeRim],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 0.75))
    }
}

/// The one glossy button, as the post's play button: a pale pink ring, a pink dome lit from
/// the top, and the icon in deep red.
struct ChromeGlossButton: View {
    let symbol: String
    var size: CGFloat = 44
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(NotchTheme.chromeGlossHalo)
                    .shadow(color: NotchTheme.chromeShadow, radius: 3, y: 1.5)
                Circle()
                    .fill(LinearGradient(colors: [NotchTheme.chromeGlossTop, NotchTheme.chromeGlossBottom],
                                         startPoint: .top, endPoint: .bottom))
                    .padding(size * 0.08)
                // The shine: an oval of light on its top half.
                Ellipse()
                    .fill(LinearGradient(colors: [NotchTheme.chromeShine, NotchTheme.chromeShine.opacity(0)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: size * 0.56, height: size * 0.32)
                    .offset(y: -size * 0.19)
                Image(systemName: symbol)
                    .font(NotchTheme.chromeIcon(size * 0.32))
                    .foregroundColor(NotchTheme.chromeGlossInk)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(ChromePressStyle())
        .help(help)
    }
}

/// A raised white knob with a ring round its edge, as the post's time-left dial. The ring
/// shows `left` of the whole, ending at the top.
struct ChromeDial<Label: View>: View {
    let left: Double
    var tint: Color = NotchTheme.chromeRing
    var size: CGFloat = 44
    @ViewBuilder let label: Label

    var body: some View {
        ZStack {
            ChromeRaised(shape: Circle())
            Circle()
                .stroke(NotchTheme.chromeRingTrack, lineWidth: 3)
                .padding(5)
            Circle()
                .trim(from: 1 - max(0, min(1, left)), to: 1)
                .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(5)
            label
        }
        .frame(width: size, height: size)
    }
}

/// One tab of a chrome tab bar. The picked one stands up and goes pink, as the post's "Home",
/// and the rest lie flat. `raised` stands every one up, for tabs that have wrapped to rows.
struct ChromeTabStyle: ButtonStyle {
    var picked = false
    var raised = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(NotchTheme.chromeTab)
            .foregroundColor(picked ? NotchTheme.chromePink : NotchTheme.chromeText)
            .lineLimit(1)
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background {
                if picked || raised { ChromeRaised(shape: Capsule(style: .continuous)) }
            }
            .contentShape(Capsule(style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Pressed buttons sink a little.
struct ChromePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
