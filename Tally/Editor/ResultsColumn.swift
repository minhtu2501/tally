import AppKit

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
