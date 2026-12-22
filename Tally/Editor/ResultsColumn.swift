import AppKit
import TallyEngine

/// Widths of the results column for one editor font.
struct ResultsColumn: Equatable {
    let defaultWidth: CGFloat
    let minimumWidth: CGFloat
    let minimumInputWidth: CGFloat

    init(font: NSFont) {
        let digit = ("0" as NSString).size(withAttributes: [.font: font]).width
        // The default holds a date, time and zone without resizing in response to edits.
        defaultWidth = max(112, ceil(34 * digit + 28))
        minimumWidth = max(72, ceil(5 * digit + 28))
        minimumInputWidth = max(160, ceil(13 * digit + 36))
    }

    /// The width to show. `chosen` is never changed here, so it returns once there is room for it.
    /// `lineNumbers` is the part of `total` that the line numbers take from the input side.
    func width(chosen: CGFloat?, total: CGFloat, lineNumbers: CGFloat = 0) -> CGFloat {
        guard total > 0 else { return 0 }
        let minimumInputWidth = minimumInputWidth + lineNumbers
        guard total >= minimumWidth + minimumInputWidth else {
            return floor(total * minimumWidth / (minimumWidth + minimumInputWidth))
        }
        let wanted = chosen ?? min(defaultWidth, floor(total * 0.42))
        return min(max(wanted.rounded(), minimumWidth), floor(total - minimumInputWidth))
    }
}

/// How a result fits a results column, shared by the editor and Copy as Image so both look alike.
enum ResultRows {
    /// The smallest size a result is shrunk to before it is cut off or put on several rows.
    static func readableSize(for font: NSFont) -> CGFloat {
        max(min(12, font.pointSize), font.pointSize * 0.8)
    }

    /// `font`, or a smaller one down to the readable size, so that `text` fits `width` if it can.
    static func fittedFont(_ font: NSFont, for text: String, width: CGFloat) -> NSFont {
        let textWidth = ceil((text as NSString).size(withAttributes: [.font: font]).width)
        guard textWidth > width, width > 0 else { return font }
        return NSFont(descriptor: font.fontDescriptor, size: max(readableSize(for: font), font.pointSize * width / textWidth)) ?? font
    }

    /// The rows a result is drawn on: one, unless it has parts and doesn't fit `width` even in the smallest
    /// readable font. Then as many parts as fit go on each row. Transfers have a `·` between them, which ends
    /// every row but the last, and one too long for a row on its own keeps its amount: its names are shortened
    /// in the middle. Other parts are the words of an amount in words.
    static func rows(for result: String, parts: [String], isTransfers: Bool, font: NSFont, width: CGFloat) -> [String] {
        guard !result.isEmpty else { return [] }
        let readable = NSFont(descriptor: font.fontDescriptor, size: readableSize(for: font)) ?? font
        func fits(_ text: String) -> Bool { ceil((text as NSString).size(withAttributes: [.font: readable]).width) <= width }
        guard parts.count > 1 || isTransfers, !fits(result) else { return [result] }
        let separator = isTransfers ? Settlement.separator : " "
        let trailing = isTransfers ? " " + separator.trimmingCharacters(in: .whitespaces) : ""
        var rows: [String] = []
        var current: String?
        for part in parts {
            if let row = current, fits(row + separator + part + trailing) {
                current = row + separator + part
            } else {
                if let row = current { rows.append(row + trailing) }
                current = part
            }
        }
        if let current { rows.append(current) }
        return isTransfers ? rows.map { fits($0) ? $0 : shortenedTransfer($0, fits: fits) } : rows
    }

    /// `extraordinarylongname→an 60 USD` as `extraor…ame→an 60 USD`, shortening the longer name first,
    /// until it fits or both names are down to one letter and `…`.
    private static func shortenedTransfer(_ row: String, fits: (String) -> Bool) -> String {
        guard let arrow = row.firstIndex(of: "→"), let space = row[arrow...].firstIndex(of: " ") else { return row }
        let from = Array(row[..<arrow]), to = Array(row[row.index(after: arrow)..<space]), rest = row[space...]
        func shortened(_ name: [Character], to kept: Int) -> String {
            guard kept < name.count else { return String(name) }
            return String(name.prefix((kept + 1) / 2)) + "…" + String(name.suffix(kept / 2))
        }
        var keptFrom = from.count, keptTo = to.count
        func candidate() -> String { shortened(from, to: keptFrom) + "→" + shortened(to, to: keptTo) + rest }
        while !fits(candidate()), keptFrom > 1 || keptTo > 1 {
            if keptFrom >= keptTo { keptFrom -= 1 } else { keptTo -= 1 }
        }
        return candidate()
    }
}

/// The draggable strip on the results side of the divider line. It stops short of the input side so
/// the editor's scroller, which floats just left of the line, keeps its own clicks.
@MainActor
final class ResultsDivider: NSView {
    static let inputOverlap: CGFloat = 1
    static let hitWidth: CGFloat = 9
    private static let accessibilityStep: CGFloat = 16

    var currentWidth: () -> CGFloat = { 0 }
    var widthRange: () -> ClosedRange<CGFloat> = { 0...0 }
    /// Asks for a width; `nil` restores the default. `finished` is false while dragging.
    var resize: (_ width: CGFloat?, _ finished: Bool) -> Void = { _, _ in }

    private var dragStart: (x: CGFloat, width: CGFloat)?
    private(set) var isDragging = false

    init() {
        super.init(frame: .zero)
        toolTip = "Drag to resize. Double-click to restore the default width."
        setAccessibilityElement(true)
        setAccessibilityRole(.splitter)
        setAccessibilityLabel("Results column width")
        setAccessibilityOrientation(.vertical)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init()") }

    // Dragging leaves keyboard focus and the selection in the editor.
    override var acceptsFirstResponder: Bool { false }
    override var mouseDownCanMoveWindow: Bool { false }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeLeftRight)
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            dragStart = nil
            resize(nil, true)
        } else {
            dragStart = (event.locationInWindow.x, currentWidth())
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragStart else { return }
        isDragging = true
        NSCursor.resizeLeftRight.set()
        resize(clamped(dragStart.width + dragStart.x - event.locationInWindow.x), false)
    }

    override func mouseUp(with event: NSEvent) {
        defer { dragStart = nil }
        guard isDragging else { return }
        isDragging = false
        resize(currentWidth(), true)
    }

    private func clamped(_ width: CGFloat) -> CGFloat {
        let range = widthRange()
        return min(max(width.rounded(), range.lowerBound), range.upperBound)
    }

    override func accessibilityValue() -> Any? { NSNumber(value: Double(currentWidth())) }
    override func accessibilityValueDescription() -> String? { "\(Int(currentWidth())) points" }
    override func accessibilityMinValue() -> Any? { NSNumber(value: Double(widthRange().lowerBound)) }
    override func accessibilityMaxValue() -> Any? { NSNumber(value: Double(widthRange().upperBound)) }

    override func setAccessibilityValue(_ value: Any?) {
        guard let value = value as? NSNumber else { return }
        adjust(to: CGFloat(value.doubleValue))
    }

    override func accessibilityPerformIncrement() -> Bool {
        adjust(to: currentWidth() + Self.accessibilityStep)
        return true
    }

    override func accessibilityPerformDecrement() -> Bool {
        adjust(to: currentWidth() - Self.accessibilityStep)
        return true
    }

    private func adjust(to width: CGFloat) {
        resize(clamped(width), true)
        NSAccessibility.post(element: self, notification: .valueChanged)
    }
}
