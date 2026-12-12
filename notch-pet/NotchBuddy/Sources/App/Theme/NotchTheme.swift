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

// MARK: - The cosy system: his call and his words
//
// Simon's redesign in Figma (11 Dec 2026, "Island" 17:233 in the call-and-bubbles file, and the
// "Speech bubble" 13:135 he also liked), made into one system. Frosted cream glass for the
// island; a near-white pane for the chat with its picked tab growing out of the top like a
// folder's; his picture with big round corners and a thin warm line; a tilted yellow name tag;
// pale glass buttons and one glossy teal one; his lines in yellow, yours as plain words; and
// out of the call, a soft cream speech bubble with no outline, the name tag on its corner, a
// coral arrow, a tail when he is on the desk, and your answers in a cream card with a coral
// pointer. Rounded system type in warm brown, never black. Inspired by a cosy village game,
// never copied from it. Every number here comes from the Figma file; `docs/DESIGN-SYSTEM.md`
// lists them with their Figma names. The call (Manager/ManagerCallView), the bubble under the
// notch (ManagerBubble) and his box on the desk (DeskPetHost.applyStyle) take only these.

enum Cosy {
    /// sRGB from a hex number, so each colour reads as it is written in Figma.
    static func hex(_ value: UInt32, _ alpha: Double = 1) -> Color {
        Color(.sRGB, red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255,
              blue: Double(value & 0xFF) / 255, opacity: alpha)
    }

    enum Colour {
        // The island: frosted glass, tinted cream.
        static let glassTop    = hex(0xFFFDF6, 0.64)   // bar/top, over the frost
        static let glassBottom = hex(0xF4EEDC, 0.64)   // bar/bottom
        static let glassEdge   = hex(0x928C82, 0.56)   // the thin line round the island and his picture's edge
        // The chat pane and the picked tab, one shape.
        static let pane        = hex(0xFFFDFD, 0.80)
        // His picture.
        static let pictureLine = hex(0x7A6A55, 0.56)
        static let wallTop     = hex(0x929DB0)         // his office until the Blender scene: a blue-grey wall
        static let wallBottom  = hex(0xB3B8B4)
        static let floorTop    = hex(0xDCC6A2)         // and a warm desk under him
        static let floorBottom = hex(0xC8AE87)
        // Speech.
        static let bubble      = hex(0xFFF8E7)         // bubble/fill: his speech bubble, the answers' card
        static let ink         = hex(0x6B5640)         // bubble/ink: what he says, what you say, a picked answer
        static let inkSoft     = hex(0xA38E70)         // bubble/ink soft: an answer not picked
        static let tag         = hex(0xF1C564)         // tag/fill: his name tag and his lines in the chat
        static let tagInk      = hex(0x6B4A2B)         // tag/ink
        static let mark        = hex(0xE0785C)         // mark: the coral pointer and arrow
        // Words on the glass.
        static let title       = hex(0x4A3B2B)         // ink/title: the picked tab, a glass button's icon
        static let tab         = hex(0x7A6A55)         // ink/tab: a tab not picked, small words on the glass
        static let muted       = hex(0xA0907A)         // ink/muted: a glass button's line, the call's own lines
        // A glass button.
        static let knobTop     = hex(0xFFFEFA, 0.49)
        static let knobMiddle  = hex(0xFFFBEF, 0.49)
        static let knobBottom  = hex(0xF6F0E0, 0.49)
        // The one glossy button, and the picked tab's icon.
        static let accentTop    = hex(0x5FC7B5)
        static let accentBottom = hex(0x30A697)
        static let accentEdge   = hex(0x205E57, 0.38)
        static let accentInk    = hex(0x125049)        // accent/ink: its icon, pressed in
        // The same glossy button in red, for hanging up. Not in the Figma: the user asked
        // for the hang-up not to be green (12 Dec 2026). A soft coral red from the `mark` family.
        static let stopTop      = hex(0xF08F78)
        static let stopBottom   = hex(0xD55C49)
        static let stopEdge     = hex(0x6E2B20, 0.38)
        static let stopInk      = hex(0x6A2419)        // its icon, pressed in
        static let accentPicked = hex(0x2A9D90)        // accent/picked
        // The settings page in the call. Not in the Figma yet: made from the colours above.
        static let chip        = hex(0xFFF8E7)         // a small button on the pane: the bubble's cream
        static let chipLine    = hex(0x7A6A55, 0.22)   // its thin line, the tab ink, faint
        static let field       = hex(0xF4EEDC, 0.70)   // where you type: the glass's lower cream
    }

    /// Every shadow, as Figma has it on the frame: colour, blur and offset. Drop shadows fall
    /// outside the shape and never show through it; inner shadows are drawn inside it, in the
    /// order Figma lists them, each over the one before.
    enum Effect {
        // The island (Island, 17:233).
        static let glassDrop  = CosyShadow(colour: hex(0x3A3442, 0.10), blur: 6, y: 1.2)
        static let glassGlow  = CosyShadow(colour: hex(0xF2ECDA), blur: 10.8, y: -2)          // inner
        // A glass button ("Hang up / Glass", 18:323).
        static let knobDrop   = CosyShadow(colour: hex(0x3D3024, 0.18), blur: 1.7, y: 0.65)
        static let knobLight  = CosyShadow(colour: hex(0xFFFFFF, 0.88), blur: 1.15, y: 1.05)   // inner: lit along its top
        static let knobGlow   = CosyShadow(colour: hex(0xFFFAEB, 0.28), blur: 0.8, y: -0.55)   // inner: a warm edge at its foot
        // The glossy button ("Hang up", 18:317), teal or red: it reads as a soft dome set into the glass.
        static let accentLight = CosyShadow(colour: hex(0xFFFFFF, 0.58), blur: 2.9, y: 3)      // inner: light along its top
        static let accentRim   = CosyShadow(colour: hex(0x000000, 0.85), blur: 4)              // inner: dark all round its edge, over the light
        static let accentDrop  = CosyShadow(colour: hex(0x000000, 0.15), blur: 5.5, y: 4)      // its shadow on the glass
        static let accentLip   = CosyShadow(colour: hex(0xFFFFFF, 0.36), blur: 4, y: 2)        // light on the glass just under it
        static let accentPress = CosyShadow(colour: hex(0x000000, 0.40), blur: 2.4, y: 1.2)    // inner, on its icon: pressed in
        // His speech bubble and the answers' card (Cosy/Bubble).
        static let bubbleDrop = CosyShadow(colour: hex(0x4A3B2B, 0.14), blur: 10, y: 3)
    }

    /// Figma's Glass effect on the island and the glass buttons, by Figma's own numbers. See
    /// `CosyGlassSpec` for what each does and `CosyGlassLight` for how it is drawn.
    enum Glass {
        static let island = CosyGlassSpec(frost: 27, refraction: 0.8, depth: 20, light: 0.8, angle: -45, dispersion: 0.5)    // Island, 17:233
        static let button = CosyGlassSpec(frost: 4.5, refraction: 0.21, depth: 3, light: 0.32, angle: -90, dispersion: 0)   // Hang up / Glass, 18:323
        // How Figma's numbers become the light on the edges, set by reading the light on the
        // island's edges in the user's Figma picture, pixel by pixel, against the app's.
        static let shine: CGFloat = 0.15   // the light's strength, for each of Figma's
        static let soft: CGFloat = 0.1     // how far in it fades, for each point of depth
        static let reach: CGFloat = 0.2    // how far it leans to the side the light is on, the same
    }

    /// Type: SF Pro Rounded for anything said, SF Pro Heavy for the tabs.
    enum Words {
        static let line   = Font.system(size: 15, weight: .semibold, design: .rounded)   // Cosy/Line, 22 tall
        static let name   = Font.system(size: 13, weight: .bold, design: .rounded)       // Cosy/Name
        static let title  = Font.system(size: 15, weight: .bold, design: .rounded)       // his name while it rings
        static let small  = Font.system(size: 12, weight: .semibold, design: .rounded)   // the call's own lines, the band
        static let tab    = Font.system(size: 11.5, weight: .heavy)                       // Chrome/Tab small
        static let tabIcon = Font.system(size: 11, weight: .heavy)
        static let callIcon: CGFloat = 19.3                                              // every icon on a call button
        static func icon(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy) }
        static let lineSpacing: CGFloat = 4                                               // 15 on 22
        // The same for the desk box, which is AppKit.
        static var lineNS: NSFont { .rounded(size: 15, weight: .semibold) }
        static var nameNS: NSFont { .rounded(size: 13, weight: .bold) }
        static var smallNS: NSFont { .rounded(size: 12, weight: .semibold) }
    }

    enum Space {
        static let inset: CGFloat = 12          // the pane in from the island's edge (48 − 36), right and bottom
        static let gap: CGFloat = 12            // between the call buttons
        static let paneTop: CGFloat = 20        // the first line down from the pane's top
        static let paneSide: CGFloat = 20       // everything in the pane in from its sides and bottom
        static let yourSide: CGFloat = 20       // your lines in from the other side
        static let linePad: CGFloat = 14        // round the words of one of his lines
        static let lineGap: CGFloat = 10        // between lines
        static let bubbleTop: CGFloat = 26      // round the words of his speech bubble
        static let bubbleSide: CGFloat = 24
        static let bubbleBottom: CGFloat = 26
        static let bubbleBottomMore: CGFloat = 32   // with the arrow
        static let choicesPad = EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 16)
        static let choicePad = EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 12)
        static let choicePadPlain = EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 0)   // in the call, with no card: the words end where your lines do
        static let choiceGap: CGFloat = 8       // the pointer to its words
        static let tagPad = EdgeInsets(top: 5, leading: 14, bottom: 5, trailing: 14)
        static let tabPad: CGFloat = 9
        // The settings page.
        static let chipPad = EdgeInsets(top: 7, leading: 12, bottom: 7, trailing: 12)   // 29 tall with its words
        static let chipGap: CGFloat = 6         // between small buttons
        static let settingGap: CGFloat = 18     // between one setting and the next
        static let settingName: CGFloat = 8     // a setting's name to what is under it
    }

    enum Corner {
        static let island: CGFloat = 48
        static let pane: CGFloat = 36           // the chat pane, his picture, his lines
        static let bubble: CGFloat = 30         // his speech bubble
        static let choices: CGFloat = 22        // the answers' card
        static let tab: CGFloat = 10            // the picked tab's top corners
        static let flare: CGFloat = 11          // where the tab curves into the pane
        /// The call's corners are plain round arcs (Figma's smoothing 0); the speech bubble's are
        /// smoothed (its smoothing is 0.6), the soft squircle Apple's own corners use.
        static let callStyle: RoundedCornerStyle = .circular
        static let bubbleStyle: RoundedCornerStyle = .continuous
    }

    enum Line {
        static let island: CGFloat = 0.75
        static let picture: CGFloat = 1
        static let knob: CGFloat = 0.55
        static let accent: CGFloat = 0.5
    }

    enum Size {
        static let button: CGFloat = 46
        static let tabWidth: CGFloat = 94
        static let tabHeight: CGFloat = 32
        static let pointer = CGSize(width: 10, height: 12)
        static let arrow = CGSize(width: 18, height: 13)
        static let tail = CGSize(width: 30, height: 22)
    }

    /// The name tag leans back this far (degrees, as SwiftUI turns: clockwise is positive).
    static let tilt: Double = -4
}

// MARK: - Cosy parts

/// A shadow as Figma writes it. Figma's blur is a CSS blur, twice the Gaussian's spread; SwiftUI
/// and Core Animation take the spread, so `radius` is half the blur.
struct CosyShadow {
    let colour: Color
    let blur: CGFloat
    var x: CGFloat = 0
    var y: CGFloat = 0
    var radius: CGFloat { blur / 2 }
}

/// Figma's Glass effect, as its panel has it. Frost is how much what is behind is blurred (the
/// same scale as a Figma blur, so SwiftUI's radius is half of it). Refraction and depth are how
/// much what is behind is bent at the edge, and how far in from the edge. Light is how bright
/// its edges catch the light, and angle where the light comes from, in Figma's degrees (-90 is
/// straight down from above, -45 down from the top left). Dispersion is how much the colours of
/// what is behind split at the edge.
struct CosyGlassSpec {
    let frost: CGFloat
    let refraction: CGFloat
    let depth: CGFloat
    let light: CGFloat
    let angle: CGFloat
    let dispersion: CGFloat
}

extension ShapeStyle {
    /// This fill with a Figma inner shadow drawn over it, inside the shape.
    func inner(_ s: CosyShadow) -> some ShapeStyle {
        shadow(.inner(color: s.colour, radius: s.radius, x: s.x, y: s.y))
    }
}

/// A Figma drop shadow on its own: only the part that falls outside the shape, so it never
/// shows through a see-through fill (Figma's "show behind" off). Each drop shadow is its own
/// layer, as in Figma; chained SwiftUI shadows would shade each other.
struct CosyDrop<S: Shape>: View {
    let shape: S
    let shadow: CosyShadow

    var body: some View {
        shape.fill(Color.black)
            .shadow(color: shadow.colour, radius: shadow.radius, x: shadow.x, y: shadow.y)
            .overlay(shape.fill(Color.black).blendMode(.destinationOut))
            .compositingGroup()
            .allowsHitTesting(false)
    }
}


/// The island's surface while he is on a call: the desktop frosted behind it, tinted cream from
/// the top down, a thin warm line, a soft cream glow inside the bottom edge and a faint shadow.
struct CosyGlass<S: Shape>: View {
    let shape: S

    var body: some View {
        ZStack {
            CosyDrop(shape: shape, shadow: Cosy.Effect.glassDrop)
            CosyFrost(glass: Cosy.Glass.island).clipShape(shape)
            CosyGlassTint(shape: shape)
        }
    }
}

/// The tint, glow, light and line of `CosyGlass`, over its frost.
struct CosyGlassTint<S: Shape>: View {
    let shape: S

    var body: some View {
        shape
            .fill(LinearGradient(stops: [.init(color: Cosy.Colour.glassTop, location: 0),
                                         .init(color: Cosy.Colour.glassBottom, location: 0.84)],
                                 startPoint: .top, endPoint: .bottom)
                .inner(Cosy.Effect.glassGlow))
            .overlay(CosyGlassLight(shape: shape, glass: Cosy.Glass.island))
            .overlay(shape.stroke(Cosy.Colour.glassEdge, lineWidth: Cosy.Line.island))
    }
}

/// The light Figma's Glass effect puts on a glass edge: a soft line of light just inside every
/// edge, brightest on the edges that face the light and as bright again on the ones that face
/// away, as glass catches the light where it comes in and where it goes out. `light` says how
/// bright, `depth` how far in it fades, `angle` which side the light is on.
struct CosyGlassLight<S: Shape>: View {
    let shape: S
    let glass: CosyGlassSpec

    var body: some View {
        // Towards the light, in the view's own points (down is +y): -90 is straight up.
        let angle = glass.angle * .pi / 180
        let lean = glass.depth * Cosy.Glass.reach
        let x = cos(angle) * lean, y = sin(angle) * lean
        ZStack {
            edge(x: -x, y: -y)   // lights the edges facing the light
            edge(x: x, y: y)     // and the ones facing away
        }
        .allowsHitTesting(false)
    }

    /// Light along the edges on the far side from (x, y): white inside the shape, less of it
    /// the further in, as a Figma inner shadow is drawn.
    private func edge(x: CGFloat, y: CGFloat) -> some View {
        Color.white.opacity(glass.light * Cosy.Glass.shine)
            .mask {
                shape.fill(Color.black)
                    .overlay(shape.fill(Color.black)
                        .offset(x: x, y: y)
                        .blur(radius: glass.depth * Cosy.Glass.soft)
                        .blendMode(.destinationOut))
                    .compositingGroup()
            }
    }
}

/// His name on a yellow tag, leaning back a little, as it sits on his picture and his bubble.
struct CosyNameTag: View {
    let name: String

    var body: some View {
        Text(name)
            .font(Cosy.Words.name)
            .foregroundColor(Cosy.Colour.tagInk)
            .lineLimit(1)
            .padding(Cosy.Space.tagPad)
            .background(Capsule(style: .continuous).fill(Cosy.Colour.tag))
            .fixedSize()
            .rotationEffect(.degrees(Cosy.tilt))
    }
}

/// The pale glass of a button ("Hang up / Glass" in Figma), in any shape: see-through cream from
/// the top down, lit inside its top edge with a warm edge at its foot, Figma's glass light, one
/// thin warm line and a tight shadow.
struct CosyGlassFace<S: InsettableShape>: View {
    let shape: S

    var body: some View {
        ZStack {
            CosyDrop(shape: shape, shadow: Cosy.Effect.knobDrop)
            shape
                .fill(LinearGradient(stops: [.init(color: Cosy.Colour.knobTop, location: 0),
                                             .init(color: Cosy.Colour.knobMiddle, location: 0.43),
                                             .init(color: Cosy.Colour.knobBottom, location: 1)],
                                     startPoint: .top, endPoint: .bottom)
                    .inner(Cosy.Effect.knobLight)
                    .inner(Cosy.Effect.knobGlow))
            CosyGlassLight(shape: shape, glass: Cosy.Glass.button)
            shape.strokeBorder(Cosy.Colour.muted, lineWidth: Cosy.Line.knob)
        }
    }
}

/// A round glass button's face and icon. `ring` draws a line inside its edge that runs out
/// (the decline while it rings).
struct CosyGlassKnob: View {
    let symbol: String
    var ring: Double? = nil

    var body: some View {
        let size = Cosy.Size.button
        ZStack {
            CosyGlassFace(shape: Circle())
            if let ring {
                Circle()
                    .trim(from: 0, to: max(0, min(1, ring)))
                    .stroke(Cosy.Colour.muted, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(4)
            }
            Image(systemName: symbol)
                .font(Cosy.Words.icon(Cosy.Words.callIcon))
                .foregroundColor(Cosy.Colour.title)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
    }
}

struct CosyGlassButton: View {
    let symbol: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { CosyGlassKnob(symbol: symbol) }
            .buttonStyle(CosyPressStyle())
            .help(help)
    }
}

/// What a glossy button is for, which is its colour: teal to pick up, red to hang up.
enum CosyTone {
    case go, stop

    var top: Color { self == .go ? Cosy.Colour.accentTop : Cosy.Colour.stopTop }
    var bottom: Color { self == .go ? Cosy.Colour.accentBottom : Cosy.Colour.stopBottom }
    var edge: Color { self == .go ? Cosy.Colour.accentEdge : Cosy.Colour.stopEdge }
    var ink: Color { self == .go ? Cosy.Colour.accentInk : Cosy.Colour.stopInk }
}

/// The glossy button's face ("Hang up" in Figma), in any shape: a dome of colour set into the
/// glass. Built as Figma stacks it, bottom to top: its shadow on the glass, a line of light on
/// the glass just under it, the colour from light to deep, light along its top inside, dark all
/// round its inside edge over that, and a faint dark line on its edge. Teal as Figma has it,
/// or the same in red.
struct CosyAccentFace<S: InsettableShape>: View {
    let shape: S
    var tone = CosyTone.go

    var body: some View {
        ZStack {
            CosyDrop(shape: shape, shadow: Cosy.Effect.accentDrop)
            CosyDrop(shape: shape, shadow: Cosy.Effect.accentLip)
            shape
                .fill(LinearGradient(colors: [tone.top, tone.bottom], startPoint: .top, endPoint: .bottom)
                    .inner(Cosy.Effect.accentLight)
                    .inner(Cosy.Effect.accentRim))
            shape.strokeBorder(tone.edge, lineWidth: Cosy.Line.accent)
        }
    }
}

/// The one glossy round button: the pick up while it rings (teal), and the hang-up (red).
/// Its icon is a deep shade of its colour with a shadow inside its top, so it looks pressed in.
struct CosyAccentKnob: View {
    let symbol: String
    var tone = CosyTone.go

    var body: some View {
        let size = Cosy.Size.button
        ZStack {
            CosyAccentFace(shape: Circle(), tone: tone)
            Image(systemName: symbol)
                .font(Cosy.Words.icon(Cosy.Words.callIcon))
                .foregroundStyle(tone.ink.inner(Cosy.Effect.accentPress))
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
    }
}

struct CosyAccentButton: View {
    let symbol: String
    let help: String
    var tone = CosyTone.go
    let action: () -> Void

    var body: some View {
        Button(action: action) { CosyAccentKnob(symbol: symbol, tone: tone) }
            .buttonStyle(CosyPressStyle())
            .help(help)
    }
}

/// Buttons go a touch brighter under the mouse and sink when pressed.
struct CosyPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CosyPressed(configuration: configuration)
    }
}

private struct CosyPressed: View {
    let configuration: ButtonStyle.Configuration
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        configuration.label
            .brightness(hovering && enabled && !configuration.isPressed ? 0.03 : 0)
            .scaleEffect(configuration.isPressed ? 0.93 : hovering && enabled ? 1.04 : 1)
            .onHover { hovering = $0 }
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: hovering)
    }
}

/// A small button on the pane (the settings page): a cream pill with a faint line and
/// small rounded words. `strong` is the one that does the thing you came for, in the
/// name tag's yellow.
struct CosyChipStyle: ButtonStyle {
    var strong = false

    func makeBody(configuration: Configuration) -> some View {
        CosyChip(configuration: configuration, strong: strong)
    }
}

private struct CosyChip: View {
    let configuration: ButtonStyle.Configuration
    let strong: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        configuration.label
            .font(Cosy.Words.small)
            .foregroundColor(strong ? Cosy.Colour.tagInk : Cosy.Colour.ink)
            .lineLimit(1)
            .padding(Cosy.Space.chipPad)
            .background(Capsule().fill(strong ? Cosy.Colour.tag : Cosy.Colour.chip))
            .overlay(Capsule().strokeBorder(Cosy.Colour.chipLine, lineWidth: Cosy.Line.knob))
            .contentShape(Capsule())
            .opacity(enabled ? 1 : 0.45)
            .brightness(hovering && enabled && !configuration.isPressed ? -0.03 : 0)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .onHover { hovering = $0 }
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

/// Things in a row that goes on to the next row when it runs out of width, each row
/// starting at the left: the small buttons of the settings page.
struct CosyFlow: Layout {
    var spacing: CGFloat = Cosy.Space.chipGap

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = self.rows(subviews, width: width)
        let widest = rows.map(\.width).max() ?? 0
        let tall = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: width.isFinite ? width : widest, height: tall)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            var x = bounds.minX
            for place in row.places {
                let size = subviews[place].sizeThatFits(.unspecified)
                subviews[place].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func rows(_ subviews: Subviews, width: CGFloat) -> [(places: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(places: [Int], width: CGFloat, height: CGFloat)] = []
        for place in subviews.indices {
            let size = subviews[place].sizeThatFits(.unspecified)
            if var last = rows.last, last.width + spacing + size.width <= width {
                last.places.append(place)
                last.width += spacing + size.width
                last.height = max(last.height, size.height)
                rows[rows.count - 1] = last
            } else {
                rows.append(([place], size.width, size.height))
            }
        }
        return rows
    }
}

/// The chat pane with its picked tab growing out of its top, one shape, as a folder's tab is:
/// the tab's top corners are round and its sides curve out into the pane's top edge. The pane's
/// body starts `Cosy.Size.tabHeight` down. `tabX` (from the left) glides to the tab picked.
///
/// A tab near an end of the pane has no room for both its own curve and the pane's round
/// corner, and drawn anyway the curve stuck out past the corner. The user (12 Dec 2026):
/// "look at the settings tab: it curves off the edge. It's not curving off the panel". So
/// the two shrink together as the room runs out, down to nothing: a tab at the very end
/// runs straight down into the pane's side, as the end tab of a folder does.
struct CosyTabPaneShape: Shape {
    var tabX: CGFloat
    var tabWidth: CGFloat = Cosy.Size.tabWidth

    var animatableData: CGFloat {
        get { tabX }
        set { tabX = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let top = Cosy.Size.tabHeight, r = min(Cosy.Corner.pane, (rect.height - top) / 2)
        let t = Cosy.Corner.tab, f = Cosy.Corner.flare
        // Held inside the pane: the glide to the end tab springs a little past it.
        let left = min(max(rect.minX, rect.minX + tabX), rect.maxX - tabWidth), right = left + tabWidth
        // How much of the curve and the corner there is room for at each end, 0 to 1.
        let roomLeft = min(1, max(0, (left - rect.minX) / (r + f))), roomRight = min(1, max(0, (rect.maxX - right) / (r + f)))
        let fl = f * roomLeft, rl = r * roomLeft, fr = f * roomRight, rr = r * roomRight
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + rl, y: top))
        // Along the top to the tab, up its left side, over and down its right side.
        p.addLine(to: CGPoint(x: left - fl, y: top))
        if fl > 0.01 {
            p.addCurve(to: CGPoint(x: left, y: top - fl), control1: CGPoint(x: left - fl * 0.36, y: top), control2: CGPoint(x: left, y: top - fl * 0.36))
        }
        p.addLine(to: CGPoint(x: left, y: t))
        p.addArc(tangent1End: CGPoint(x: left, y: 0), tangent2End: CGPoint(x: left + t, y: 0), radius: t)
        p.addLine(to: CGPoint(x: right - t, y: 0))
        p.addArc(tangent1End: CGPoint(x: right, y: 0), tangent2End: CGPoint(x: right, y: t), radius: t)
        p.addLine(to: CGPoint(x: right, y: top - fr))
        if fr > 0.01 {
            p.addCurve(to: CGPoint(x: right + fr, y: top), control1: CGPoint(x: right, y: top - fr * 0.36), control2: CGPoint(x: right + fr * 0.36, y: top))
        }
        // Round the pane.
        if rr > 0.01 {
            p.addArc(tangent1End: CGPoint(x: rect.maxX, y: top), tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: rr)
        }
        p.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: r)
        p.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: top), radius: r)
        if rl > 0.01 {
            p.addArc(tangent1End: CGPoint(x: rect.minX, y: top), tangent2End: CGPoint(x: rect.minX + rl, y: top), radius: rl)
        }
        p.closeSubpath()
        return p
    }
}

/// One of his lines in the chat: round all over but the corner nearest him, which is square.
/// The round corners are as big as the line lets them be, up to the pane's.
struct CosyLineShape: Shape {
    func path(in rect: CGRect) -> Path {
        let r = min(Cosy.Corner.pane, rect.height / 2, rect.width / 2)
        return Path(roundedRect: rect, cornerRadii: RectangleCornerRadii(topLeading: r, bottomLeading: 0, bottomTrailing: r, topTrailing: r),
                    style: Cosy.Corner.callStyle)
    }
}

/// The coral pointer by the picked answer: a soft triangle pointing right (Figma's own path).
struct CosyPointer: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 10, sy = rect.height / 12
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        var p = Path()
        p.move(to: pt(1.6, 0.345))
        p.addLine(to: pt(8.8, 4.845))
        p.addCurve(to: pt(8.8, 7.045), control1: pt(9.8, 5.578), control2: pt(9.8, 6.311))
        p.addLine(to: pt(1.6, 11.545))
        p.addCurve(to: pt(0, 10.645), control1: pt(0.533, 12.211), control2: pt(0, 11.911))
        p.addLine(to: pt(0, 1.245))
        p.addCurve(to: pt(1.6, 0.345), control1: pt(0, -0.022), control2: pt(0.533, -0.322))
        p.closeSubpath()
        return p
    }
}

/// The coral arrow at the bottom of his bubble when there is more: a soft triangle pointing down.
struct CosyArrow: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 18, sy = rect.height / 13
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        var p = Path()
        p.move(to: pt(3, 2.5))
        p.addLine(to: pt(15, 2.5))
        p.addCurve(to: pt(15.8, 4.1), control1: pt(16.2, 2.5), control2: pt(16.467, 3.033))
        p.addLine(to: pt(10.2, 11))
        p.addCurve(to: pt(7.8, 11), control1: pt(9.4, 11.933), control2: pt(8.6, 11.933))
        p.addLine(to: pt(2.2, 4.1))
        p.addCurve(to: pt(3, 2.5), control1: pt(1.533, 3.033), control2: pt(1.8, 2.5))
        p.closeSubpath()
        return p
    }
}

/// His speech bubble out of the call: soft cream with no outline and a faint warm shadow, his
/// name tag on its top left corner, and the coral arrow bobbing at the bottom when `more`.
struct CosySpeechBubble: View {
    let line: String
    var name: String? = nil
    var more = false
    var width: CGFloat = 340
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        Text(line)
            .font(Cosy.Words.line)
            .lineSpacing(Cosy.Words.lineSpacing)
            .foregroundColor(Cosy.Colour.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, Cosy.Space.bubbleTop)
            .padding(.horizontal, Cosy.Space.bubbleSide)
            .padding(.bottom, more ? Cosy.Space.bubbleBottomMore : Cosy.Space.bubbleBottom)
            .frame(width: width)
            .background(ZStack {
                let shape = RoundedRectangle(cornerRadius: Cosy.Corner.bubble, style: Cosy.Corner.bubbleStyle)
                CosyDrop(shape: shape, shadow: Cosy.Effect.bubbleDrop)
                shape.fill(Cosy.Colour.bubble)
            })
            .overlay(alignment: .topLeading) {
                if let name {
                    CosyNameTag(name: name).offset(x: 15, y: -17)
                }
            }
            .overlay(alignment: .bottom) {
                if more {
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { timeline in
                        let bob = calm ? 0 : 1.5 * sin(timeline.date.timeIntervalSinceReferenceDate * 2 * .pi / 1.2)
                        CosyArrow()
                            .fill(Cosy.Colour.mark)
                            .frame(width: Cosy.Size.arrow.width, height: Cosy.Size.arrow.height)
                            .offset(y: bob)
                    }
                    .frame(width: Cosy.Size.arrow.width, height: Cosy.Size.arrow.height)
                    .padding(.bottom, 9)
                }
            }
    }
}
