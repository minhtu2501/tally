import AppKit
import SwiftUI
import TallyEngine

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
        samplePrices: Bool = false, extraNotes: [(title: String, text: String)] = [],
        makeUpdateController: ((TallyPreferences, @escaping @MainActor () -> Bool) -> AppUpdateController)? = nil
    ) {
        self.kind = kind
        let root = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TALLY_MEDIA_WORK"]!).appending(path: UUID().uuidString)
        // With the network blocked, offline transports supply today's rates and (when enabled) fixed sample prices.
        if samplePrices {
            do { try SamplePrices.save(in: root) } catch { fatalError("\(error)") }
        }
        workspace = TallyWorkspace(
            root: root, defaults: MemoryDefaults(),
            currencyRates: SamplePrices.rateService(in: root, samplePrices: samplePrices),
            prices: SamplePrices.priceSources(samplePrices: samplePrices),
            showsMenuBarItem: false,
            makeUpdateController: makeUpdateController
        )
        workspace.preferences.colorTheme = theme
        workspace.preferences.fontSize = fontSize
        workspace.preferences.resultsWidth = resultsWidth
        workspace.preferences.quickResultsWidth = resultsWidth
        let note = workspace.library.selected!
        for extra in extraNotes {
            let created = workspace.library.create()
            workspace.library.rename(created, to: extra.title)
            workspace.library.edit(created, text: extra.text)
            Thread.sleep(forTimeInterval: 0.01)
        }
        workspace.library.select(note.id)
        workspace.library.rename(note, to: title)
        workspace.library.edit(note, text: text)

        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        switch kind {
        case .window:
            window = FrontWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false
            )
            let host = NSHostingController(rootView: TallyWindow(workspace: workspace).environment(\.controlActiveState, .key))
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

    /// Selects from the start of `start` through the end of `end`, and waits for the selection readout.
    func select(from start: String, through end: String) {
        let first = range(of: start), last = range(of: end)
        textView.setSelectedRange(NSRange(location: first.location, length: NSMaxRange(last) - first.location))
        wait(0.25)
    }

    /// Opens a ready-made note from `template` through the same workspace entry point as New from Template.
    func openTemplate(_ template: NoteTemplate) {
        workspace.createNote(from: template, on: .workspace)
        wait(0.35)
        workspace.focusEditor(on: .workspace)
        textView.setSelectedRange(NSRange(location: template.cursorOffset, length: 0))
        waitForPriceStatus()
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
        let button = resultButton(title)
        let width = (title as NSString).size(withAttributes: [.font: button.font!]).width
        return button.convert(NSPoint(x: button.bounds.maxX - width - 18, y: button.bounds.midY), to: nil)
    }

    private func resultButton(_ title: String) -> NSButton {
        func buttons(in view: NSView) -> [NSButton] { view.subviews.flatMap { ($0 as? NSButton).map { [$0] } ?? buttons(in: $0) } }
        guard let button = buttons(in: editor).first(where: { $0.title == title }) else { fatalError("No result \(title)") }
        return button
    }

    /// Draws the window with the pointer resting on a result and a tooltip showing its real hover text.
    func imageWithResultTooltip(_ title: String) -> CGImage {
        let button = resultButton(title)
        guard let help = button.toolTip, !help.isEmpty else { fatalError("No tooltip for \(title)") }
        let width = (title as NSString).size(withAttributes: [.font: button.font!]).width
        let hoverPoint = button.convert(NSPoint(x: max(button.bounds.minX + 20, button.bounds.maxX - width - 46), y: button.bounds.midY), to: nil)
        let base = image(pointer: Pointer(position: hoverPoint))
        let baseSize = NSSize(width: base.width / 2, height: base.height / 2)
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua

        let font = NSFont.toolTipsFont(ofSize: 11.5)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 2.0
        paragraph.lineBreakMode = .byWordWrapping
        let textColor = dark ? NSColor(white: 0.93, alpha: 1) : NSColor(white: 0.12, alpha: 1)
        let attributed = NSAttributedString(string: help, attributes: [
            .font: font, .foregroundColor: textColor, .paragraphStyle: paragraph,
        ])
        let maxTextWidth = 530.0
        let storage = NSTextStorage(attributedString: attributed)
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: maxTextWidth, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        layout.ensureLayout(for: container)
        let used = layout.usedRect(for: container)

        let padX = 14.0, padY = 11.0
        let tipSize = NSSize(width: ceil(used.width) + 2 * padX, height: ceil(used.height) + 2 * padY)
        let margin = 16.0
        let tipX = min(max(hoverPoint.x - tipSize.width + 64, margin), baseSize.width - tipSize.width - margin)
        let tipY = max(margin + 30, hoverPoint.y - 44 - tipSize.height)
        let tipRect = NSRect(origin: NSPoint(x: tipX, y: tipY), size: tipSize)

        return .draw(baseSize) {
            NSImage(cgImage: base, size: baseSize).draw(in: NSRect(origin: .zero, size: baseSize))
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(dark ? 0.55 : 0.22)
            shadow.shadowBlurRadius = 14
            shadow.shadowOffset = NSSize(width: 0, height: -4)
            shadow.set()
            let card = NSBezierPath(roundedRect: tipRect, xRadius: 8, yRadius: 8)
            (dark ? NSColor(srgbRed: 0.16, green: 0.16, blue: 0.17, alpha: 0.98) : NSColor(srgbRed: 0.98, green: 0.98, blue: 0.99, alpha: 0.98)).setFill()
            card.fill()
            NSGraphicsContext.restoreGraphicsState()

            let border = NSBezierPath(roundedRect: tipRect.insetBy(dx: 0.25, dy: 0.25), xRadius: 7.75, yRadius: 7.75)
            border.lineWidth = 0.5
            (dark ? NSColor(white: 0.36, alpha: 1) : NSColor(white: 0.78, alpha: 1)).setStroke()
            border.stroke()

            let cg = NSGraphicsContext.current!.cgContext
            cg.saveGState()
            cg.translateBy(x: tipRect.minX + padX, y: tipRect.maxY - padY)
            cg.scaleBy(x: 1, y: -1)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
            let glyphs = layout.glyphRange(for: container)
            layout.drawGlyphs(forGlyphRange: glyphs, at: .zero)
            NSGraphicsContext.restoreGraphicsState()
            cg.restoreGState()
        }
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
        if kind == .quick {
            let view = window.contentView!
            view.layoutSubtreeIfNeeded()
            let drawn = NSBitmapImageRep.canvas(view.bounds.size)
            view.cacheDisplay(in: view.bounds, to: drawn)
            return drawn.cgImage!
        }
        return Self.captureWindow(window, pointer: pointer)
    }

    /// Renders the window with the real cross-notepad search popover anchored beneath the search button.
    func imageWithSearchPopover(query: String) -> CGImage {
        let base = image()
        let baseSize = NSSize(width: base.width / 2, height: base.height / 2)
        let theme = workspace.preferences.colorTheme
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua

        let rootView = NoteSearchPopover(workspace: workspace, theme: theme, initialQuery: query)
            .environment(\.controlActiveState, .key)
            .background(Color(nsColor: theme == .standard ? .windowBackgroundColor : theme.palette.windowBackground))
            .clipShape(.rect(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color(nsColor: dark ? NSColor(white: 0.42, alpha: 0.9) : NSColor(white: 0.72, alpha: 0.9)), lineWidth: 0.5)
            }
        let host = NSHostingController(rootView: rootView)
        let popWindow = FrontWindow(
            contentRect: NSRect(x: 0, y: 0, width: 416, height: 360),
            styleMask: [.borderless], backing: .buffered, defer: false
        )
        popWindow.isReleasedWhenClosed = false
        popWindow.isOpaque = false
        popWindow.backgroundColor = .clear
        popWindow.colorSpace = .sRGB
        popWindow.contentViewController = host
        popWindow.layoutIfNeeded()
        RunLoop.main.run(until: .now.addingTimeInterval(0.15))
        host.view.layoutSubtreeIfNeeded()
        let measured = host.view.fittingSize
        let popSize = NSSize(width: ceil(max(416, measured.width)), height: ceil(max(132, measured.height)))
        popWindow.setContentSize(popSize)
        popWindow.layoutIfNeeded()
        RunLoop.main.run(until: .now.addingTimeInterval(0.15))
        host.view.layoutSubtreeIfNeeded()
        let popRep = NSBitmapImageRep.canvas(popSize)
        host.view.cacheDisplay(in: host.view.bounds, to: popRep)
        let popImage = popRep.cgImage!

        let searchButton = Self.findButton(in: window.contentView!.superview!) {
            $0.accessibilityLabel() == "Search All Notepads" || ($0.toolTip?.contains("Search All Notepads") == true)
        }
        let anchorRect = searchButton.map { $0.convert($0.bounds, to: nil) }
            ?? NSRect(x: baseSize.width - 120, y: baseSize.height - 44, width: 28, height: 28)
        let margin = 16.0
        let popX = min(max(anchorRect.midX - popSize.width / 2, margin), baseSize.width - popSize.width - margin)
        let popY = max(margin, anchorRect.minY - popSize.height - 8)

        return .draw(baseSize) {
            NSImage(cgImage: base, size: baseSize).draw(in: NSRect(origin: .zero, size: baseSize))
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(dark ? 0.5 : 0.24)
            shadow.shadowBlurRadius = 16
            shadow.shadowOffset = NSSize(width: 0, height: -5)
            shadow.set()
            NSImage(cgImage: popImage, size: popSize).draw(in: NSRect(origin: NSPoint(x: popX, y: popY), size: popSize))
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    /// Renders the window with the real update popover anchored beneath the toolbar update indicator.
    func imageWithUpdatePopover() -> CGImage {
        wait(0.2)
        let base = image()
        let baseSize = NSSize(width: base.width / 2, height: base.height / 2)
        let theme = workspace.preferences.colorTheme
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua

        let rootView = UpdatePopoverView(updates: workspace.updates, theme: theme, dismiss: {})
            .environment(\.controlActiveState, .key)
            .background(Color(nsColor: theme == .standard ? .windowBackgroundColor : theme.palette.windowBackground))
            .clipShape(.rect(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color(nsColor: dark ? NSColor(white: 0.42, alpha: 0.9) : NSColor(white: 0.72, alpha: 0.9)), lineWidth: 0.5)
            }
        let host = NSHostingController(rootView: rootView)
        let popWindow = FrontWindow(
            contentRect: NSRect(x: 0, y: 0, width: 326, height: 180),
            styleMask: [.borderless], backing: .buffered, defer: false
        )
        popWindow.isReleasedWhenClosed = false
        popWindow.isOpaque = false
        popWindow.backgroundColor = .clear
        popWindow.colorSpace = .sRGB
        popWindow.contentViewController = host
        popWindow.layoutIfNeeded()
        RunLoop.main.run(until: .now.addingTimeInterval(0.15))
        host.view.layoutSubtreeIfNeeded()
        let measured = host.view.fittingSize
        let popSize = NSSize(width: ceil(max(326, measured.width)), height: ceil(max(100, measured.height)))
        popWindow.setContentSize(popSize)
        popWindow.layoutIfNeeded()
        RunLoop.main.run(until: .now.addingTimeInterval(0.15))
        host.view.layoutSubtreeIfNeeded()
        let popRep = NSBitmapImageRep.canvas(popSize)
        host.view.cacheDisplay(in: host.view.bounds, to: popRep)
        let popImage = popRep.cgImage!

        let updateButton = Self.findButton(in: window.contentView!.superview!) {
            ($0.accessibilityLabel()?.contains("is available") == true) || ($0.toolTip?.contains("is available") == true)
        }
        let anchorRect = updateButton.map { $0.convert($0.bounds, to: nil) }
            ?? NSRect(x: baseSize.width - 80, y: baseSize.height - 44, width: 28, height: 28)
        let margin = 16.0
        let popX = min(max(anchorRect.midX - popSize.width / 2, margin), baseSize.width - popSize.width - margin)
        let popY = max(margin, anchorRect.minY - popSize.height - 8)

        return .draw(baseSize) {
            NSImage(cgImage: base, size: baseSize).draw(in: NSRect(origin: .zero, size: baseSize))
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(dark ? 0.5 : 0.24)
            shadow.shadowBlurRadius = 16
            shadow.shadowOffset = NSSize(width: 0, height: -5)
            shadow.set()
            NSImage(cgImage: popImage, size: popSize).draw(in: NSRect(origin: NSPoint(x: popX, y: popY), size: popSize))
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    /// Renders the window with the real Rates and Prices popover anchored above the footer clock button.
    func imageWithMarketStatusPopover() -> CGImage {
        wait(0.2)
        let base = image()
        let baseSize = NSSize(width: base.width / 2, height: base.height / 2)
        let theme = workspace.preferences.colorTheme
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua

        let rootView = MarketStatusDetails(workspace: workspace, surface: .workspace)
            .environment(\.controlActiveState, .key)
            .background(Color(nsColor: theme == .standard ? .windowBackgroundColor : theme.palette.windowBackground))
            .clipShape(.rect(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color(nsColor: dark ? NSColor(white: 0.42, alpha: 0.9) : NSColor(white: 0.72, alpha: 0.9)), lineWidth: 0.5)
            }
        let host = NSHostingController(rootView: rootView)
        let popWindow = FrontWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 420),
            styleMask: [.borderless], backing: .buffered, defer: false
        )
        popWindow.isReleasedWhenClosed = false
        popWindow.isOpaque = false
        popWindow.backgroundColor = .clear
        popWindow.colorSpace = .sRGB
        popWindow.contentViewController = host
        popWindow.layoutIfNeeded()
        RunLoop.main.run(until: .now.addingTimeInterval(0.15))
        host.view.layoutSubtreeIfNeeded()
        let measured = host.view.fittingSize
        let popSize = NSSize(width: ceil(max(380, measured.width)), height: ceil(max(120, measured.height)))
        popWindow.setContentSize(popSize)
        popWindow.layoutIfNeeded()
        RunLoop.main.run(until: .now.addingTimeInterval(0.15))
        host.view.layoutSubtreeIfNeeded()
        let popRep = NSBitmapImageRep.canvas(popSize)
        host.view.cacheDisplay(in: host.view.bounds, to: popRep)
        let popImage = popRep.cgImage!

        let statusButton = Self.findButton(in: window.contentView!.superview!) {
            $0.accessibilityLabel() == MarketStatusSummary.label
        }
        let anchorRect = statusButton.map { $0.convert($0.bounds, to: nil) }
            ?? NSRect(x: baseSize.width - 38, y: 12, width: 20, height: 18)
        let margin = 16.0
        let popX = min(max(anchorRect.maxX - popSize.width, margin), baseSize.width - popSize.width - margin)
        let popY = min(anchorRect.maxY + 10, baseSize.height - popSize.height - margin)

        return .draw(baseSize) {
            NSImage(cgImage: base, size: baseSize).draw(in: NSRect(origin: .zero, size: baseSize))
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(dark ? 0.5 : 0.24)
            shadow.shadowBlurRadius = 16
            shadow.shadowOffset = NSSize(width: 0, height: -5)
            shadow.set()
            NSImage(cgImage: popImage, size: popSize).draw(in: NSRect(origin: NSPoint(x: popX, y: popY), size: popSize))
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    /// Triggers an immediate manual update check against the configured release source and waits for it to settle.
    func checkForUpdates() {
        Task { await workspace.updates.checkManually() }
        wait(0.25)
    }

    /// Renders a real Copy as Image / Export as PNG card via `NoteImageExporter` and `NoteImageRenderer`.
    static func exportedImagePNG(
        title: String,
        text: String,
        dark: Bool = false,
        theme: ColorTheme = .standard,
        fontSize: Int = 15,
        locale: Locale = Locale(identifier: "en_US"),
        transferAccount: TransferAccount? = nil
    ) -> Data {
        let root = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TALLY_MEDIA_WORK"]!).appending(path: UUID().uuidString)
        let workspace = TallyWorkspace(root: root, defaults: MemoryDefaults(), showsMenuBarItem: false)
        workspace.preferences.colorTheme = theme
        workspace.preferences.fontSize = fontSize
        workspace.becameActive()
        RunLoop.main.run(until: .now.addingTimeInterval(0.3))
        guard let services = workspace.services else { fatalError("Services not ready for image export") }
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
        NSApp.appearance = appearance
        let snapshot = NoteExportSnapshot(noteID: UUID(), title: title, text: text, locale: locale)
        do {
            let document = try NoteImageExporter.prepare(
                snapshot: snapshot, selection: nil, services: services, transferAccount: transferAccount
            )
            let rendered = try NoteImageRenderer.render(
                document,
                font: workspace.preferences.font,
                theme: theme,
                appearance: appearance
            )
            return try NoteImageRenderer.encodePNG(rendered)
        } catch {
            fatalError("Failed to render exported image: \(error)")
        }
    }

    /// Creates an offline `AppUpdateController` returning a fixed version and marked eligible for in-place updates.
    static func makeStaticUpdateController(
        currentVersion: String,
        latestVersion: String,
        checkDate: Date
    ) -> (TallyPreferences, @escaping @MainActor () -> Bool) -> AppUpdateController {
        let current = AppVersion(currentVersion)!
        let latest = AppVersion(latestVersion)!
        let release = AppUpdateRelease(
            version: latest,
            tagName: "v\(latest.string)",
            releasePageURL: URL(string: "https://github.com/minhtu2501/tally/releases/tag/v\(latest.string)")!,
            dmgURL: URL(string: "https://github.com/minhtu2501/tally/releases/download/v\(latest.string)/Tally-\(latest.string).dmg")!,
            checksumURL: URL(string: "https://github.com/minhtu2501/tally/releases/download/v\(latest.string)/Tally-\(latest.string).dmg.sha256")!,
            dmgFileName: "Tally-\(latest.string).dmg",
            checksumFileName: "Tally-\(latest.string).dmg.sha256"
        )
        var environment = UpdateInstallEnvironment.live
        environment.currentVersion = { current }
        environment.checkEligibility = { _ in .eligible }
        let installer = AppUpdateInstaller(environment: environment)
        let source = StaticUpdateReleaseSource(release: release)
        return { preferences, prepareForRelaunch in
            AppUpdateController(
                preferences: preferences,
                currentVersion: current,
                releaseSource: source,
                installer: installer,
                now: { checkDate },
                prepareForRelaunch: prepareForRelaunch,
                terminate: {},
                openURL: { _ in }
            )
        }
    }

    /// Renders the real Settings window on the given tab at its natural compact size.
    static func settingsImage(
        tab: TallySettings.Tab,
        dark: Bool = false,
        theme: ColorTheme = .standard,
        makeUpdateController: ((TallyPreferences, @escaping @MainActor () -> Bool) -> AppUpdateController)? = nil,
        configure: (TallyWorkspace) -> Void = { _ in }
    ) -> CGImage {
        let root = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TALLY_MEDIA_WORK"]!).appending(path: UUID().uuidString)
        let workspace = TallyWorkspace(
            root: root, defaults: MemoryDefaults(), showsMenuBarItem: false,
            makeUpdateController: makeUpdateController
        )
        workspace.preferences.colorTheme = theme
        configure(workspace)
        RunLoop.main.run(until: .now.addingTimeInterval(0.2))

        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let window = FrontWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 500),
            styleMask: [.titled, .closable], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.colorSpace = .sRGB
        window.title = TallySettings.windowTitle
        let host = NSHostingController(rootView: TallySettings(workspace: workspace, initialTab: tab).environment(\.controlActiveState, .key))
        host.sceneBridgingOptions = [.toolbars, .title]
        window.contentViewController = host
        window.layoutIfNeeded()
        RunLoop.main.run(until: .now.addingTimeInterval(0.1))
        host.view.layoutSubtreeIfNeeded()
        window.setContentSize(host.view.fittingSize)
        window.layoutIfNeeded()
        RunLoop.main.run(until: .now.addingTimeInterval(0.1))
        host.view.layoutSubtreeIfNeeded()
        return captureWindow(window)
    }

    private static func captureWindow(_ window: NSWindow, pointer: Pointer? = nil) -> CGImage {
        let view = window.contentView!.superview!
        view.layoutSubtreeIfNeeded()
        let size = view.bounds.size
        let drawn = NSBitmapImageRep.canvas(size)
        view.cacheDisplay(in: view.bounds, to: drawn)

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

    private static func findButton(in view: NSView, matching predicate: (NSButton) -> Bool) -> NSButton? {
        if let button = view as? NSButton, predicate(button) { return button }
        for child in view.subviews { if let match = findButton(in: child, matching: predicate) { return match } }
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
    // AppKit asks these when it draws title bar buttons, switches, and toolbar items.
    @objc(_hasActiveAppearance) func hasActiveAppearance() -> Bool { true }
    @objc(_hasActiveControls) func hasActiveControls() -> Bool { true }
    @objc(_hasActiveAppearanceIgnoringKeyFocus) func hasActiveAppearanceIgnoringKeyFocus() -> Bool { true }
    @objc(_hasKeyAppearance) func hasActiveKeyAppearance() -> Bool { true }
    @objc(hasKeyAppearance) func publicHasKeyAppearance() -> Bool { true }
    @objc(hasKeyAppearanceIncludingSheets:) func publicHasKeyAppearanceIncludingSheets(_ sheets: Bool) -> Bool { true }
    @objc(_hasMainAppearance) func hasActiveMainAppearance() -> Bool { true }
}

private struct StaticUpdateReleaseSource: UpdateReleaseSource {
    let release: AppUpdateRelease
    func fetchLatestRelease() async throws -> AppUpdateRelease { release }
}

/// Settings that are never written to disk, so no preferences on this Mac are read or changed.
private final class MemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]

    init() { super.init(suiteName: nil)! }

    override func object(forKey key: String) -> Any? { values[key] }
    override func string(forKey key: String) -> String? { values[key] as? String }
    override func data(forKey key: String) -> Data? { values[key] as? Data }
    override func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func set(_ value: Int, forKey key: String) { values[key] = value }
    override func set(_ value: Double, forKey key: String) { values[key] = value }
    override func set(_ value: Bool, forKey key: String) { values[key] = value }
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
