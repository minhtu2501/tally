import AppKit

/// The numbers left of the text: N marks the line that `lineN` uses. They are drawn beside the text
/// view, so they are never part of the text, the selection or what VoiceOver reads.
@MainActor
final class LineNumberGutter: NSView {
    struct Row: Equatable {
        let number: Int
        /// In this view's flipped coordinates.
        let baseline: CGFloat
    }

    /// Takes the clicks and scrolling that land on the numbers.
    weak var textView: NSTextView?
    private(set) var rows: [Row] = []
    /// The one-based line that holds the caret, or the start of the selection.
    private(set) var caretLine = 0

    /// Room for three digits from the start, so the text moves only when a note reaches 1,000 lines.
    private static let minimumDigits = 3
    private static let leftInset: CGFloat = 8
    private var font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    private var palette = ColorTheme.standard.palette

    init() {
        super.init(frame: .zero)
        clipsToBounds = true
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init()") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    func setEditorFont(_ editorFont: NSFont) {
        let size = min(max(9, (editorFont.pointSize * 0.72).rounded()), 16)
        font = .monospacedDigitSystemFont(ofSize: size, weight: .regular)
        needsDisplay = true
    }

    func setPalette(_ palette: ThemePalette) {
        self.palette = palette
        needsDisplay = true
    }

    func width(forLineCount count: Int) -> CGFloat {
        let digits = max(Self.minimumDigits, String(count).count)
        return ceil(Self.leftInset + CGFloat(digits) * ("0" as NSString).size(withAttributes: [.font: font]).width)
    }

    func show(_ rows: [Row], caretLine: Int) {
        guard rows != self.rows || caretLine != self.caretLine else { return }
        self.rows = rows
        self.caretLine = caretLine
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        palette.editorBackground.setFill()
        dirtyRect.fill()
        for row in rows {
            let color = row.number == caretLine ? palette.text : palette.dimmed
            let number = NSAttributedString(string: String(row.number), attributes: [.font: font, .foregroundColor: color])
            // Without line fragment options, the rectangle's origin is the baseline.
            number.draw(with: NSRect(x: bounds.maxX - number.size().width, y: row.baseline, width: 0, height: 0))
        }
    }

    // A click beside a line puts the caret at its start, as in the text view's own margin.
    override func mouseDown(with event: NSEvent) {
        textView?.mouseDown(with: event)
    }

    override func scrollWheel(with event: NSEvent) {
        textView?.enclosingScrollView?.scrollWheel(with: event)
    }
}

extension [Int] {
    /// The index of the first element that is at least `value`, in ascending order.
    func firstIndex(atLeast value: Int) -> Int {
        var low = 0, high = count
        while low < high {
            let middle = (low + high) / 2
            if self[middle] < value { low = middle + 1 } else { high = middle }
        }
        return low
    }
}
