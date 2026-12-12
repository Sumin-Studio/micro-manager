import AppKit

/// Every colour, font and size the desk pet's own UI uses, in one place.
///
/// These are placeholder values. When the real design exists, change them here,
/// or have the host app set `DeskStyle.current` before the pet starts. Nothing
/// else in this package holds a colour or a font.
@MainActor
public struct DeskStyle {
    public static var current = DeskStyle()

    // The text box next to him.
    public var boxFill = NSColor(white: 0.08, alpha: 0.78)
    public var boxBorder = NSColor(white: 1, alpha: 0.12)
    public var boxBorderWidth: CGFloat = 0.5
    public var boxCorner: CGFloat = 10
    public var boxPadX: CGFloat = 11
    public var boxPadY: CGFloat = 7
    public var boxMinWidth: CGFloat = 150
    public var boxMaxWidth: CGFloat = 340
    /// Gap between him and the box.
    public var boxGap: CGFloat = 10
    /// The box is drawn light-on-dark.
    public var boxIsDark = true
    /// The box as a gradient from its top left to its bottom right, in place of `boxFill`.
    /// Empty: plain `boxFill`.
    public var boxGradient: [NSColor] = []
    /// The border lit at the top: it goes from this colour down to `boxBorder`. nil: all `boxBorder`.
    public var boxRim: NSColor? = nil
    /// The soft shadow under the box.
    public var boxShadow = NSColor.clear
    public var boxShadowRadius: CGFloat = 0
    public var boxShadowY: CGFloat = 0
    /// While he speaks, his words stand alone with no box behind them (the box comes back for
    /// you to type in). The manager app sets this: "when it's speaking no BG u just text on bg".
    public var speechBare = false
    /// A soft shadow under his words, so they read with no box on any picture. Clear: none.
    public var textShadow = NSColor.clear
    public var textShadowRadius: CGFloat = 0

    // Words.
    public var text = NSColor(white: 1, alpha: 0.92)
    /// The grey hint in an empty box.
    public var textHint = NSColor(white: 1, alpha: 0.4)
    /// His question, shown small above what you type.
    public var textQuestion = NSColor(white: 1, alpha: 0.55)
    public var font = NSFont.systemFont(ofSize: 13)
    /// Room between two lines of his words. 0: the font's own.
    public var textLineSpacing: CGFloat = 0
    public var questionFont = NSFont.systemFont(ofSize: 11)

    // The answers under his words, while the manager has him out (one chip each).
    public var chipFont = NSFont.systemFont(ofSize: 11.5, weight: .medium)
    public var chipText = NSColor(white: 1, alpha: 0.92)
    public var chipFill = NSColor(white: 1, alpha: 0.12)
    public var chipBorder = NSColor(white: 1, alpha: 0.18)
    public var chipCorner: CGFloat = 7
    public var chipPadX: CGFloat = 10
    public var chipHeight: CGFloat = 24
    /// Between two chips, and between the words and the chips.
    public var chipGap: CGFloat = 6
    /// The chip goes from `chipFill` at the top to this at the bottom. nil: all `chipFill`.
    public var chipFillBottom: NSColor? = nil
    /// The first answer's words, as a picked tab. nil: `chipText`, like the rest.
    public var chipFirstText: NSColor? = nil
    /// The first answer's fill, to make it stand out. nil: `chipFill`, like the rest.
    public var chipFirstFill: NSColor? = nil
    /// The soft shadow under each chip.
    public var chipShadow = NSColor.clear
    /// Room between his words and the answers. nil: `chipGap` and 2 more.
    public var chipTop: CGFloat? = nil
    /// Room on an answer's right. nil: `chipPadX`.
    public var chipPadRight: CGFloat? = nil
    /// The answers as a cosy dialogue's choices: one to a line, words only, and a small soft
    /// pointer in this colour by the picked one (the first, or the one under the mouse), whose
    /// words take `chipFirstText`. nil: chips.
    public var chipPointer: NSColor? = nil
    public var chipPointerSize = CGSize(width: 10, height: 12)
    /// From the pointer to the words.
    public var chipPointerGap: CGFloat = 8

    // The answers as a tab bar instead of chips, as in the manager's call: they sit in a sunk
    // tray along the bottom of the box, and the picked one (the first, or the one under the
    // mouse) is a tongue of the box cut down into the tray, its words in `chipFirstText`.
    // nil: the chips above.
    public var trayFill: NSColor? = nil
    /// The soft shade just inside the tray's top edge.
    public var trayShade = NSColor.clear
    /// The thin line between two tabs.
    public var tabDivider = NSColor.clear
    /// The tabs' words when the full size will not fit. nil: `chipFont`.
    public var chipSmallFont: NSFont? = nil
    /// The icon beside an answer, from its words. nil: no icons.
    public var chipSymbol: (@MainActor (String) -> String?)? = nil
    /// How tall a tab is, the tray above it that the tongue comes down through, and the tray
    /// left under it.
    public var tabRow: CGFloat = 32
    public var tabRise: CGFloat = 4
    public var tabBelow: CGFloat = 6
    /// From the box's edge to the first tab.
    public var tabSide: CGFloat = 10
    /// Room either side of a tab's words, full size and small.
    public var tabPad: CGFloat = 13
    public var tabPadSmall: CGFloat = 9
    /// The tongue: how far its top curves out into the tray's line, and its bottom corners.
    public var tongueFlare: CGFloat = 15
    public var tongueCorner: CGFloat = 12

    // The name tag on a stand-in folder by the Dock.
    public var tagFont = NSFont.systemFont(ofSize: 10, weight: .medium)
    public var tagText = NSColor(white: 1, alpha: 0.92)
    public var tagFill = NSColor(white: 0.08, alpha: 0.78)
    public var tagCorner: CGFloat = 5

    /// The stand-in character, until there is a real one.
    public var standInBody = NSColor(srgbRed: 0.93, green: 0.11, blue: 0.14, alpha: 1)

    public init() {}
}
