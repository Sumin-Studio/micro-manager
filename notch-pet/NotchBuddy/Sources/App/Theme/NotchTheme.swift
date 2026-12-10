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

    // MARK: The call (Manager/ManagerCallView)
    //
    // When he tells you off he calls you: the notch grows into a dark video call. It stays
    // black so it reads as the notch itself, the way a phone's island takes a call.
    static let callSurface = Color.black                                          // the notch, grown
    static let callTile    = Color(red: 0.122, green: 0.122, blue: 0.133)        // #1F1F22 his picture, until the office scene
    static let callPanel   = Color.white.opacity(0.06)                            // the chat's ground
    static let callInk     = Color(red: 0.961, green: 0.957, blue: 0.945)        // #F5F4F1 words on dark
    static let callMuted   = callInk.opacity(0.52)
    static let callFaint   = callInk.opacity(0.12)                                // hairlines, his bubbles' edge
    static let callHim     = Color.white.opacity(0.10)                            // his bubbles
    static let callYou     = Color(red: 0.286, green: 0.459, blue: 0.851)        // #4975D9 yours
    static let callRed     = Color(red: 0.898, green: 0.282, blue: 0.302)        // #E5484D hang up, muted, notes
    static let callGreen   = Color(red: 0.188, green: 0.643, blue: 0.424)        // #30A46C pick up
    static let callShadow  = Color.black.opacity(0.35)

    static let callName  = Font.plex(size: 13, weight: .semibold)
    static let callText  = Font.plex(size: 11.5)
    static let callSmall = Font.plex(size: 10, weight: .medium)
    static let callCount = Font.plex(size: 12, weight: .semibold)
    static let cornerTile: CGFloat = 12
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
