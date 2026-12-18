import AppKit
import SwiftUI

/// One of Tally's real views in a window that never goes on screen. The views draw themselves, and
/// every result comes from the real engine.
@MainActor
final class Stage {
    enum Kind { case window, quick }

    let window: NSWindow
    private let workspace: TallyWorkspace
    private let kind: Kind

    init(
        _ kind: Kind = .window, title: String, text: String, size: NSSize, dark: Bool = false,
        theme: ColorTheme = .standard, fontSize: Int = 15, resultsWidth: Double? = nil,
        samplePrices: Bool = false
    ) {
        self.kind = kind
        let root = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TALLY_MEDIA_WORK"]!).appending(path: UUID().uuidString)
        // With the network blocked, currencies use the rates bundled with the app, or the sample prices.
        if samplePrices {
            do { try SamplePrices.save(in: root) } catch { fatalError("\(error)") }
        }
        workspace = TallyWorkspace(root: root, defaults: MemoryDefaults(), showsMenuBarItem: false)
        workspace.preferences.colorTheme = theme
        workspace.preferences.fontSize = fontSize
        workspace.preferences.resultsWidth = resultsWidth
        workspace.preferences.quickResultsWidth = resultsWidth
        let note = workspace.library.selected!
        workspace.library.rename(note, to: title)
        workspace.library.edit(note, text: text)

        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        switch kind {
        case .window:
            window = FrontWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false
            )
            let host = NSHostingController(rootView: TallyWindow(workspace: workspace))
            host.sizingOptions = []
            host.sceneBridgingOptions = [.toolbars, .title]
            window.contentViewController = host
            // Outside a scene, AppKit doesn't hear about the hidden toolbar background of a themed window.
            window.titlebarAppearsTransparent = theme != .standard
        case .quick:
            window = FrontWindow(
                contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false
            )
            window.isOpaque = false
            window.backgroundColor = .clear
            let host = NSHostingView(rootView: QuickNotepadView(workspace: workspace))
            host.sizingOptions = []
            window.contentView = host
        }
        window.isReleasedWhenClosed = false
        window.title = "Tally"
        window.colorSpace = .sRGB
        window.setFrame(NSRect(origin: .zero, size: size), display: false)
        workspace.becameActive()
        wait(1)
        workspace.focusEditor(on: kind == .window ? .workspace : .quick)
        caret(after: text)
        waitForPriceStatus()
    }

    var editor: TallyEditorView { Self.find(TallyEditorView.self, in: window.contentView!)! }
    var textView: NSTextView { editor.textView }

    /// Lets SwiftUI and the editor's delayed evaluation finish.
    func wait(_ seconds: TimeInterval = 0.12) {
        RunLoop.main.run(until: .now.addingTimeInterval(seconds))
        window.layoutIfNeeded()
    }

    /// Tally looks for coins and tickers one second after the last edit, then updates the status lines.
    func waitForPriceStatus() { wait(1.3) }

    // MARK: Editing, through the same entry points as the keyboard and the mouse

    func type(_ text: String) { textView.insertText(text, replacementRange: textView.selectedRange()) }

    /// Puts the caret after the first occurrence of `text`.
    func caret(after text: String) {
        textView.setSelectedRange(NSRange(location: NSMaxRange(range(of: text)), length: 0))
    }

    /// Clicks whatever is under `point`, which must be a result.
    func clickResult(at point: NSPoint) {
        guard let button = window.contentView!.superview!.hitTest(point) as? NSButton else { fatalError("No result at \(point)") }
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            )!
        }
        NSApp.postEvent(event(.leftMouseUp), atStart: true)
        button.mouseDown(with: event(.leftMouseDown))
    }

    /// Just left of a result's text, where a click counts and the pointer hides nothing, in window coordinates.
    func result(_ title: String) -> NSPoint {
        func buttons(in view: NSView) -> [NSButton] { view.subviews.flatMap { ($0 as? NSButton).map { [$0] } ?? buttons(in: $0) } }
        guard let button = buttons(in: editor).first(where: { $0.title == title }) else { fatalError("No result \(title)") }
        let width = (title as NSString).size(withAttributes: [.font: button.font!]).width
        return button.convert(NSPoint(x: button.bounds.maxX - width - 18, y: button.bounds.midY), to: nil)
    }

    /// The caret position after `text`, in window coordinates.
    func point(after text: String) -> NSPoint {
        let layout = textView.layoutManager!, origin = textView.textContainerOrigin
        let glyphs = layout.glyphRange(forCharacterRange: range(of: text), actualCharacterRange: nil)
        let rect = layout.boundingRect(forGlyphRange: glyphs, in: textView.textContainer!).offsetBy(dx: origin.x, dy: origin.y)
        return textView.convert(NSPoint(x: rect.maxX, y: rect.midY), to: nil)
    }

    private func range(of text: String) -> NSRange {
        let range = (textView.string as NSString).range(of: text)
        guard range.location != NSNotFound || text.isEmpty else { fatalError("No text \(text)") }
        return text.isEmpty ? NSRange(location: 0, length: 0) : range
    }

    // MARK: Drawing

    /// The whole window, including its title bar, at two pixels per point. `pointer` is drawn in.
    func image(pointer: Pointer? = nil) -> CGImage {
        let view = kind == .window ? window.contentView!.superview! : window.contentView!
        view.layoutSubtreeIfNeeded()
        let size = view.bounds.size
        let drawn = NSBitmapImageRep.canvas(size)
        view.cacheDisplay(in: view.bounds, to: drawn)
        guard kind == .window else { return drawn.cgImage! }

        // The window server rounds the corners and adds the thin outline of a window on screen.
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return .draw(size) {
            let shape = NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 10, yRadius: 10)
            NSGraphicsContext.saveGraphicsState()
            shape.addClip()
            drawn.draw(in: NSRect(origin: .zero, size: size))
            pointer?.draw()
            NSGraphicsContext.restoreGraphicsState()
            let line = NSBezierPath(roundedRect: NSRect(origin: .zero, size: size).insetBy(dx: 0.25, dy: 0.25), xRadius: 9.75, yRadius: 9.75)
            line.lineWidth = 0.5
            (dark ? NSColor(white: 0.42, alpha: 1) : NSColor(white: 0.72, alpha: 1)).setStroke()
            line.stroke()
        }
    }

    private static func find<V: NSView>(_ type: V.Type, in view: NSView) -> V? {
        if let match = view as? V { return match }
        for child in view.subviews { if let match = find(type, in: child) { return match } }
        return nil
    }
}

/// The system's own pointer image, drawn over the window because there is no real one offscreen.
struct Pointer {
    var position: NSPoint
    var isOverText = false
    /// A ring around the pointer marks a click.
    var isClicking = false

    @MainActor
    func draw() {
        if isClicking {
            NSColor.systemBlue.withAlphaComponent(0.3).setFill()
            NSBezierPath(ovalIn: NSRect(x: position.x - 15, y: position.y - 15, width: 30, height: 30)).fill()
        }
        let cursor = isOverText ? NSCursor.iBeam : NSCursor.arrow
        let size = cursor.image.size
        cursor.image.draw(in: NSRect(
            x: position.x - cursor.hotSpot.x, y: position.y - size.height + cursor.hotSpot.y, width: size.width, height: size.height
        ))
    }
}

/// Draws as the frontmost window, with colored title bar buttons, without being shown or taking focus.
private final class FrontWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    override var canBecomeKey: Bool { true }
    // AppKit asks these when it draws title bar buttons and toolbar items.
    @objc(_hasActiveAppearance) func hasActiveAppearance() -> Bool { true }
    @objc(_hasKeyAppearance) func hasActiveKeyAppearance() -> Bool { true }
    @objc(_hasMainAppearance) func hasActiveMainAppearance() -> Bool { true }
}

/// Settings that are never written to disk, so no preferences on this Mac are read or changed.
private final class MemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]

    init() { super.init(suiteName: nil)! }

    override func object(forKey key: String) -> Any? { values[key] }
    override func string(forKey key: String) -> String? { values[key] as? String }
    override func data(forKey key: String) -> Data? { values[key] as? Data }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func set(_ value: Int, forKey key: String) { values[key] = value }
    override func set(_ value: Double, forKey key: String) { values[key] = value }
}

extension NSBitmapImageRep {
    /// An empty canvas with two pixels per point.
    static func canvas(_ size: NSSize) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!.retagging(with: .sRGB)!
        rep.size = size
        return rep
    }
}

extension CGImage {
    @MainActor
    static func draw(_ size: NSSize, _ body: () -> Void) -> CGImage {
        let rep = NSBitmapImageRep.canvas(size)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        body()
        NSGraphicsContext.restoreGraphicsState()
        return rep.cgImage!
    }
}
