import AppKit

@MainActor
final class TallyEditorView: NSView {
    let textView: NSTextView
    private let scrollView = NSScrollView()
    private let gutter = ResultGutter()
    private var presentation = EditorPresentation.empty
    private var editorFont: NSFont?

    init() {
        // Explicit TextKit 1 gives the gutter and syntax colors the same layout manager as editing.
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        let container = NSTextContainer()
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        textView = NSTextView(frame: .zero, textContainer: container)
        super.init(frame: .zero)
        storage.delegate = self

        container.widthTracksTextView = true
        container.lineFragmentPadding = 0
        textView.textContainerInset = NSSize(width: 18, height: 16)
        textView.autoresizingMask = [.width]
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.setAccessibilityLabel("Calculations")

        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = textView
        addSubview(scrollView)
        gutter.scrollView = scrollView
        addSubview(gutter)

        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(clipBoundsChanged), name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init()") }

    func setFont(_ font: NSFont) {
        guard editorFont != font else { return }
        editorFont = font
        textView.font = font
        gutter.updatePreferredWidth(for: font)
        needsLayout = true
    }

    /// Applies an external change (undo, the other surface) by replacing only the range that
    /// differs, so unchanged text keeps its colors, results, layout and scroll position.
    func replaceDocument(with document: String) {
        let current = textView.string as NSString
        let target = document as NSString
        let currentLength = current.length
        let targetLength = target.length
        var prefix = 0
        let shorter = min(currentLength, targetLength)
        while prefix < shorter, current.character(at: prefix) == target.character(at: prefix) { prefix += 1 }
        var suffix = 0
        while suffix < shorter - prefix,
              current.character(at: currentLength - 1 - suffix) == target.character(at: targetLength - 1 - suffix) {
            suffix += 1
        }
        // Never split a surrogate pair or composed character at either boundary.
        if prefix > 0, prefix < targetLength {
            prefix = target.rangeOfComposedCharacterSequence(at: prefix).location
        }
        if suffix > 0 {
            let start = targetLength - suffix
            let composed = target.rangeOfComposedCharacterSequence(at: start)
            if composed.location < start { suffix = max(0, targetLength - NSMaxRange(composed)) }
            suffix = min(suffix, currentLength - prefix, targetLength - prefix)
        }
        let oldRange = NSRange(location: prefix, length: currentLength - prefix - suffix)
        let newRange = NSRange(location: prefix, length: targetLength - prefix - suffix)
        guard oldRange.length > 0 || newRange.length > 0 else { return }

        let selection = textView.selectedRange()
        textView.replaceCharacters(in: oldRange, with: target.substring(with: newRange))
        if let editorFont, let storage = textView.textStorage, newRange.length > 0 {
            storage.addAttribute(.font, value: editorFont, range: newRange)
        }
        let length = targetLength
        let start = min(selection.location, length)
        textView.setSelectedRange(NSRange(location: start, length: min(selection.length, length - start)))
    }

    func show(_ presentation: EditorPresentation) {
        guard presentation != self.presentation else { return }
        if let layout = textView.layoutManager, presentation.highlights != self.presentation.highlights {
            let length = textView.textStorage?.length ?? 0
            if length > 0 {
                layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: NSRange(location: 0, length: length))
            }
            for highlight in presentation.highlights where NSMaxRange(highlight.range) <= length {
                layout.addTemporaryAttribute(.foregroundColor, value: highlight.color, forCharacterRange: highlight.range)
            }
        }
        self.presentation = presentation
        needsLayout = true
    }

    /// Moves the shown results and colors with an edit, before anything is drawn for it.
    fileprivate func textStorageEdited(_ storage: NSTextStorage, range: NSRange, changeInLength delta: Int) {
        let text = storage.string as NSString
        let oldRange = NSRange(location: range.location, length: range.length - delta)
        let isLineStart = { (offset: Int) in
            offset == 0 || (offset <= text.length && text.character(at: offset - 1) == 0x0A)
        }
        presentation = presentation.adjusted(replacing: oldRange, newLength: range.length, isLineStart: isLineStart)
        gutter.moveRows {
            EditorPresentation.adjustedLineOffset($0, replacing: oldRange, newLength: range.length, isLineStart: isLineStart)
        }
        // The layout manager already moved its color runs; drop any that bled onto edited text.
        if let layout = textView.layoutManager, range.length > 0 {
            layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard !bounds.isEmpty else { return }
        let gutterWidth = min(gutter.preferredWidth, floor(bounds.width * 0.42))
        let split = bounds.maxX - gutterWidth
        scrollView.frame = NSRect(x: bounds.minX, y: bounds.minY, width: bounds.width - gutterWidth, height: bounds.height)
        gutter.frame = NSRect(x: split, y: bounds.minY, width: gutterWidth, height: bounds.height)
        scrollView.layoutSubtreeIfNeeded()
        updateGutter()
    }

    @objc private func clipBoundsChanged() {
        needsLayout = true
    }

    private func updateGutter() {
        guard !presentation.results.isEmpty, let layout = textView.layoutManager,
              let container = textView.textContainer, let editorFont else {
            gutter.display([], font: nil)
            return
        }
        let visible = textView.visibleRect
        let origin = textView.textContainerOrigin
        let visibleGlyphs = layout.glyphRange(
            forBoundingRect: visible.offsetBy(dx: -origin.x, dy: -origin.y),
            in: container
        )
        let visibleCharacters = layout.characterRange(forGlyphRange: visibleGlyphs, actualGlyphRange: nil)
        let end = NSMaxRange(visibleCharacters)
        var visibleResults: [ResultGutter.Row] = []

        for result in presentation.results {
            guard result.lineOffset >= visibleCharacters.location else { continue }
            guard result.lineOffset < end else { break }
            let glyph = layout.glyphIndexForCharacter(at: result.lineOffset)
            let fragment = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
                .offsetBy(dx: origin.x, dy: origin.y)
            let rect = textView.convert(fragment, to: gutter)
            if rect.maxY > gutter.bounds.minY, rect.minY < gutter.bounds.maxY {
                visibleResults.append(ResultGutter.Row(result: result, rect: rect))
            }
        }
        gutter.display(visibleResults, font: editorFont)
    }
}

extension TallyEditorView: NSTextStorageDelegate {
    nonisolated func textStorage(
        _ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
        range editedRange: NSRange, changeInLength delta: Int
    ) {
        guard editedMask.contains(.editedCharacters) else { return }
        MainActor.assumeIsolated {
            textStorageEdited(textStorage, range: editedRange, changeInLength: delta)
        }
    }
}

@MainActor
private final class ResultGutter: NSView {
    struct Row {
        let result: EditorPresentation.Result
        let rect: NSRect
    }

    weak var scrollView: NSScrollView?
    private(set) var preferredWidth: CGFloat = 112
    private var buttons: [Int: NSButton] = [:]
    private let horizontalInset: CGFloat = 14

    init() {
        super.init(frame: .zero)
        clipsToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init()") }

    override var isOpaque: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.controlBackgroundColor.setFill()
        dirtyRect.fill()
        NSColor.separatorColor.setFill()
        let pixel = 1 / (window?.backingScaleFactor ?? 1)
        NSRect(x: bounds.minX, y: bounds.minY, width: pixel, height: bounds.height).fill()
    }

    override func scrollWheel(with event: NSEvent) {
        scrollView?.scrollWheel(with: event)
    }

    func updatePreferredWidth(for font: NSFont) {
        // Reserve room for a date, time and zone without resizing in response to edits.
        let digitWidth = ("0" as NSString).size(withAttributes: [.font: font]).width
        preferredWidth = max(112, ceil(34 * digitWidth + 2 * horizontalInset))
    }

    /// Keeps each result's button attached to its line when an edit moves line offsets.
    func moveRows(_ offset: (Int) -> Int?) {
        var moved: [Int: NSButton] = [:]
        for (old, button) in buttons {
            if let new = offset(old), moved[new] == nil {
                moved[new] = button
            } else {
                button.removeFromSuperview()
            }
        }
        buttons = moved
    }

    func display(_ rows: [Row], font: NSFont?) {
        var remaining = buttons
        var next: [Int: NSButton] = [:]
        let inset = min(horizontalInset, bounds.width / 8)
        let labelWidth = bounds.width - 2 * inset

        for row in rows {
            let result = row.result
            let button = remaining.removeValue(forKey: result.lineOffset) ?? makeButton()
            if button.title != result.text {
                button.title = result.text
                button.toolTip = "Copy \(result.text)"
                button.setAccessibilityLabel("Copy result, \(result.text)")
            }
            button.frame = NSRect(x: inset, y: row.rect.minY, width: labelWidth, height: row.rect.height)
            if let font {
                let available = (button.cell as? NSButtonCell)?.titleRect(forBounds: button.bounds).width ?? labelWidth
                button.font = fittedFont(font, for: result.text, width: available)
            }
            next[result.lineOffset] = button
        }

        for button in remaining.values {
            button.removeFromSuperview()
        }
        buttons = next
    }

    private func fittedFont(_ font: NSFont, for title: String, width: CGFloat) -> NSFont {
        let titleWidth = ceil((title as NSString).size(withAttributes: [.font: font]).width)
        guard titleWidth > width, width > 0 else { return font }
        let readableSize = max(min(12, font.pointSize), font.pointSize * 0.8)
        return NSFont(descriptor: font.fontDescriptor, size: max(readableSize, font.pointSize * width / titleWidth)) ?? font
    }

    private func makeButton() -> NSButton {
        let button = NSButton(title: "", target: self, action: #selector(copyResult(_:)))
        button.isBordered = false
        button.alignment = .right
        button.lineBreakMode = .byTruncatingTail
        addSubview(button)
        return button
    }

    @objc private func copyResult(_ sender: NSButton) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(sender.title, forType: .string)
    }
}
