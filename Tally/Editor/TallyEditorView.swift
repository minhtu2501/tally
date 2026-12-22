import AppKit
import TallyEngine

@MainActor
final class TallyEditorView: NSView {
    let textView: NSTextView
    private let scrollView = NSScrollView()
    private var scrollers: ThinScrollers?
    private let gutter = ResultGutter()
    private let lineNumbers = LineNumberGutter()
    /// Where each line starts, by the engine's rule. nil after an edit, until the next layout needs it.
    private var lineStarts: [Int]?
    private var presentation = EditorPresentation.empty
    private var editorFont: NSFont?
    private let divider = ResultsDivider()
    private var column = ResultsColumn(font: .monospacedSystemFont(ofSize: 15, weight: .regular))
    private var chosenResultsWidth: CGFloat?
    private var theme = ColorTheme.standard
    private var systemSelection: [NSAttributedString.Key: Any] = [:]
    private var systemInsertionPoint: NSColor?
    private var dragAnchor: ScrollAnchor?
    private let notice = EditorNotice()
    private var referenceHelp = HelpAreas()
    /// Lines edited since the last evaluation, whose colors may be out of date.
    private var editedLines: NSRange?
    /// New text that may have picked up a neighbor's color, or lost its own.
    private var uncoloredText: [NSRange] = []
    /// The text before the edit being processed.
    private var previousText: NSString = ""
    /// Follows references through the user's edits until `settleReferences()` writes their new numbers.
    private var referenceTracker: LineReferenceTracker?
    /// The view is changing text itself, so there is nothing for references to follow.
    private var isRewriting = false
    private var isReplacingInsideLines = false
    /// Settle-up results and amounts in words that take several rows, by the offset of their line, and the rows' height.
    /// The layout manager makes room below such a line for the rows its own text doesn't cover.
    private var resultRows: [Int: [String]] = [:] {
        didSet { resultRowStarts = resultRows.keys.sorted() }
    }
    private var resultRowAdvance: CGFloat = 0
    /// What `resultRows` was worked out for; it is worked out again when any of these change.
    private var resultRowsBasis: (results: [EditorPresentation.Result], width: CGFloat, font: NSFont)?
    /// The rows of each result text measured at `resultRowsBasis`'s width and font, so an edit elsewhere
    /// doesn't measure every one of these results again.
    private var measuredRows: [String: [String]] = [:]
    private var measuredRowsBasis: (width: CGFloat, font: NSFont)?
    /// The lines in `resultRows`, in order, for the layout manager's delegate.
    private var resultRowStarts: [Int] = []

    /// Reports divider changes; `nil` restores the default. `finished` is false while dragging.
    var onResultsResize: ((_ width: CGFloat?, _ finished: Bool) -> Void)?
    /// Reports text selection changes so menus can reflect full-line selections.
    var onSelectionChange: ((NSRange) -> Void)?
    /// Reports the sum of the selected lines whenever it appears, changes or goes away. The first one set
    /// hears at once what this editor has, so a new editor replaces whatever an old one reported.
    var onSelectionTotalChange: ((SelectionTotal?) -> Void)? {
        didSet {
            guard !hasReportedSelectionTotal, let onSelectionTotalChange else { return }
            hasReportedSelectionTotal = true
            onSelectionTotalChange(selectionTotal)
        }
    }
    private var hasReportedSelectionTotal = false
    /// Adds up the selected lines; nil until the editor has its engine services.
    var selectionTotaling: SelectionTotaling? {
        didSet { updateSelectionTotal(force: true) }
    }
    /// The count, sum and average of the lines the selection touches, when it touches two or more results.
    private(set) var selectionTotal: SelectionTotal?
    /// Which results the last selection total covered, so dragging within the same lines adds up nothing.
    private var selectionTotalSpans: [Range<Int>]?
    /// Advanced by every edit that changes characters, and only by those.
    private(set) var textRevision = 0
    /// The text revision the shown results were evaluated for. Results moved along with an edit still hold
    /// the old amounts, so the selection total waits for results of exactly the current revision.
    private var resultsRevision = 0

    /// Where results are copied; tests keep the user's clipboard out of it.
    var pasteboard: NSPasteboard {
        get { gutter.pasteboard }
        set { gutter.pasteboard = newValue }
    }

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
        layout.delegate = self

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

        systemSelection = textView.selectedTextAttributes
        systemInsertionPoint = textView.insertionPointColor

        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.documentView = textView
        scrollers = ThinScrollers(scrollView)
        addSubview(scrollView)
        gutter.scrollView = scrollView
        addSubview(gutter)
        divider.currentWidth = { [weak self] in self?.gutter.frame.width ?? 0 }
        divider.widthRange = { [weak self] in
            guard let self else { return 0...0 }
            return self.resultsWidth(chosen: 0) ... self.resultsWidth(chosen: .greatestFiniteMagnitude)
        }
        divider.resize = { [weak self] in self?.resizeResults(to: $0, finished: $1) }
        addSubview(divider)
        lineNumbers.textView = textView
        addSubview(lineNumbers)
        addSubview(notice)
        gutter.insertReference = { [weak self] in self?.reuseResult(ofLineAt: $0) }
        gutter.copied = { [weak self] in self?.showNotice("Copied", atLineAt: $0) }

        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(clipBoundsChanged), name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(selectionChanged), name: NSTextView.didChangeSelectionNotification,
            object: textView
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init()") }

    func setFont(_ font: NSFont) {
        guard editorFont != font else { return }
        editorFont = font
        textView.font = font
        column = ResultsColumn(font: font)
        lineNumbers.setEditorFont(font)
        needsLayout = true
    }

    /// Applies the remembered width. A drag in progress wins until it ends.
    func setResultsWidth(_ width: CGFloat?) {
        guard !divider.isDragging, chosenResultsWidth != width else { return }
        showResultsWidth(width, keeping: scrollAnchor())
    }

    private func resizeResults(to width: CGFloat?, finished: Bool) {
        // One anchor for the whole drag, so rewrapping back and forth never drifts.
        let anchor = dragAnchor ?? scrollAnchor()
        dragAnchor = finished ? nil : anchor
        showResultsWidth(width, keeping: anchor)
        onResultsResize?(width, finished)
    }

    /// Rewraps the text, then puts the same text back at the top, before anything is drawn.
    private func showResultsWidth(_ width: CGFloat?, keeping anchor: ScrollAnchor?) {
        chosenResultsWidth = width
        needsLayout = true
        guard !bounds.isEmpty else { return }
        layoutSubtreeIfNeeded()
        if let anchor {
            restore(anchor)
            needsLayout = true
            layoutSubtreeIfNeeded()
        }
        window?.invalidateCursorRects(for: divider)
    }

    private func resultsWidth(chosen: CGFloat?) -> CGFloat {
        column.width(chosen: chosen, total: bounds.width, lineNumbers: lineNumbers.width(forLineCount: currentLineStarts().count))
    }

    private struct ScrollAnchor {
        let character: Int
        let offset: CGFloat
    }

    /// The first visible character and how far its line is scrolled; nil at the top of the note.
    private func scrollAnchor() -> ScrollAnchor? {
        let top = scrollView.contentView.bounds.minY
        guard top > 0, let layout = textView.layoutManager, let container = textView.textContainer,
              layout.numberOfGlyphs > 0 else { return nil }
        let origin = textView.textContainerOrigin
        let glyph = layout.glyphIndex(for: NSPoint(x: 0, y: max(0, top - origin.y)), in: container)
        let character = layout.characterIndexForGlyph(at: glyph)
        return fragmentRect(at: character).map { ScrollAnchor(character: character, offset: top - $0.minY) }
    }

    private func restore(_ anchor: ScrollAnchor) {
        guard let rect = fragmentRect(at: anchor.character) else { return }
        let clip = scrollView.contentView
        var target = clip.bounds
        // A row that got shorter, such as a line whose result rows went away, keeps the view at its end
        // instead of past the lines after it.
        target.origin.y = rect.minY + min(anchor.offset, rect.height)
        let y = clip.constrainBoundsRect(target).minY
        guard abs(y - clip.bounds.minY) > 0.01 else { return }
        clip.scroll(to: NSPoint(x: clip.bounds.minX, y: y))
        scrollView.reflectScrolledClipView(clip)
    }

    private func fragmentRect(at character: Int) -> NSRect? {
        guard let layout = textView.layoutManager, character < (textView.textStorage?.length ?? 0) else { return nil }
        let glyph = layout.glyphIndexForCharacter(at: character)
        let origin = textView.textContainerOrigin
        return layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).offsetBy(dx: origin.x, dy: origin.y)
    }

    /// Recolors in place. Text, layout, scroll position, selection and undo history are untouched.
    func setTheme(_ theme: ColorTheme) {
        guard theme != self.theme else { return }
        self.theme = theme
        let palette = theme.palette
        textView.textColor = palette.text
        textView.backgroundColor = palette.editorBackground
        scrollView.backgroundColor = palette.editorBackground
        textView.selectedTextAttributes = palette.selection.map { [.backgroundColor: $0] } ?? systemSelection
        if let insertionPoint = palette.insertionPoint ?? systemInsertionPoint {
            textView.insertionPointColor = insertionPoint
        }
        colorHighlights()
        gutter.setPalette(palette)
        lineNumbers.setPalette(palette)
        notice.setPalette(palette)
        needsLayout = true
    }

    /// Colors the whole note, or only the highlights that touch `range`.
    private func colorHighlights(in range: NSRange? = nil) {
        guard let layout = textView.layoutManager else { return }
        let length = textView.textStorage?.length ?? 0
        let whole = NSRange(location: 0, length: length)
        let range = range.map { NSIntersectionRange($0, whole) } ?? whole
        guard range.length > 0 else { return }
        clearColors(in: range)
        let palette = theme.palette
        for highlight in presentation.highlights
        where NSMaxRange(highlight.range) <= length && NSIntersectionRange(highlight.range, range).length > 0 {
            color(highlight, in: palette, layout)
        }
    }

    private func color(_ highlight: EditorPresentation.Highlight, in palette: ThemePalette, _ layout: NSLayoutManager) {
        layout.addTemporaryAttribute(.foregroundColor, value: highlight.color(in: palette), forCharacterRange: highlight.range)
        if highlight.kind == .reference {
            layout.addTemporaryAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, forCharacterRange: highlight.range)
        }
    }

    private func clearColors(in range: NSRange) {
        textView.layoutManager?.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
        textView.layoutManager?.removeTemporaryAttribute(.underlineStyle, forCharacterRange: range)
    }

    /// Applies an external change (undo, the other surface) by replacing only the ranges that
    /// differ, so unchanged text keeps its colors, results, layout and scroll position.
    func replaceDocument(with document: String) {
        // The user's own unfinished edit reaches the document first.
        guard !isHoldingEdit, !textView.hasMarkedText() else { return }
        let wasRewriting = isRewriting
        isRewriting = true
        defer { isRewriting = wasRewriting }
        // Renumbered references are spread over the note; replace them one by one.
        let renumbered = DocumentDifference.renumberedReferences(from: textView.string as NSString, to: document as NSString)
        if !renumbered.isEmpty { replaceInsideLines(renumbered) }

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
        var oldRange = NSRange(location: prefix, length: currentLength - prefix - suffix)
        var newRange = NSRange(location: prefix, length: targetLength - prefix - suffix)
        guard oldRange.length > 0 || newRange.length > 0 else { return }

        let selection = textView.selectedRange()
        // Of several equal edits, such as which of two line breaks went away, take the one at the caret.
        let slide = DocumentDifference.slide(from: oldRange, in: current, to: newRange, in: target, caret: selection.location)
        oldRange.location -= slide
        newRange.location -= slide
        let shift = TextShift([(oldRange, target.substring(with: newRange))])
        textView.replaceCharacters(in: oldRange, with: target.substring(with: newRange))
        if let editorFont, let storage = textView.textStorage, newRange.length > 0 {
            storage.addAttribute(.font, value: editorFont, range: newRange)
            if theme != .standard {
                storage.addAttribute(.foregroundColor, value: theme.palette.text, range: newRange)
            }
        }
        var selected = shift(selection)
        // Text that comes back at the caret goes before it, as when it was typed.
        if selection.length == 0, oldRange.length == 0, selection.location == oldRange.location {
            selected.location = NSMaxRange(newRange)
        }
        textView.setSelectedRange(selected)
    }

    // MARK: References to other lines

    /// An input method is composing over an edit that moved lines. References still have their old
    /// numbers, so the text must not be evaluated or saved until `settleReferences()` succeeds.
    var isHoldingEdit: Bool { referenceTracker != nil }

    /// Writes the new numbers of references whose lines moved, as part of the edit that moved them.
    /// Returns false while an input method is composing; call it again when the composition ends.
    func settleReferences() -> Bool {
        guard let tracker = referenceTracker else { return true }
        guard !textView.hasMarkedText() else { return false }
        referenceTracker = nil
        let changes = tracker.changes
        guard !changes.isEmpty else { return true }

        isRewriting = true
        defer { isRewriting = false }
        guard textView.shouldChangeText(
            inRanges: changes.map { NSValue(range: $0.range) }, replacementStrings: changes.map(\.text)
        ) else { return true }
        replaceInsideLines(changes)
        textView.didChangeText()
        return true
    }

    /// The text system widens an edit that also changes attributes, as input methods do while composing.
    private func charactersChanged(in range: NSRange, changeInLength delta: Int, of text: NSString) -> NSRange {
        var (start, end) = (range.location, NSMaxRange(range))
        let old = previousText
        guard end - delta <= old.length else { return range }
        while start < min(end, end - delta), text.character(at: start) == old.character(at: start) { start += 1 }
        while end > start, end - delta > start, text.character(at: end - 1) == old.character(at: end - delta - 1) { end -= 1 }
        return NSRange(location: start, length: end - start)
    }

    /// Follows one of the user's edits. Runs for every keystroke, so it only looks at the edited text
    /// until a line break comes or goes.
    private func followReferences(replacing oldRange: NSRange, newLength: Int, in text: NSString) {
        let previous = previousText
        previousText = text
        let isNativeUndo = textView.allowsUndo
            && (textView.undoManager?.isUndoing == true || textView.undoManager?.isRedoing == true)
        guard !isRewriting, !isNativeUndo, NSMaxRange(oldRange) <= previous.length else { return }
        let inserted = text.substring(with: NSRange(location: oldRange.location, length: newLength)) as NSString
        if referenceTracker == nil, LineReferenceTracker.movesLines(replacing: oldRange, in: previous, with: inserted) {
            referenceTracker = LineReferenceTracker(text: previous)
        }
        referenceTracker?.follow(replacing: oldRange, in: previous, with: inserted, giving: text)
    }

    /// Replaces short ranges that contain no line breaks, such as reference numbers, without
    /// disturbing anything between them.
    private func replaceInsideLines(_ changes: [(range: NSRange, text: String)]) {
        guard let storage = textView.textStorage, let layout = textView.layoutManager else { return }
        let selection = textView.selectedRange()
        isReplacingInsideLines = true
        for change in changes.reversed() { storage.replaceCharacters(in: change.range, with: change.text) }
        isReplacingInsideLines = false
        previousText = (storage.string as NSString).copy() as! NSString

        let shift = TextShift(changes)
        presentation = presentation.adjusted(for: shift)
        editedLines = editedLines.map { shift($0) }
        uncoloredText = uncoloredText.map { shift($0) }
        gutter.moveRows { shift($0) }
        moveResultRows { shift($0) }
        let replaced = NSMutableIndexSet()
        for range in shift.newRanges {
            replaced.add(in: range)
            clearColors(in: range)
        }
        let palette = theme.palette
        for highlight in presentation.highlights where replaced.intersects(in: highlight.range) {
            color(highlight, in: palette, layout)
        }
        textView.setSelectedRange(shift(selection))
        needsLayout = true
    }

    /// Inserts a reference to the result of the line that starts at `offset`.
    func reuseResult(ofLineAt offset: Int) {
        if textView.hasMarkedText() {
            // Keep what is being composed, as clicking elsewhere in the text does.
            textView.unmarkText()
            textView.inputContext?.discardMarkedText()
            guard !textView.hasMarkedText() else { return }
        }
        let text = textView.string as NSString
        guard offset <= text.length else { return }
        var selection = textView.selectedRange()
        let source = LineReference.lineNumber(at: offset, in: text)
        let caret = LineReference.lineNumber(at: selection.location, in: text)
        guard source <= caret else {
            showNotice("Results can be reused on the lines below them.", atLineAt: offset)
            return
        }

        var inserted = LineReference.name(forLine: source, in: text as String)
        if source == caret {
            selection = NSRange(location: NSMaxRange(LineReference.lineContents(at: offset, in: text)), length: 0)
            inserted = "\n" + inserted
        } else {
            let spaces = CharacterSet.whitespacesAndNewlines
            if selection.location > 0, let before = Unicode.Scalar(text.character(at: selection.location - 1)),
               before != "(", !spaces.contains(before) { inserted = " " + inserted }
            let end = NSMaxRange(selection)
            if end < text.length, let after = Unicode.Scalar(text.character(at: end)),
               after != ")", !spaces.contains(after) { inserted += " " }
        }
        notice.dismiss()
        window?.makeFirstResponder(textView)
        textView.setSelectedRange(selection)
        textView.insertText(inserted, replacementRange: selection)
        textView.scrollRangeToVisible(textView.selectedRange())
    }

    private func showNotice(_ message: String, atLineAt offset: Int) {
        guard let row = gutter.rowFrame(atLine: offset) else { return }
        notice.show(message, near: convert(row, from: gutter), in: bounds)
    }

    /// Scrolls the editor to `range`, selects it without splitting composed characters,
    /// updates line numbers/results, and optionally flashes the native find indicator.
    func revealRange(_ range: NSRange, showIndicator: Bool = true) {
        layoutSubtreeIfNeeded()
        let text = textView.string as NSString
        let length = text.length
        let clampedLocation = max(0, min(range.location, length))
        let clampedEnd = max(clampedLocation, min(NSMaxRange(range), length))
        var safeRange = NSRange(location: clampedLocation, length: clampedEnd - clampedLocation)
        if safeRange.length > 0 {
            safeRange = text.rangeOfComposedCharacterSequences(for: safeRange)
        } else if safeRange.location < length {
            safeRange.location = text.rangeOfComposedCharacterSequence(at: safeRange.location).location
        }

        if let layout = textView.layoutManager, let container = textView.textContainer {
            let layoutEnd = min(length, NSMaxRange(safeRange) + 1)
            if layoutEnd > 0 {
                layout.ensureLayout(forCharacterRange: NSRange(location: 0, length: layoutEnd))
            } else {
                layout.ensureLayout(for: container)
            }
            textView.sizeToFit()
        }

        textView.setSelectedRange(safeRange)

        let clip = scrollView.contentView
        if safeRange.location == 0 && safeRange.length == 0 {
            let top = clip.constrainBoundsRect(NSRect(origin: .zero, size: clip.bounds.size)).origin
            clip.scroll(to: top)
            scrollView.reflectScrolledClipView(clip)
        } else {
            if let rect = rangeRect(for: safeRange), !textView.visibleRect.contains(rect) {
                var target = clip.bounds
                target.origin.y = rect.midY - clip.bounds.height / 2
                let constrained = clip.constrainBoundsRect(target)
                clip.scroll(to: constrained.origin)
                scrollView.reflectScrolledClipView(clip)
            }
            textView.scrollRangeToVisible(safeRange)
        }

        needsLayout = true
        layoutSubtreeIfNeeded()

        if showIndicator && safeRange.length > 0 && window?.isVisible == true {
            textView.showFindIndicator(for: safeRange)
        }
    }

    private func rangeRect(for range: NSRange) -> NSRect? {
        guard let layout = textView.layoutManager, let container = textView.textContainer else { return nil }
        let length = textView.textStorage?.length ?? 0
        let origin = textView.textContainerOrigin
        if range.location >= length {
            if layout.extraLineFragmentTextContainer != nil {
                return layout.extraLineFragmentRect.offsetBy(dx: origin.x, dy: origin.y)
            }
            guard length > 0 else { return nil }
            let glyph = layout.glyphIndexForCharacter(at: length - 1)
            return layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).offsetBy(dx: origin.x, dy: origin.y)
        }
        let charRange = range.length > 0 ? range : NSRange(location: range.location, length: 1)
        let glyphs = layout.glyphRange(forCharacterRange: charRange, actualCharacterRange: nil)
        guard glyphs.length > 0 else { return nil }
        return layout.boundingRect(forGlyphRange: glyphs, in: container).offsetBy(dx: origin.x, dy: origin.y)
    }

    /// Shows the results evaluated for text revision `revision`, the current one when nil.
    func show(_ presentation: EditorPresentation, forTextRevision revision: Int? = nil) {
        resultsRevision = revision ?? textRevision
        defer { updateSelectionTotal(force: true) }
        // Even the same results must color the edited lines: new text has no color yet, and text whose
        // highlight the edit broke still has its old one.
        guard presentation != self.presentation || editedLines != nil else { return }
        let changed = EditorPresentation.changedRange(from: self.presentation.highlights, to: presentation.highlights)
        self.presentation = presentation
        // Color only what this evaluation changed, and the lines edited since the last one.
        let recolored = NSRange.union([changed, editedLines].compactMap { $0 })
        editedLines = nil
        uncoloredText = []
        if let recolored { colorHighlights(in: recolored) }
        needsLayout = true
    }

    /// Moves the shown results and colors with an edit, before anything is drawn for it.
    fileprivate func textStorageEdited(_ storage: NSTextStorage, range: NSRange, changeInLength delta: Int) {
        lineStarts = nil
        selectionTotalSpans = nil
        // `replaceInsideLines` moves everything once, after its last replacement.
        guard !isReplacingInsideLines else {
            textChanged()
            return
        }
        let text = (storage.string as NSString).copy() as! NSString
        let replaced = range
        let range = charactersChanged(in: range, changeInLength: delta, of: text)
        if range.length == 0, delta == 0 {
            // The same text again, such as 1 typed over 1: nothing moves and nothing will be evaluated.
            uncoloredText.append(replaced)
            editedLines = NSRange.union([editedLines, replaced].compactMap { $0 })
            needsLayout = true
            return
        }
        textChanged()
        let oldRange = NSRange(location: range.location, length: range.length - delta)
        let isLineStart = { (offset: Int) in LineReference.isLineStart(offset, in: text) }
        notice.dismiss()
        followReferences(replacing: oldRange, newLength: range.length, in: text)
        presentation = presentation.adjusted(replacing: oldRange, newLength: range.length, isLineStart: isLineStart)
        gutter.moveRows {
            EditorPresentation.adjustedLineOffset($0, replacing: oldRange, newLength: range.length, isLineStart: isLineStart)
        }
        moveResultRows {
            EditorPresentation.adjustedLineOffset($0, replacing: oldRange, newLength: range.length, isLineStart: isLineStart)
        }
        // The layout manager hears about this edit only after it ends, so its colors have to wait for
        // the layout pass that comes before drawing.
        func moved(_ earlier: NSRange) -> NSRange {
            let start = earlier.location <= range.location ? earlier.location : max(range.location, earlier.location + delta)
            let end = NSMaxRange(earlier) <= range.location ? NSMaxRange(earlier) : max(start, NSMaxRange(earlier) + delta)
            return NSRange(location: start, length: end - start)
        }
        uncoloredText = uncoloredText.map(moved) + [range]
        // A line break also edits the line after it, whose text may have the color of the line it left.
        let affected = NSRange(location: range.location, length: min(range.length + 1, text.length - range.location))
        // Replaced text lost its color even where it stayed the same.
        let lines = LineReference.lineRange(covering: NSUnionRange(affected, replaced), in: text)
        editedLines = editedLines.map { NSUnionRange(moved($0), lines) } ?? lines
        needsLayout = true
    }

    /// Keeps results on several rows attached to their lines through an edit, as the layout manager
    /// lays the edited text out again before the next evaluation.
    private func moveResultRows(_ offset: (Int) -> Int?) {
        guard !resultRows.isEmpty else { return }
        var moved: [Int: [String]] = [:]
        for (old, rows) in resultRows.sorted(by: { $0.key > $1.key }) {
            if let new = offset(old), moved[new] == nil { moved[new] = rows }
        }
        resultRows = moved
        resultRowsBasis = nil
    }

    /// Works out which settle-up results and amounts in words need several rows at the current width and font, and has the
    /// layout manager make room below the lines whose number of rows changed.
    private func updateResultRows() {
        guard let editorFont, let layout = textView.layoutManager, let container = textView.textContainer else { return }
        let width = gutter.titleWidth()
        let candidates = presentation.results.filter(\.mayTakeRows)
        if let basis = resultRowsBasis, basis.width == width, basis.font == editorFont, basis.results == candidates { return }
        let sameMeasure = measuredRowsBasis.map { $0.width == width && $0.font == editorFont } ?? false
        resultRowsBasis = (candidates, width, editorFont)
        measuredRowsBasis = (width, editorFont)

        var rows: [Int: [String]] = [:]
        var measured: [String: [String]] = [:]
        for result in candidates {
            let lines = measured[result.text] ?? (sameMeasure ? measuredRows[result.text] : nil)
                ?? ResultRows.rows(for: result.text, parts: result.rowParts, isTransfers: !result.isInWords, font: editorFont, width: width)
            measured[result.text] = lines
            // One shortened transfer is a row of its own too, though it needs no room.
            if lines != [result.text] { rows[result.lineOffset] = lines }
        }
        measuredRows = measured
        let advance = ceil(layout.defaultLineHeight(for: editorFont))
        let changed = Set(rows.keys).union(resultRows.keys).filter {
            rows[$0]?.count != resultRows[$0]?.count || (advance != resultRowAdvance && rows[$0] != nil)
        }
        guard !changed.isEmpty else {
            resultRows = rows
            return
        }
        // Room that comes or goes above the visible text must not move it.
        let firstVisible = visibleCharacters(layout, in: container).location
        let anchor = changed.contains { $0 < firstVisible } ? scrollAnchor() : nil
        resultRows = rows
        resultRowAdvance = advance
        let text = textView.string as NSString
        for offset in changed.sorted() where offset < text.length {
            layout.invalidateLayout(forCharacterRange: LineReference.lineRange(at: offset, in: text), actualCharacterRange: nil)
        }
        if let anchor { restore(anchor) }
    }

    /// Makes the last line fragment of a line whose result takes several rows tall enough for them,
    /// counting the rows the line's own wrapped text already covers.
    fileprivate func makeRoomForResultRows(
        _ layout: NSLayoutManager, fragment: inout NSRect, used: inout NSRect, glyphs: NSRange
    ) -> Bool {
        guard !resultRowStarts.isEmpty, let storage = layout.textStorage else { return false }
        let text = storage.string as NSString
        let characters = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        // Only the last row of a source line, as the evaluator divides the text, gets room; TextKit also
        // ends a row inside a paragraph, as at U+2028. Two characters tell.
        let end = NSMaxRange(characters)
        guard end == text.length || LineReference.isLineStart(end, in: text) else { return false }
        // The nearest line with rows at or above this row; it is this row's line only if it ends here.
        // Only that line, one with a result on several rows, is read, never a long line of prose.
        var low = 0, high = resultRowStarts.count
        while low < high {
            let middle = (low + high) / 2
            if resultRowStarts[middle] <= characters.location { low = middle + 1 } else { high = middle }
        }
        guard low > 0, let rows = resultRows[resultRowStarts[low - 1]] else { return false }
        let paragraph = LineReference.lineRange(at: resultRowStarts[low - 1], in: text)
        guard NSMaxRange(paragraph) == end else { return false }
        var top = fragment.minY
        if paragraph.location < characters.location {
            let first = layout.glyphIndexForCharacter(at: paragraph.location)
            top = layout.lineFragmentRect(forGlyphAt: first, effectiveRange: nil, withoutAdditionalLayout: true).minY
        }
        let extra = top + CGFloat(rows.count) * resultRowAdvance - fragment.maxY
        guard extra > 0 else { return false }
        fragment.size.height += extra
        // The text view is as tall as the used text, so the last line's rows count as used.
        if NSMaxRange(paragraph) == text.length { used.size.height += extra }
        return true
    }

    override func layout() {
        super.layout()
        for range in uncoloredText { colorHighlights(in: range) }
        uncoloredText = []
        guard !bounds.isEmpty else { return }
        let gutterWidth = resultsWidth(chosen: chosenResultsWidth)
        let numbersWidth = lineNumbers.width(forLineCount: currentLineStarts().count)
        let split = bounds.maxX - gutterWidth
        // One more digit narrows the text, which can rewrap the lines above the visible ones.
        let anchor = lineNumbers.frame.width > 0 && lineNumbers.frame.width != numbersWidth ? scrollAnchor() : nil
        lineNumbers.frame = NSRect(x: bounds.minX, y: bounds.minY, width: numbersWidth, height: bounds.height)
        scrollView.frame = NSRect(
            x: bounds.minX + numbersWidth, y: bounds.minY,
            width: max(0, bounds.width - gutterWidth - numbersWidth), height: bounds.height
        )
        gutter.frame = NSRect(x: split, y: bounds.minY, width: gutterWidth, height: bounds.height)
        divider.frame = NSRect(
            x: split - ResultsDivider.inputOverlap, y: bounds.minY, width: ResultsDivider.hitWidth, height: bounds.height
        )
        scrollView.layoutSubtreeIfNeeded()
        if let anchor { restore(anchor) }
        updateResultRows()
        updateLineNumbers()
        updateGutter()
    }

    @objc private func clipBoundsChanged() {
        notice.dismiss()
        needsLayout = true
    }

    @objc private func selectionChanged() {
        needsLayout = true
        onSelectionChange?(textView.selectedRange())
        updateSelectionTotal(force: false)
    }

    /// Adds up the selected lines from the results already shown; nothing is evaluated again.
    /// `force` after the results or their formatting change; otherwise the same lines keep their total.
    private func updateSelectionTotal(force: Bool) {
        let selections = textView.selectedRanges.map(\.rangeValue).filter { $0.length > 0 }
        var total: SelectionTotal?
        if !selections.isEmpty, let selectionTotaling, isPresentationCurrent {
            let spans = SelectionTotaling.touched(presentation.results, lineStarts: currentLineStarts(), selections: selections)
            if !force, spans == selectionTotalSpans { return }
            selectionTotalSpans = spans
            total = selectionTotaling.total(of: presentation.results, in: spans)
        } else {
            selectionTotalSpans = nil
        }
        guard total != selectionTotal else { return }
        selectionTotal = total
        onSelectionTotalChange?(total)
    }

    /// Whether the shown results were evaluated for the text as it is now.
    private var isPresentationCurrent: Bool { resultsRevision == textRevision }

    /// Characters changed: the shown results are for older text until the next evaluation is published.
    private func textChanged() {
        textRevision += 1
        guard selectionTotal != nil else { return }
        selectionTotal = nil
        onSelectionTotalChange?(nil)
    }

    private func currentLineStarts() -> [Int] {
        if let lineStarts { return lineStarts }
        let starts = LineReference.lineStarts(in: textView.string as NSString)
        lineStarts = starts
        return starts
    }

    /// The characters on screen, including lines that are only partly visible.
    private func visibleCharacters(_ layout: NSLayoutManager, in container: NSTextContainer) -> NSRange {
        let origin = textView.textContainerOrigin
        let glyphs = layout.glyphRange(
            forBoundingRect: textView.visibleRect.offsetBy(dx: -origin.x, dy: -origin.y), in: container
        )
        return layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
    }

    /// Numbers the visible lines, each beside its first visual row.
    private func updateLineNumbers() {
        guard let layout = textView.layoutManager, let container = textView.textContainer, let editorFont else { return }
        let starts = currentLineStarts()
        let visible = visibleCharacters(layout, in: container)
        let origin = textView.textContainerOrigin
        let text = textView.string as NSString
        let controls = CharacterSet.controlCharacters.union(.newlines)
        let emptyBaseline = layout.defaultBaselineOffset(for: editorFont)
        var rows: [LineNumberGutter.Row] = []
        func add(_ line: Int, baseline: CGFloat) {
            let y = textView.convert(NSPoint(x: 0, y: baseline + origin.y), to: lineNumbers).y
            // A few rare line breaks, such as a vertical tab, don't start a new row in the text.
            if rows.last?.baseline != y { rows.append(LineNumberGutter.Row(number: line + 1, baseline: y)) }
        }

        var line = starts.firstIndex(atLeast: visible.location)
        while line < starts.count, starts[line] < NSMaxRange(visible) {
            let glyph = layout.glyphIndexForCharacter(at: starts[line])
            let rect = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            // Line breaks and tabs draw nothing, and their glyphs aren't placed on the baseline.
            let isControl = Unicode.Scalar(text.character(at: starts[line])).map { controls.contains($0) } ?? false
            add(line, baseline: rect.minY + (isControl ? emptyBaseline : layout.location(forGlyphAt: glyph).y))
            line += 1
        }
        // The empty last line has no characters, only a place for the caret.
        if line == starts.count - 1, starts[line] == text.length, layout.extraLineFragmentTextContainer != nil {
            add(line, baseline: layout.extraLineFragmentRect.minY + emptyBaseline)
        }
        let caret = starts.firstIndex(atLeast: textView.selectedRange().location + 1)
        lineNumbers.show(rows, caretLine: caret)
    }

    private func updateGutter() {
        guard !(presentation.results.isEmpty && presentation.references.isEmpty && presentation.explanations.isEmpty),
              let layout = textView.layoutManager, let container = textView.textContainer, let editorFont else {
            gutter.display([], explanations: [], font: nil)
            referenceHelp.show([], in: textView)
            return
        }
        let origin = textView.textContainerOrigin
        let visibleCharacters = visibleCharacters(layout, in: container)
        let end = NSMaxRange(visibleCharacters)
        // The rows of a result can show below its line after the line itself has scrolled away.
        let firstLine = resultRows.isEmpty ? visibleCharacters.location
            : LineReference.lineRange(at: visibleCharacters.location, in: textView.string as NSString).location
        func visibleRows(_ results: [EditorPresentation.Result]) -> [ResultGutter.Row] {
            var rows: [ResultGutter.Row] = []
            for result in results {
                guard result.lineOffset >= firstLine else { continue }
                guard result.lineOffset < end else { break }
                let glyph = layout.glyphIndexForCharacter(at: result.lineOffset)
                var fragment = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
                    .offsetBy(dx: origin.x, dy: origin.y)
                let lines = result.mayTakeRows ? resultRows[result.lineOffset] ?? [] : []
                if !lines.isEmpty { fragment.size.height = CGFloat(lines.count) * resultRowAdvance }
                let rect = textView.convert(fragment, to: gutter)
                if rect.maxY > gutter.bounds.minY, rect.minY < gutter.bounds.maxY {
                    rows.append(ResultGutter.Row(result: result, rect: rect, lines: lines, lineHeight: resultRowAdvance))
                }
            }
            return rows
        }
        gutter.display(visibleRows(presentation.results), explanations: visibleRows(presentation.explanations), font: editorFont)

        var help: [HelpAreas.Area] = []
        for reference in presentation.references {
            guard reference.range.location >= visibleCharacters.location else { continue }
            guard NSMaxRange(reference.range) <= end else { break }
            let glyphs = layout.glyphRange(forCharacterRange: reference.range, actualCharacterRange: nil)
            let rect = layout.boundingRect(forGlyphRange: glyphs, in: container).offsetBy(dx: origin.x, dy: origin.y)
            help.append(HelpAreas.Area(rect: rect, text: reference.help))
        }
        referenceHelp.show(help, in: textView)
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

extension TallyEditorView: NSLayoutManagerDelegate {
    nonisolated func layoutManager(
        _ layoutManager: NSLayoutManager, shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
        in textContainer: NSTextContainer, forGlyphRange glyphRange: NSRange
    ) -> Bool {
        MainActor.assumeIsolated {
            makeRoomForResultRows(layoutManager, fragment: &lineFragmentRect.pointee, used: &lineFragmentUsedRect.pointee,
                                  glyphs: glyphRange)
        }
    }
}

/// Tooltips for parts of a view. Views don't retain tooltip owners, so this does.
@MainActor
private struct HelpAreas {
    struct Area: Equatable {
        let rect: NSRect
        let text: String
    }

    private var areas: [Area] = []
    private var tags: [NSView.ToolTipTag] = []
    private var owners: [NSString] = []

    mutating func show(_ areas: [Area], in view: NSView) {
        guard areas != self.areas else { return }
        for tag in tags { view.removeToolTip(tag) }
        self.areas = areas
        owners = areas.map { $0.text as NSString }
        tags = zip(areas, owners).map { view.addToolTip($0.rect, owner: $1, userData: nil) }
    }
}

/// A result. Clicking it reuses the result; Command-click and the context menu also copy it.
@MainActor
private final class ResultButton: NSButton {
    var lineOffset = 0
    /// The whole result, also when it is shown on several rows.
    var resultText = ""
    /// What the title shows when it is on several rows: the rows, font, line height and width it was made for.
    /// `setPalette` clears it.
    var rowsKey: [AnyHashable]?
    private(set) var isCommandClick = false

    override func mouseDown(with event: NSEvent) {
        isCommandClick = event.modifierFlags.contains(.command)
        super.mouseDown(with: event)
        isCommandClick = false
    }
}

@MainActor
private final class ResultGutter: NSView {
    struct Row {
        let result: EditorPresentation.Result
        let rect: NSRect
        /// The rows of a result that takes several, each `lineHeight` tall; empty for one row.
        var lines: [String] = []
        var lineHeight: CGFloat = 0
    }

    weak var scrollView: NSScrollView?
    /// Both take the offset of the result's line.
    var insertReference: (Int) -> Void = { _ in }
    var copied: (Int) -> Void = { _ in }
    var pasteboard = NSPasteboard.general
    private var buttons: [Int: ResultButton] = [:]
    private var explanationHelp = HelpAreas()
    private let horizontalInset: CGFloat = 14
    private var palette = ColorTheme.standard.palette
    /// Measures the room for a title; an empty title gets none.
    private let measuringButton = ResultButton(title: "0", target: nil, action: nil)

    init() {
        super.init(frame: .zero)
        clipsToBounds = true
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Results")
        measuringButton.isBordered = false
        measuringButton.alignment = .right
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init()") }

    override var isOpaque: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        palette.resultsBackground.setFill()
        dirtyRect.fill()
        palette.divider.setFill()
        let pixel = 1 / (window?.backingScaleFactor ?? 1)
        NSRect(x: bounds.minX, y: bounds.minY, width: pixel, height: bounds.height).fill()
    }

    func setPalette(_ palette: ThemePalette) {
        self.palette = palette
        for button in buttons.values {
            button.contentTintColor = palette.result
            button.rowsKey = nil
        }
        needsDisplay = true
    }

    override func scrollWheel(with event: NSEvent) {
        scrollView?.scrollWheel(with: event)
    }

    /// Keeps each result's button attached to its line when an edit moves line offsets.
    func moveRows(_ offset: (Int) -> Int?) {
        var moved: [Int: ResultButton] = [:]
        // When a deleted line's result meets the next line's, the next line keeps its own.
        for (old, button) in buttons.sorted(by: { $0.key > $1.key }) {
            if let new = offset(old), moved[new] == nil {
                moved[new] = button
                button.lineOffset = new
            } else {
                button.removeFromSuperview()
            }
        }
        buttons = moved
    }

    func rowFrame(atLine offset: Int) -> NSRect? { buttons[offset]?.frame }

    /// The width a result's text has in the column, the same for every row.
    func titleWidth() -> CGFloat {
        let inset = min(horizontalInset, bounds.width / 8)
        let labelWidth = max(0, bounds.width - 2 * inset)
        measuringButton.frame = NSRect(x: 0, y: 0, width: labelWidth, height: 18)
        return (measuringButton.cell as? NSButtonCell)?.titleRect(forBounds: measuringButton.bounds).width ?? labelWidth
    }

    func display(_ rows: [Row], explanations: [Row], font: NSFont?) {
        explanationHelp.show(explanations.map {
            HelpAreas.Area(rect: NSRect(x: 0, y: $0.rect.minY, width: bounds.width, height: $0.rect.height), text: $0.result.text)
        }, in: self)
        var remaining = buttons
        var next: [Int: ResultButton] = [:]
        let inset = min(horizontalInset, bounds.width / 8)
        let labelWidth = bounds.width - 2 * inset
        let available = titleWidth()

        for row in rows {
            let result = row.result
            let button = remaining.removeValue(forKey: result.lineOffset) ?? makeButton()
            let copyHelp = "Click to reuse on a line below. ⌘-click to copy \(result.text)"
            let help = result.detail.map { "\($0)\n\n\(copyHelp)" } ?? copyHelp
            if button.resultText != result.text || button.toolTip != help {
                button.resultText = result.text
                button.toolTip = help
                button.setAccessibilityLabel("Result, \(result.text)")
            }
            button.lineOffset = result.lineOffset
            button.frame = NSRect(x: inset, y: row.rect.minY, width: labelWidth, height: row.rect.height)
            if let font, !row.lines.isEmpty {
                showRows(row.lines, lineHeight: row.lineHeight, in: button, font: font, width: available)
            } else {
                if button.rowsKey != nil || button.title != result.text {
                    button.rowsKey = nil
                    button.title = result.text
                    button.cell?.wraps = false
                    button.lineBreakMode = .byTruncatingTail
                }
                if let font { button.font = fittedFont(font, for: result.text, width: available) }
            }
            next[result.lineOffset] = button
        }

        for button in remaining.values {
            button.removeFromSuperview()
        }
        buttons = next
    }

    private func fittedFont(_ font: NSFont, for title: String, width: CGFloat) -> NSFont {
        ResultRows.fittedFont(font, for: title, width: width)
    }

    /// One row under another, right-aligned, each as tall as a line of text, in the size that fits the widest.
    private func showRows(_ lines: [String], lineHeight: CGFloat, in button: ResultButton, font: NSFont, width: CGFloat) {
        let fitted = lines.map { fittedFont(font, for: $0, width: width) }.min { $0.pointSize < $1.pointSize } ?? font
        let key: [AnyHashable] = [lines, fitted, lineHeight, width]
        guard button.rowsKey != key else { return }
        button.rowsKey = key
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .right
        paragraph.lineBreakMode = .byTruncatingTail
        paragraph.minimumLineHeight = lineHeight
        paragraph.maximumLineHeight = lineHeight
        // Centered in each row, as a single result is in its line.
        let lift = (lineHeight - ceil(NSLayoutManager().defaultLineHeight(for: fitted))) / 2
        button.cell?.wraps = true
        button.lineBreakMode = .byClipping
        button.attributedTitle = NSAttributedString(string: lines.joined(separator: "\n"), attributes: [
            .font: fitted,
            .foregroundColor: palette.result ?? NSColor.controlTextColor,
            .paragraphStyle: paragraph,
            .baselineOffset: max(0, lift),
        ])
    }

    private func makeButton() -> ResultButton {
        let button = ResultButton(title: "", target: self, action: #selector(clickResult(_:)))
        button.isBordered = false
        button.contentTintColor = palette.result
        button.alignment = .right
        button.lineBreakMode = .byTruncatingTail
        button.setAccessibilityHelp("Inserts a reference to this result at the insertion point")
        button.setAccessibilityCustomActions([
            NSAccessibilityCustomAction(name: "Insert Reference") { [weak self, weak button] in
                button.map { self?.insertReference($0.lineOffset) } != nil
            },
            NSAccessibilityCustomAction(name: "Copy Result") { [weak self, weak button] in
                button.map { self?.copy($0) } != nil
            },
        ])
        let menu = NSMenu()
        for (title, action) in [("Copy Result", #selector(copyFromMenu(_:))), ("Insert Reference", #selector(insertFromMenu(_:)))] {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = WeakButton(button: button)
        }
        button.menu = menu
        addSubview(button)
        return button
    }

    /// The button owns its menu, so the menu must not own the button.
    private final class WeakButton {
        weak var button: ResultButton?
        init(button: ResultButton) { self.button = button }
    }

    @objc private func clickResult(_ sender: ResultButton) {
        if sender.isCommandClick { copy(sender) } else { insertReference(sender.lineOffset) }
    }

    @objc private func copyFromMenu(_ sender: NSMenuItem) {
        if let button = (sender.representedObject as? WeakButton)?.button { copy(button) }
    }

    @objc private func insertFromMenu(_ sender: NSMenuItem) {
        if let button = (sender.representedObject as? WeakButton)?.button { insertReference(button.lineOffset) }
    }

    private func copy(_ button: ResultButton) {
        pasteboard.clearContents()
        pasteboard.setString(button.resultText, forType: .string)
        copied(button.lineOffset)
    }
}
