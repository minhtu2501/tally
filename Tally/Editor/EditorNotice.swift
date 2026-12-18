import AppKit

/// A short message beside a result, such as why it can't be reused here. It fades by itself and never
/// takes clicks or focus.
@MainActor
final class EditorNotice: NSView {
    private let label = NSTextField(labelWithString: "")
    private var palette = ColorTheme.standard.palette
    private var dismissal: Task<Void, Never>?

    var message: String { label.stringValue }

    init() {
        super.init(frame: .zero)
        isHidden = true
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init()") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func setPalette(_ palette: ThemePalette) {
        self.palette = palette
        label.textColor = palette.text
        needsDisplay = true
    }

    /// Shows the message just below `rect`, or above it near the bottom edge, in the superview's coordinates.
    func show(_ message: String, near rect: NSRect, in bounds: NSRect) {
        label.stringValue = message
        label.sizeToFit()
        let size = NSSize(width: min(label.frame.width + 16, bounds.width), height: label.frame.height + 8)
        label.frame = NSRect(x: 8, y: 4, width: size.width - 16, height: label.frame.height)
        let below = rect.minY - size.height - 2
        frame = NSRect(
            x: max(bounds.minX, min(rect.maxX, bounds.maxX) - size.width),
            y: below >= bounds.minY ? below : min(rect.maxY + 2, bounds.maxY - size.height), width: size.width, height: size.height
        )
        isHidden = false
        needsDisplay = true
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
        dismissal?.cancel()
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { self?.dismiss() }
        }
    }

    func dismiss() {
        dismissal?.cancel()
        isHidden = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 5, yRadius: 5)
        palette.windowBackground.setFill()
        shape.fill()
        palette.divider.setStroke()
        shape.stroke()
    }
}
