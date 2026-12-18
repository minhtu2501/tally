import AppKit
import TallyEngine
import XCTest

@MainActor
final class ColorThemeTests: XCTestCase {
    private let custom = ColorTheme.allCases.filter { $0 != .standard }
    private let appearances: [NSAppearance.Name] = [.aqua, .darkAqua]

    // MARK: Preference

    func testDefaultPersistenceAndFallback() throws {
        let suite = "ColorThemeTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertEqual(TallyPreferences(defaults: defaults).colorTheme, .standard)
        for theme in ColorTheme.allCases {
            TallyPreferences(defaults: defaults).colorTheme = theme
            XCTAssertEqual(TallyPreferences(defaults: defaults).colorTheme, theme)
            XCTAssertEqual(TallyPreferences(defaults: defaults).appearance, .system, "Theme and appearance are independent")
        }
        defaults.set("neon", forKey: "colorTheme")
        XCTAssertEqual(TallyPreferences(defaults: defaults).colorTheme, .standard)
    }

    // MARK: Palettes

    func testThereAreFiveThemesAndTheDefaultUsesSystemColors() {
        XCTAssertEqual(ColorTheme.allCases.map(\.title), ["Default", "Ocean", "Forest", "Amber", "Violet"])
        let palette = ColorTheme.standard.palette
        XCTAssertEqual(palette.number, .systemBlue)
        XCTAssertEqual(palette.keyword, .systemPurple)
        XCTAssertEqual(palette.unit, .systemTeal)
        XCTAssertEqual(palette.error, .systemRed)
        XCTAssertEqual(palette.windowBackground, .windowBackgroundColor)
        XCTAssertNil(palette.result)
        XCTAssertNil(palette.accent)
        XCTAssertNil(palette.selection)
    }

    func testTagsUseTheThemesUnitColorAndDifferFromText() {
        let tag = EditorPresentation.Highlight(range: NSRange(location: 0, length: 3), kind: .tag)
        for palette in ColorTheme.allCases.map(\.palette) {
            XCTAssertEqual(tag.color(in: palette), palette.unit)
            for name in appearances { XCTAssertNotEqual(resolve(tag.color(in: palette), name), resolve(palette.text, name)) }
        }
    }

    func testEveryThemeHasALightAndADarkVariant() {
        for theme in ColorTheme.allCases {
            let palette = theme.palette
            for background in [palette.editorBackground, palette.resultsBackground, palette.windowBackground] {
                XCTAssertGreaterThan(luminance(resolve(background, .aqua)), 0.7, theme.title)
                XCTAssertLessThan(luminance(resolve(background, .darkAqua)), 0.05, theme.title)
            }
            XCTAssertLessThan(luminance(resolve(palette.text, .aqua)), 0.1, theme.title)
            XCTAssertGreaterThan(luminance(resolve(palette.text, .darkAqua)), 0.6, theme.title)
        }
        for theme in custom {
            let palette = theme.palette
            for color in colors(of: palette) {
                XCTAssertNotEqual(resolve(color, .aqua), resolve(color, .darkAqua), theme.title)
            }
        }
    }

    func testContrast() throws {
        for theme in ColorTheme.allCases {
            let palette = theme.palette
            for name in appearances {
                let label = "\(theme.title) \(name.rawValue)"
                for surface in [palette.editorBackground, palette.resultsBackground, palette.windowBackground] {
                    XCTAssertGreaterThanOrEqual(contrast(palette.text, surface, name), 4.5, "\(label) text")
                    XCTAssertGreaterThanOrEqual(contrast(palette.emphasis, surface, name), 4.5, "\(label) emphasis")
                    XCTAssertGreaterThanOrEqual(contrast(palette.dimmed, surface, name), 3, "\(label) dimmed")
                }
                // The default theme keeps macOS's own syntax and result colors unchanged.
                guard theme != .standard else { continue }
                let result = try XCTUnwrap(palette.result), accent = try XCTUnwrap(palette.accent)
                for (role, color) in [
                    ("number", palette.number), ("keyword", palette.keyword), ("unit", palette.unit),
                    ("error", palette.error), ("result", result),
                ] {
                    XCTAssertGreaterThanOrEqual(contrast(color, palette.editorBackground, name), 4.5, "\(label) \(role)")
                }
                XCTAssertGreaterThanOrEqual(contrast(palette.text, try XCTUnwrap(palette.selection), name), 4.5, "\(label) selected")
                XCTAssertGreaterThanOrEqual(contrast(.white, accent, name), 4.5, "\(label) white on accent")
                XCTAssertGreaterThanOrEqual(contrast(accent, palette.windowBackground, name), 3, "\(label) accent")
            }
        }
    }

    func testErrorsStandOutFromResultsAndText() throws {
        for theme in custom {
            let palette = theme.palette
            for name in appearances {
                let error = resolve(palette.error, name)
                for other in [try XCTUnwrap(palette.result), palette.text, palette.dimmed, palette.number, palette.keyword, palette.unit] {
                    let color = resolve(other, name)
                    let distance = zip(error, color).map { pow($0 - $1, 2) }.reduce(0, +).squareRoot()
                    XCTAssertGreaterThan(distance, 0.2, "\(theme.title) \(name.rawValue)")
                }
            }
        }
    }

    // MARK: Switching

    func testSwitchingKeepsScrollSelectionUndoAndResults() throws {
        let document = (0..<1_000).map { $0 % 10 == 0 ? "A sentence about nothing in particular" : "\($0) + 1" }.joined(separator: "\n")
        let view = TallyEditorView()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 400), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.setFont(.monospacedSystemFont(ofSize: 15, weight: .regular))
        view.replaceDocument(with: document)
        let locale = Locale(identifier: "en_US")
        let results = try TallyEvaluator(parser: TallyParser(locale: locale)).evaluate(document, context: EvaluationContext(
            units: TallyUnits(), exchangeRates: NoRates(), dates: CalendarDateEvaluator(),
            clock: SystemEvaluationClock(), timeZones: SystemTimeZoneProvider()
        ))
        view.show(try EditorPresentation(results: results, formatter: TallyFormatter(precision: 6), locale: locale))
        view.layoutSubtreeIfNeeded()

        let text = view.textView
        let layout = try XCTUnwrap(text.layoutManager), storage = try XCTUnwrap(text.textStorage)
        let scroll = try XCTUnwrap(text.enclosingScrollView)
        window.makeFirstResponder(text)
        text.insertText("9", replacementRange: NSRange(location: storage.length, length: 0))
        let typed = text.string
        let canUndo = try XCTUnwrap(text.undoManager).canUndo
        layout.ensureLayout(for: try XCTUnwrap(text.textContainer))
        text.sizeToFit()
        XCTAssertGreaterThan(text.frame.height, 10_000)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 5_000))
        view.layoutSubtreeIfNeeded()
        text.setSelectedRange(NSRange(location: 60, length: 20))
        let number = (document as NSString).range(of: "1 + 1").location
        let systemSelection = text.selectedTextAttributes[.backgroundColor] as? NSColor

        // AppKit settles the new scroll position on the next run loop pass.
        var earlier = CGFloat.nan
        waitUntil("the scroll position") {
            defer { earlier = scroll.contentView.bounds.minY }
            return earlier == scroll.contentView.bounds.minY
        }
        view.layoutSubtreeIfNeeded()
        let position = scroll.contentView.bounds.minY
        XCTAssertGreaterThan(position, 4_000)

        for theme in custom + [.standard] {
            view.setTheme(theme)
            view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: .now.addingTimeInterval(0.02))
            XCTAssertEqual(scroll.contentView.bounds.minY, position)
            XCTAssertEqual(text.selectedRange(), NSRange(location: 60, length: 20))
            XCTAssertEqual(text.undoManager?.canUndo, canUndo)
            XCTAssertEqual(text.string, typed)
            XCTAssertTrue(window.firstResponder === text)
            let color = layout.temporaryAttribute(.foregroundColor, atCharacterIndex: number, effectiveRange: nil) as? NSColor
            XCTAssertEqual(color, theme.palette.number)
            XCTAssertEqual(storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor, theme.palette.text)
            XCTAssertEqual(text.backgroundColor, theme.palette.editorBackground)
            XCTAssertEqual(text.selectedTextAttributes[.backgroundColor] as? NSColor, theme.palette.selection ?? systemSelection)
            let buttons = view.subviews.flatMap(\.subviews).compactMap { $0 as? NSButton }
            XCTAssertFalse(buttons.isEmpty)
            XCTAssertTrue(buttons.allSatisfy { $0.contentTintColor == theme.palette.result })
        }
        if canUndo {
            text.undoManager?.undo()
            XCTAssertEqual(text.string, document)
        }
    }

    // MARK: Color math (WCAG 2)

    private func colors(of palette: ThemePalette) -> [NSColor] {
        [palette.editorBackground, palette.resultsBackground, palette.windowBackground, palette.text, palette.emphasis,
         palette.dimmed, palette.number, palette.keyword, palette.unit, palette.error, palette.divider]
            + [palette.result, palette.selection, palette.insertionPoint, palette.accent].compactMap { $0 }
    }

    /// sRGB components plus alpha.
    private func resolve(_ color: NSColor, _ name: NSAppearance.Name) -> [Double] {
        var components: [Double] = []
        NSAppearance(named: name)!.performAsCurrentDrawingAppearance {
            let rgb = color.usingColorSpace(.sRGB)!
            components = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent, rgb.alphaComponent].map(Double.init)
        }
        return components
    }

    private func luminance(_ rgb: [Double]) -> Double {
        let linear = rgb.prefix(3).map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    private func contrast(_ color: NSColor, _ background: NSColor, _ name: NSAppearance.Name) -> Double {
        let back = resolve(background, name), front = resolve(color, name)
        let blended = (0..<3).map { front[$0] * front[3] + back[$0] * (1 - front[3]) }
        let a = luminance(blended), b = luminance(back)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    private struct NoRates: ExchangeRateProviding {
        func rate(from: String, to: String) -> ExchangeRate? { nil }
    }
}
