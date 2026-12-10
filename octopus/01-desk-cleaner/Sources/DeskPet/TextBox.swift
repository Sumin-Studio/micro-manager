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

    // How it looks comes from DeskStyle, read once when the box is made.
    private let style = DeskStyle.current
    private var font: NSFont { style.font }
    private var captionFont: NSFont { style.questionFont }
    private var padX: CGFloat { style.boxPadX }
    private var padY: CGFloat { style.boxPadY }
    private var minWidth: CGFloat { style.boxMinWidth }
    private var maxWidth: CGFloat { style.boxMaxWidth }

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
        field.maximumNumberOfLines = 4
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
        caption.isHidden = true
        setChoices(choices)
        resize()
    }

    /// The same answers as before keep their buttons, so a press is never lost to a redraw
    /// (the countdown says a new line every second).
    private func setChoices(_ titles: [String]) {
        guard titles != chipTitles else { return }
        chipTitles = titles
        chips.forEach { $0.removeFromSuperview() }
        chips = titles.enumerated().map { place, title in
            let chip = Chip(title: title, style: style, first: place == 0)
            chip.tag = place
            chip.target = self
            chip.action = #selector(chosen(_:))
            addSubview(chip)
            return chip
        }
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
            if x > 0, x + w > width {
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

    private func measure(_ string: String, _ font: NSFont, width: CGFloat) -> NSSize {
        let box = (string as NSString).boundingRect(
            with: NSSize(width: width, height: 400),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font]
        )
        return NSSize(width: ceil(box.width), height: ceil(box.height))
    }

    private func resize() {
        let inner = maxWidth - padX * 2 - 4  // the field keeps 2 pt each side for itself
        let shown = field.stringValue.isEmpty ? placeholder : field.stringValue
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        var textSize = measure(shown.isEmpty ? " " : shown, font, width: inner)
        textSize.height = min(max(textSize.height, lineHeight), lineHeight * 4)
        var width = textSize.width
        var height = textSize.height + padY * 2
        if !caption.isHidden {
            let captionSize = measure(caption.stringValue, captionFont, width: inner)
            width = max(width, captionSize.width)
            height += captionSize.height + 3
        }
        let places = chipPlaces(width: inner)
        if !chips.isEmpty {
            width = max(width, places.widest)
            height += places.height + style.chipGap + 2
        }
        // A little spare room so the caret never forces a wrap.
        let wanted = NSSize(width: min(max(width + padX * 2 + 10, minWidth), maxWidth), height: height)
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
        if !chips.isEmpty {
            // The chips sit along the bottom, the words above them.
            let places = chipPlaces(width: inner.width - 4)
            for (chip, place) in zip(chips, places.frames) {
                chip.frame = NSRect(x: inner.minX + 2 + place.minX, y: inner.minY + places.height - place.maxY,
                                    width: place.width, height: place.height)
            }
            inner.origin.y += places.height + style.chipGap + 2
            inner.size.height -= places.height + style.chipGap + 2
        }
        if caption.isHidden {
            field.frame = inner
        } else {
            let captionHeight = measure(caption.stringValue, captionFont, width: inner.width - 4).height
            caption.frame = NSRect(x: inner.minX, y: inner.maxY - captionHeight, width: inner.width, height: captionHeight)
            field.frame = NSRect(x: inner.minX, y: inner.minY, width: inner.width, height: inner.height - captionHeight - 3)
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
/// rim colour) and a shadow, all from DeskStyle. Drawn in `draw`, so a picture of the box has it.
private final class BoxBack: NSView {
    private var style = DeskStyle()

    func dress(_ style: DeskStyle) {
        self.style = style
        wantsLayer = true
        layer?.shadowColor = style.boxShadow.cgColor
        layer?.shadowOpacity = style.boxShadow.alphaComponent > 0 ? 1 : 0
        layer?.shadowRadius = style.boxShadowRadius
        layer?.shadowOffset = CGSize(width: 0, height: -style.boxShadowY)
        needsDisplay = true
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

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        layer?.shadowPath = CGPath(roundedRect: bounds, cornerWidth: style.boxCorner, cornerHeight: style.boxCorner, transform: nil)
        needsDisplay = true
    }
}

/// One answer under his words: a small pill you can press.
private final class Chip: NSButton {
    private let style: DeskStyle

    init(title: String, style: DeskStyle, first: Bool) {
        self.style = style
        super.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
        let ink = first ? style.chipFirstText ?? style.chipText : style.chipText
        attributedTitle = NSAttributedString(string: title, attributes: [.font: style.chipFont, .foregroundColor: ink])
        lineBreakMode = .byTruncatingTail
        wantsLayer = true
        layer?.shadowColor = style.chipShadow.cgColor
        layer?.shadowOpacity = style.chipShadow.alphaComponent > 0 ? 1 : 0
        layer?.shadowRadius = 2.5
        layer?.shadowOffset = CGSize(width: 0, height: -1.5)
    }

    /// The pill is drawn here, under the title, so a picture of the box has it too.
    override func draw(_ dirtyRect: NSRect) {
        let pill = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.25, dy: 0.25), xRadius: style.chipCorner, yRadius: style.chipCorner)
        if let bottom = style.chipFillBottom, let fill = NSGradient(colors: [style.chipFill, bottom]) {
            fill.draw(in: pill, angle: -90)
        } else {
            style.chipFill.setFill()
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

    required init?(coder: NSCoder) { fatalError("not used") }

    var wantedWidth: CGFloat {
        ceil(attributedTitle.size().width) + style.chipPadX * 2
    }

    /// The stage never becomes the app in front, so the first click has to count.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var isHighlighted: Bool {
        didSet { alphaValue = isHighlighted ? 0.6 : 1 }
    }
}
