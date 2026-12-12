import AppKit

/// The small text box next to him. Spoken words show up in it, you can type
/// in it, and he uses it to say what he did. Return sends, Escape closes.
final class TextBox: NSView, NSTextFieldDelegate {
    var onSend: ((String) -> Void)?
    var onCancel: (() -> Void)?
    /// The user typed something (not voice).
    var onTyped: (() -> Void)?
    /// The box wants a different size.
    var onResize: (() -> Void)?
    /// One of the answers under his words was pressed: its place in the list.
    var onChoice: ((Int) -> Void)?

    let field = NSTextField()
    private let back = BoxBack()
    private let caption = NSTextField(labelWithString: "")
    private var placeholder = ""
    private var chips: [Chip] = []
    private var chipTitles: [String] = []
    /// The tab under the mouse, when the answers are a tab bar. The tongue goes to it.
    private var hovered: Int?

    // How it looks comes from DeskStyle, read once when the box is made.
    private let style = DeskStyle.current
    private var font: NSFont { style.font }
    private var captionFont: NSFont { style.questionFont }
    private var padX: CGFloat { style.boxPadX }
    private var padY: CGFloat { style.boxPadY }
    private var minWidth: CGFloat { style.boxMinWidth }
    private var maxWidth: CGFloat { style.boxMaxWidth }
    /// The answers are a tab bar along the bottom, not chips.
    private var tabbed: Bool { style.trayFill != nil }
    /// The answers are a cosy dialogue's choices, one to a line with a pointer by the picked one.
    private var pointed: Bool { style.chipPointer != nil && !tabbed }
    /// Room between the words and the answers.
    private var chipTop: CGFloat { style.chipTop ?? style.chipGap + 2 }
    /// How his words wrap, with the style's room between lines.
    private var paragraph: NSParagraphStyle {
        let wrap = NSMutableParagraphStyle()
        wrap.lineBreakMode = .byWordWrapping
        wrap.lineSpacing = style.textLineSpacing
        return wrap
    }
    private var trayHeight: CGFloat { tabbed && !chips.isEmpty ? style.tabRise + style.tabRow + style.tabBelow : 0 }

    override init(frame: NSRect) {
        super.init(frame: frame)
        appearance = NSAppearance(named: style.boxIsDark ? .darkAqua : .aqua)

        back.dress(style)
        addSubview(back)

        caption.font = captionFont
        caption.lineBreakMode = .byWordWrapping
        caption.maximumNumberOfLines = 3
        caption.cell?.wraps = true
        caption.textColor = style.textQuestion
        caption.isHidden = true
        addSubview(caption)

        field.font = font
        field.textColor = style.text
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = false
        field.lineBreakMode = .byWordWrapping
        field.maximumNumberOfLines = Self.mostLines
        field.cell?.wraps = true
        field.cell?.isScrollable = false
        field.delegate = self
        addSubview(field)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    var text: String { field.stringValue }

    // MARK: What it shows

    /// Empty and ready for words. `question` is shown small above the field.
    func listen(placeholder: String, question: String? = nil) {
        self.placeholder = placeholder
        field.placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: [.font: font, .foregroundColor: style.textHint]
        )
        field.stringValue = ""
        back.isHidden = false
        field.isEditable = true
        field.isSelectable = true
        caption.stringValue = question ?? ""
        caption.isHidden = question == nil
        setChoices([])
        resize()
    }

    /// Words from the microphone.
    func hear(_ words: String) {
        field.stringValue = words
        field.currentEditor()?.selectedRange = NSRange(location: (words as NSString).length, length: 0)
        resize()
    }

    /// He says something. Not editable. `choices` are answers you can press, under the words.
    func tell(_ message: String, choices: [String] = []) {
        field.isEditable = false
        field.isSelectable = false
        field.drawsBackground = false
        field.backgroundColor = .clear
        field.stringValue = message
        if style.textShadow.alphaComponent > 0 || style.textLineSpacing > 0 {
            var words: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: style.text, .paragraphStyle: paragraph]
            if style.textShadow.alphaComponent > 0 {
                let shadow = NSShadow()
                shadow.shadowColor = style.textShadow
                shadow.shadowBlurRadius = style.textShadowRadius
                shadow.shadowOffset = .zero
                words[.shadow] = shadow
            }
            field.attributedStringValue = NSAttributedString(string: message, attributes: words)
        }
        // His words alone, with nothing behind them, when the style says so.
        back.isHidden = style.speechBare
        caption.isHidden = true
        setChoices(choices)
        resize()
    }

    /// The same answers as before keep their buttons, so a press is never lost to a redraw
    /// (the countdown says a new line every second).
    private func setChoices(_ titles: [String]) {
        guard titles != chipTitles else { return }
        chipTitles = titles
        hovered = nil
        chips.forEach { $0.removeFromSuperview() }
        chips = titles.enumerated().map { place, title in
            let chip = Chip(title: title, style: style, first: place == 0, tabbed: tabbed, pointed: pointed)
            chip.tag = place
            chip.target = self
            chip.action = #selector(chosen(_:))
            chip.onHover = { [weak self] inside in
                guard let self else { return }
                if inside { self.hovered = place } else if self.hovered == place { self.hovered = nil }
                self.showPicked(animated: true)
            }
            addSubview(chip)
            return chip
        }
        back.tongue = nil
        if pointed { showPicked(animated: false) }
    }

    /// The tongue under the picked tab, its words in the picked colour, and lines between the rest.
    private func showPicked(animated: Bool) {
        if pointed, !chips.isEmpty {
            let picked = min(hovered ?? 0, chips.count - 1)
            for (place, chip) in chips.enumerated() { chip.picked = place == picked }
            return
        }
        guard tabbed, !chips.isEmpty else { back.tabs = nil; return }
        let picked = min(hovered ?? 0, chips.count - 1)
        for (place, chip) in chips.enumerated() { chip.picked = place == picked }
        let lines = chips.indices.dropLast().filter { $0 != picked && $0 + 1 != picked }.map { chips[$0].frame.maxX + 0.5 }
        back.tabs = BoxBack.Tabs(tray: trayHeight, lines: lines, row: chips[0].frame)
        back.move(tongue: chips[picked].frame, animated: animated)
    }

    /// The tabs' widths, each laid out as `fit`: in the last fit, the first keeps its words.
    private func tabWidths(_ fit: Chip.Fit) -> [CGFloat] {
        chips.enumerated().map { place, chip in chip.width(fit == .icon && place == 0 ? .full : fit) }
    }

    @objc private func chosen(_ sender: NSButton) {
        onChoice?(sender.tag)
    }

    /// Where the chips go, in rows that fit `width`, from the top left. And how tall they are.
    private func chipPlaces(width: CGFloat) -> (frames: [NSRect], height: CGFloat, widest: CGFloat) {
        guard !chips.isEmpty else { return ([], 0, 0) }
        var frames: [NSRect] = []
        var x: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for chip in chips {
            let w = min(chip.wantedWidth, width)
            if x > 0, x + w > width || pointed {
                x = 0
                row += 1
            }
            frames.append(NSRect(x: x, y: row * (style.chipHeight + style.chipGap), width: w, height: style.chipHeight))
            x += w + style.chipGap
            widest = max(widest, x - style.chipGap)
        }
        return (frames, (row + 1) * style.chipHeight + row * style.chipGap, widest)
    }

    // MARK: Size

    /// The size the box wants for what it shows now.
    private(set) var wantedSize = NSSize(width: 150, height: 31)

    /// The most lines of his words the box shows. His longest line (the day's report) is five.
    private static let mostLines = 6

    /// A text field with room between its lines draws one line fewer than fit in the height
    /// the words measure: a two-line sentence lost its second line ("Help me understand how
    /// x.com gets the", and nothing after). It needs this much more, measured by drawing
    /// two, three and four lines off screen. The field takes it from the room under the
    /// words, so the box stays the size it was.
    private var spare: CGFloat { style.textLineSpacing > 0 ? style.textLineSpacing + 2 : 0 }

    private func measure(_ string: String, _ font: NSFont, width: CGFloat) -> NSSize {
        var attributes: [NSAttributedString.Key: Any] = [.font: font]
        if font == self.font, style.textLineSpacing > 0 { attributes[.paragraphStyle] = paragraph }
        let box = (string as NSString).boundingRect(
            with: NSSize(width: width, height: 400),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes
        )
        return NSSize(width: ceil(box.width), height: ceil(box.height))
    }

    private func resize() {
        let inner = maxWidth - padX * 2 - 4  // the field keeps 2 pt each side for itself
        let shown = field.stringValue.isEmpty ? placeholder : field.stringValue
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        var textSize = measure(shown.isEmpty ? " " : shown, font, width: inner)
        textSize.height = min(max(textSize.height, lineHeight), (lineHeight + style.textLineSpacing) * CGFloat(Self.mostLines))
        var width = textSize.width
        var height = textSize.height + padY * 2
        if !caption.isHidden {
            let captionSize = measure(caption.stringValue, captionFont, width: inner)
            width = max(width, captionSize.width)
            height += captionSize.height + 3
        }
        var tabs: CGFloat = 0
        if tabbed, !chips.isEmpty {
            // Wide enough for the tabs at full size, if the box may be that wide.
            let full = tabWidths(.full)
            tabs = full.reduce(0, +) + CGFloat(full.count - 1) + style.tabSide * 2
            height += trayHeight
        } else if !chips.isEmpty {
            let places = chipPlaces(width: inner)
            width = max(width, places.widest)
            height += places.height + chipTop
        }
        // A little spare room so the caret never forces a wrap.
        let wanted = NSSize(width: min(max(width + padX * 2 + 10, minWidth, tabs), maxWidth), height: height)
        if wanted != wantedSize {
            wantedSize = wanted
            onResize?()
        }
        arrange()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        arrange()
    }

    /// Places the parts by hand, so the size is always exactly what `resize` chose.
    private func arrange() {
        back.frame = bounds
        var inner = bounds.insetBy(dx: padX, dy: padY)
        if tabbed, !chips.isEmpty {
            // One row along the bottom: full size if it fits, then smaller, then only the
            // first with its words and the rest as icons.
            let room = bounds.width - style.tabSide * 2
            let fit: Chip.Fit = [Chip.Fit.full, .small].first { fit in
                tabWidths(fit).reduce(0, +) + CGFloat(chips.count - 1) <= room
            } ?? .icon
            var x = style.tabSide
            for (place, (chip, width)) in zip(chips, tabWidths(fit)).enumerated() {
                chip.fit = fit == .icon && place == 0 ? .full : fit
                chip.frame = NSRect(x: x, y: style.tabBelow, width: width, height: style.tabRow)
                x += width + 1
            }
            inner.origin.y += trayHeight
            inner.size.height -= trayHeight
            showPicked(animated: false)
        } else if !chips.isEmpty {
            // The chips sit along the bottom, the words above them.
            let places = chipPlaces(width: inner.width - 4)
            for (chip, place) in zip(chips, places.frames) {
                chip.frame = NSRect(x: inner.minX + 2 + place.minX, y: inner.minY + places.height - place.maxY,
                                    width: place.width, height: place.height)
            }
            inner.origin.y += places.height + chipTop
            inner.size.height -= places.height + chipTop
        }
        if caption.isHidden {
            field.frame = NSRect(x: inner.minX, y: inner.minY - spare, width: inner.width, height: inner.height + spare)
        } else {
            let captionHeight = measure(caption.stringValue, captionFont, width: inner.width - 4).height
            caption.frame = NSRect(x: inner.minX, y: inner.maxY - captionHeight, width: inner.width, height: captionHeight)
            field.frame = NSRect(x: inner.minX, y: inner.minY - spare, width: inner.width,
                                 height: inner.height - captionHeight - 3 + spare)
        }
    }

    // MARK: Typing

    func controlTextDidChange(_ notification: Notification) {
        onTyped?()
        resize()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        if command == #selector(NSResponder.insertNewline(_:)) {
            onSend?(field.stringValue)
            return true
        }
        if command == #selector(NSResponder.cancelOperation(_:)) {
            onCancel?()
            return true
        }
        return false
    }
}

/// The box's ground: a plain fill or a gradient, its border (lit along the top when there is a
/// rim colour) and a shadow, all from DeskStyle. With the answers as a tab bar it also draws the
/// sunk tray along the bottom, the lines between tabs and the tongue of the box cut down into
/// the tray under the picked one. Drawn in `draw`, so a picture of the box has it.
private final class BoxBack: NSView {
    private var style = DeskStyle()

    /// The tray's height, where the lines between tabs go, and the tabs' row (for its height).
    struct Tabs: Equatable {
        var tray: CGFloat
        var lines: [CGFloat]
        var row: NSRect
    }
    var tabs: Tabs? { didSet { if tabs != oldValue { needsDisplay = true } } }
    /// The picked tab's frame, as drawn now. It glides to a new tab.
    var tongue: NSRect?
    private var glide: Timer?

    func dress(_ style: DeskStyle) {
        self.style = style
        wantsLayer = true
        layer?.shadowColor = style.boxShadow.cgColor
        layer?.shadowOpacity = style.boxShadow.alphaComponent > 0 ? 1 : 0
        layer?.shadowRadius = style.boxShadowRadius
        layer?.shadowOffset = CGSize(width: 0, height: -style.boxShadowY)
        needsDisplay = true
    }

    /// Puts the tongue under `frame`, gliding there from where it was if `animated`.
    func move(tongue frame: NSRect, animated: Bool) {
        glide?.invalidate()
        guard animated, let from = tongue, from != frame else {
            tongue = frame
            needsDisplay = true
            return
        }
        let start = Date()
        glide = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            let done: Bool = MainActor.assumeIsolated {
                guard let self else { return true }
                let t = min(1, Date().timeIntervalSince(start) / 0.22)
                let ease = 1 - pow(1 - t, 3)
                func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * ease }
                self.tongue = NSRect(x: mix(from.minX, frame.minX), y: frame.minY,
                                     width: mix(from.width, frame.width), height: frame.height)
                self.needsDisplay = true
                return t >= 1
            }
            if done { timer.invalidate() }
        }
    }

    private var shape: NSBezierPath {
        let inset = style.boxBorderWidth / 2
        return NSBezierPath(roundedRect: bounds.insetBy(dx: inset, dy: inset),
                            xRadius: style.boxCorner - inset, yRadius: style.boxCorner - inset)
    }

    override func draw(_ dirtyRect: NSRect) {
        let shape = shape
        if style.boxGradient.count > 1, let fill = NSGradient(colors: style.boxGradient) {
            // From the top left to the bottom right.
            fill.draw(in: shape, angle: -35)
        } else {
            style.boxFill.setFill()
            shape.fill()
        }
        if let tabs, let tray = style.trayFill {
            NSGraphicsContext.saveGraphicsState()
            shape.addClip()
            drawTray(tabs, tray)
            NSGraphicsContext.restoreGraphicsState()
        }
        guard style.boxBorderWidth > 0 else { return }
        if let rim = style.boxRim, let edge = NSGradient(colors: [rim, style.boxBorder]) {
            // Lit at the top, shaded at the bottom: the border is a gradient, cut to the line.
            NSGraphicsContext.saveGraphicsState()
            let line = shape.cgPath.copy(strokingWithWidth: style.boxBorderWidth, lineCap: .butt, lineJoin: .round, miterLimit: 10)
            NSBezierPath(cgPath: line).addClip()
            edge.draw(in: bounds, angle: -90)
            NSGraphicsContext.restoreGraphicsState()
        } else {
            style.boxBorder.setStroke()
            shape.lineWidth = style.boxBorderWidth
            shape.stroke()
        }
    }

    /// The tray, its top line, the lines between tabs and the tongue. Clipped to the box.
    private func drawTray(_ tabs: Tabs, _ tray: NSColor) {
        let top = tabs.tray, line = style.boxBorderWidth
        tray.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: top).fill()
        if let shade = NSGradient(colors: [style.trayShade, style.trayShade.withAlphaComponent(0)]) {
            shade.draw(in: NSRect(x: 0, y: top - 3.5, width: bounds.width, height: 3.5), angle: -90)
        }
        style.boxBorder.setFill()
        NSRect(x: 0, y: top - line / 2, width: bounds.width, height: line).fill()

        style.tabDivider.setFill()
        for x in tabs.lines {
            NSRect(x: x - 0.5, y: tabs.row.midY - 8, width: 1, height: 16).fill()
        }

        guard let tab = tongue else { return }
        let flare = style.tongueFlare, left = tab.minX, right = tab.maxX, bottom = tab.minY
        let round = min(style.tongueCorner, tab.width / 2, top - bottom - flare)
        let outline = NSBezierPath()
        outline.move(to: NSPoint(x: left - flare, y: top))
        outline.curve(to: NSPoint(x: left, y: top - flare), controlPoint1: NSPoint(x: left - flare * 0.38, y: top),
                      controlPoint2: NSPoint(x: left, y: top - flare * 0.38))
        outline.line(to: NSPoint(x: left, y: bottom + round))
        outline.appendArc(from: NSPoint(x: left, y: bottom), to: NSPoint(x: left + round, y: bottom), radius: round)
        outline.line(to: NSPoint(x: right - round, y: bottom))
        outline.appendArc(from: NSPoint(x: right, y: bottom), to: NSPoint(x: right, y: bottom + round), radius: round)
        outline.line(to: NSPoint(x: right, y: top - flare))
        outline.curve(to: NSPoint(x: right + flare, y: top), controlPoint1: NSPoint(x: right, y: top - flare * 0.38),
                      controlPoint2: NSPoint(x: right + flare * 0.38, y: top))
        let fill = outline.copy() as! NSBezierPath
        fill.line(to: NSPoint(x: right + flare, y: top + 1))
        fill.line(to: NSPoint(x: left - flare, y: top + 1))
        fill.close()
        style.boxFill.setFill()
        fill.fill()
        style.boxBorder.setStroke()
        outline.lineWidth = line
        outline.lineCapStyle = .round
        outline.stroke()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        layer?.shadowPath = CGPath(roundedRect: bounds, cornerWidth: style.boxCorner, cornerHeight: style.boxCorner, transform: nil)
        needsDisplay = true
    }
}

/// One answer under his words: a small pill you can press, or with the answers as a tab bar,
/// a tab: its icon and words on the tray (the tongue under it is the box's).
private final class Chip: NSButton {
    /// How a tab shows: its words full size, smaller, or only its icon.
    enum Fit { case full, small, icon }

    private let style: DeskStyle
    private let words: String
    private let symbol: String?
    private let tabbed: Bool
    private let pointed: Bool
    private let first: Bool
    /// The picked tab: the tongue is under it and its words take the picked colour.
    var picked = false { didSet { if picked != oldValue { needsDisplay = true } } }
    var fit = Fit.full { didSet { if fit != oldValue { needsDisplay = true; toolTip = fit == .icon ? words : nil } } }
    /// The mouse came onto it (true) or left it (false).
    var onHover: ((Bool) -> Void)?
    private var tracking: NSTrackingArea?

    init(title: String, style: DeskStyle, first: Bool, tabbed: Bool, pointed: Bool = false) {
        self.style = style
        self.words = title
        self.symbol = tabbed ? style.chipSymbol?(title) : nil
        self.tabbed = tabbed
        self.pointed = pointed
        self.first = first
        super.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
        lineBreakMode = .byTruncatingTail
        if tabbed || pointed {
            // The tab, or the choice, draws its own icon or pointer and words.
            self.title = ""
            setAccessibilityLabel(words)
            return
        }
        let ink = first ? style.chipFirstText ?? style.chipText : style.chipText
        attributedTitle = NSAttributedString(string: title, attributes: [.font: style.chipFont, .foregroundColor: ink])
        wantsLayer = true
        layer?.shadowColor = style.chipShadow.cgColor
        layer?.shadowOpacity = style.chipShadow.alphaComponent > 0 ? 1 : 0
        layer?.shadowRadius = 2.5
        layer?.shadowOffset = CGSize(width: 0, height: -1.5)
    }

    private func font(_ fit: Fit) -> NSFont { fit == .small ? style.chipSmallFont ?? style.chipFont : style.chipFont }

    private func icon(_ fit: Fit, ink: NSColor) -> NSImage? {
        guard let symbol else { return nil }
        let size = font(fit).pointSize - 1
        return NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: .heavy)
                .applying(NSImage.SymbolConfiguration(paletteColors: [ink])))
    }

    /// How wide the tab is, laid out as `fit`.
    func width(_ fit: Fit) -> CGFloat {
        let iconWidth = icon(fit, ink: .black)?.size.width ?? 0
        let text = fit == .icon && iconWidth > 0 ? 0 : (words as NSString).size(withAttributes: [.font: font(fit)]).width
        let gap: CGFloat = iconWidth > 0 && text > 0 ? 5 : 0
        return ceil(iconWidth + gap + text + (fit == .small ? style.tabPadSmall : style.tabPad) * 2)
    }

    /// The pill is drawn here, under the title, so a picture of the box has it too. A tab
    /// draws its icon and words, centred.
    override func draw(_ dirtyRect: NSRect) {
        if pointed {
            // A choice: the pointer (only by the picked one, its room kept by the rest) and the words.
            let ink = picked ? style.chipFirstText ?? style.chipText : style.chipText
            let mark = style.chipPointerSize
            let textSize = (words as NSString).size(withAttributes: [.font: style.chipFont])
            if picked, let colour = style.chipPointer {
                colour.setFill()
                Chip.pointer(in: NSRect(x: style.chipPadX, y: (bounds.height - mark.height) / 2,
                                        width: mark.width, height: mark.height)).fill()
            }
            (words as NSString).draw(at: NSPoint(x: style.chipPadX + mark.width + style.chipPointerGap,
                                                 y: (bounds.height - textSize.height) / 2),
                                     withAttributes: [.font: style.chipFont, .foregroundColor: ink])
            return
        }
        if tabbed {
            let ink = picked ? style.chipFirstText ?? style.chipText : style.chipText
            let image = icon(fit, ink: ink)
            let font = font(fit)
            let text = fit == .icon && image != nil ? "" : words
            let textSize = (text as NSString).size(withAttributes: [.font: font])
            let iconWidth = image?.size.width ?? 0
            let gap: CGFloat = iconWidth > 0 && !text.isEmpty ? 5 : 0
            var x = (bounds.width - iconWidth - gap - textSize.width) / 2
            if let image {
                image.draw(in: NSRect(x: x, y: (bounds.height - image.size.height) / 2, width: image.size.width, height: image.size.height),
                           from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                x += iconWidth + gap
            }
            (text as NSString).draw(at: NSPoint(x: x, y: (bounds.height - textSize.height) / 2),
                                    withAttributes: [.font: font, .foregroundColor: ink])
            return
        }
        let pill = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.25, dy: 0.25), xRadius: style.chipCorner, yRadius: style.chipCorner)
        if let bottom = style.chipFillBottom, let fill = NSGradient(colors: [style.chipFill, bottom]) {
            fill.draw(in: pill, angle: -90)
        } else {
            (first ? style.chipFirstFill ?? style.chipFill : style.chipFill).setFill()
            pill.fill()
        }
        style.chipBorder.setStroke()
        pill.lineWidth = 0.5
        pill.stroke()
        super.draw(dirtyRect)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        layer?.shadowPath = CGPath(roundedRect: bounds, cornerWidth: style.chipCorner, cornerHeight: style.chipCorner, transform: nil)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }

    required init?(coder: NSCoder) { fatalError("not used") }

    var wantedWidth: CGFloat {
        if pointed {
            let text = (words as NSString).size(withAttributes: [.font: style.chipFont]).width
            return ceil(style.chipPadX + style.chipPointerSize.width + style.chipPointerGap + text + (style.chipPadRight ?? style.chipPadX))
        }
        return ceil(attributedTitle.size().width) + style.chipPadX * 2
    }

    /// The pointer: a soft triangle pointing right, drawn in a 10 by 12 box and scaled to `rect`
    /// (the same shape as the app's `CosyPointer`).
    static func pointer(in rect: NSRect) -> NSBezierPath {
        let sx = rect.width / 10, sy = rect.height / 12
        func pt(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        let p = NSBezierPath()
        p.move(to: pt(1.6, 0.345))
        p.line(to: pt(8.8, 4.845))
        p.curve(to: pt(8.8, 7.045), controlPoint1: pt(9.8, 5.578), controlPoint2: pt(9.8, 6.311))
        p.line(to: pt(1.6, 11.545))
        p.curve(to: pt(0, 10.645), controlPoint1: pt(0.533, 12.211), controlPoint2: pt(0, 11.911))
        p.line(to: pt(0, 1.245))
        p.curve(to: pt(1.6, 0.345), controlPoint1: pt(0, -0.022), controlPoint2: pt(0.533, -0.322))
        p.close()
        return p
    }

    /// The stage never becomes the app in front, so the first click has to count.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var isHighlighted: Bool {
        didSet { alphaValue = isHighlighted ? 0.6 : 1 }
    }
}
