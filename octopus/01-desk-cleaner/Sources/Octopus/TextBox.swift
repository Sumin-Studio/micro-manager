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

    let field = NSTextField()
    private let back = NSView()
    private let caption = NSTextField(labelWithString: "")
    private var placeholder = ""

    private let font = NSFont.systemFont(ofSize: 13)
    private let captionFont = NSFont.systemFont(ofSize: 11)
    private let padX: CGFloat = 11
    private let padY: CGFloat = 7
    private let minWidth: CGFloat = 150
    private let maxWidth: CGFloat = 340

    override init(frame: NSRect) {
        super.init(frame: frame)
        appearance = NSAppearance(named: .darkAqua)

        // A quiet dark pill. Plain on purpose: it should not pull the eye.
        back.wantsLayer = true
        back.layer?.backgroundColor = NSColor(white: 0.08, alpha: 0.78).cgColor
        back.layer?.cornerRadius = 10
        back.layer?.borderWidth = 0.5
        back.layer?.borderColor = NSColor(white: 1, alpha: 0.12).cgColor
        addSubview(back)

        caption.font = captionFont
        caption.lineBreakMode = .byWordWrapping
        caption.maximumNumberOfLines = 3
        caption.cell?.wraps = true
        caption.textColor = NSColor(white: 1, alpha: 0.55)
        caption.isHidden = true
        addSubview(caption)

        field.font = font
        field.textColor = NSColor(white: 1, alpha: 0.92)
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
            attributes: [.font: font, .foregroundColor: NSColor(white: 1, alpha: 0.4)]
        )
        field.stringValue = ""
        field.isEditable = true
        field.isSelectable = true
        caption.stringValue = question ?? ""
        caption.isHidden = question == nil
        resize()
    }

    /// Words from the microphone.
    func hear(_ words: String) {
        field.stringValue = words
        field.currentEditor()?.selectedRange = NSRange(location: (words as NSString).length, length: 0)
        resize()
    }

    /// He says something. Not editable.
    func tell(_ message: String) {
        field.isEditable = false
        field.isSelectable = false
        field.drawsBackground = false
        field.backgroundColor = .clear
        field.stringValue = message
        caption.isHidden = true
        resize()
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
        let inner = bounds.insetBy(dx: padX, dy: padY)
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
