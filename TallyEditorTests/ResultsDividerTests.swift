import AppKit
import TallyEngine
import XCTest

/// Dragging the divider between the input and the results column.
@MainActor
final class ResultsDividerTests: XCTestCase {
    private let font = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)

    // MARK: Width rules

    func testWidthIsClampedWithoutForgettingTheChoice() {
        for size in [11, 15, 32] as [CGFloat] {
            let column = ResultsColumn(font: .monospacedSystemFont(ofSize: size, weight: .regular))
            for total in stride(from: 480, through: 1_400, by: 20) as StrideThrough<CGFloat> {
                for chosen in [nil, 0, 50, 300, 5_000] as [CGFloat?] {
                    let width = column.width(chosen: chosen, total: total)
                    XCTAssertGreaterThanOrEqual(width, column.minimumWidth)
                    XCTAssertGreaterThanOrEqual(total - width, column.minimumInputWidth)
                }
            }
        }
        let column = ResultsColumn(font: font)
        XCTAssertEqual(column.width(chosen: 500, total: 1_000), 500)
        XCTAssertLessThan(column.width(chosen: 500, total: 520), 500)
        XCTAssertEqual(column.width(chosen: 500, total: 1_000), 500)
        // Too narrow for both minimums: share the space instead of hiding a side.
        let tiny = column.width(chosen: 500, total: 100)
        XCTAssertTrue((1..<100).contains(tiny))
        XCTAssertEqual(column.width(chosen: 500, total: 0), 0)
    }

    func testChosenWidthReturnsWhenTheWindowGrowsBack() throws {
        let fixture = try Fixture(document: "1 + 1", width: 900)
        fixture.view.setResultsWidth(500)
        XCTAssertEqual(fixture.gutter.frame.width, 500)
        fixture.resize(to: 480)
        XCTAssertLessThan(fixture.gutter.frame.width, 400)
        fixture.resize(to: 900)
        XCTAssertEqual(fixture.gutter.frame.width, 500)
    }

    // MARK: Preferences

    func testWidthsPersistSeparatelyAndReset() throws {
        let suite = "ResultsDividerTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let preferences = TallyPreferences(defaults: defaults)
        XCTAssertNil(preferences.resultsWidth)
        XCTAssertNil(preferences.quickResultsWidth)
        preferences.resultsWidth = 420
        XCTAssertNil(TallyPreferences(defaults: defaults).quickResultsWidth)
        preferences.quickResultsWidth = 150
        XCTAssertEqual(TallyPreferences(defaults: defaults).resultsWidth, 420)
        XCTAssertEqual(TallyPreferences(defaults: defaults).quickResultsWidth, 150)

        preferences.resultsWidth = nil
        XCTAssertNil(TallyPreferences(defaults: defaults).resultsWidth)
        XCTAssertEqual(TallyPreferences(defaults: defaults).quickResultsWidth, 150)
        defaults.set(-5.0, forKey: "resultsWidth")
        defaults.set("wide", forKey: "quickResultsWidth")
        XCTAssertNil(TallyPreferences(defaults: defaults).resultsWidth)
        XCTAssertNil(TallyPreferences(defaults: defaults).quickResultsWidth)
    }

    // MARK: Dragging

    func testDragResizesLiveAndKeepsFocusAndSelection() throws {
        let fixture = try Fixture(document: "1 + 1\n2 + 2", width: 900)
        let text = fixture.view.textView
        XCTAssertTrue(fixture.window.makeFirstResponder(text))
        text.setSelectedRange(NSRange(location: 2, length: 3))
        var reported: [(CGFloat?, Bool)] = []
        fixture.view.onResultsResize = { reported.append(($0, $1)) }
        let start = fixture.gutter.frame.width

        fixture.drag(by: -60, steps: 3)
        XCTAssertEqual(fixture.gutter.frame.width, start + 60)
        XCTAssertEqual(fixture.scroll.frame.maxX, fixture.gutter.frame.minX)
        XCTAssertEqual(reported.map(\.1), [false, false, false, true])
        XCTAssertEqual(reported.last?.0, start + 60)
        XCTAssertTrue(fixture.window.firstResponder === text)
        XCTAssertEqual(text.selectedRange(), NSRange(location: 2, length: 3))

        // A plain click changes nothing; a double-click restores the default.
        reported = []
        fixture.drag(by: 0, steps: 0)
        XCTAssertTrue(reported.isEmpty)
        fixture.divider.mouseDown(with: fixture.event(.leftMouseDown, x: 0, clicks: 2))
        XCTAssertEqual(fixture.gutter.frame.width, start)
        XCTAssertEqual(reported.count, 1)
        XCTAssertNil(try XCTUnwrap(reported.first).0)
    }

    func testDividerAndScrollerDoNotOverlap() throws {
        let fixture = try Fixture(document: Array(repeating: "1 + 1", count: 200).joined(separator: "\n"), width: 900)
        let split = fixture.gutter.frame.minX
        let y = fixture.view.bounds.midY
        func hit(_ x: CGFloat) -> NSView? {
            fixture.view.hitTest(fixture.view.convert(NSPoint(x: x, y: y), to: fixture.view.superview))
        }
        for x in [split, split + 3, split + 7] { XCTAssertTrue(hit(x) === fixture.divider) }
        for x in [split - 3, split - 8] { XCTAssertFalse(hit(x) === fixture.divider) }
        for button in fixture.buttons {
            XCTAssertFalse(button.convert(button.bounds, to: fixture.view).intersects(fixture.divider.frame))
        }
    }

    func testDividerIsAdjustableWithVoiceOver() throws {
        let fixture = try Fixture(document: "1 + 1", width: 900)
        let start = fixture.gutter.frame.width
        XCTAssertTrue(fixture.divider.isAccessibilityElement())
        XCTAssertEqual(fixture.divider.accessibilityRole(), .splitter)
        XCTAssertTrue(fixture.divider.accessibilityPerformIncrement())
        XCTAssertEqual(fixture.gutter.frame.width, start + 16)
        XCTAssertTrue(fixture.divider.accessibilityPerformDecrement())
        XCTAssertEqual(fixture.gutter.frame.width, start)
        fixture.divider.setAccessibilityValue(NSNumber(value: 10_000))
        XCTAssertEqual(fixture.gutter.frame.width, fixture.divider.widthRange().upperBound)
    }

    func testBothSidesAreNamedAndUseTheFullHeight() throws {
        let fixture = try Fixture(document: "1 + 1", width: 900)
        XCTAssertEqual(fixture.view.textView.accessibilityLabel(), "Calculations")
        XCTAssertEqual(fixture.gutter.accessibilityLabel(), "Results")
        XCTAssertEqual(fixture.divider.frame.height, fixture.view.bounds.height)
        XCTAssertGreaterThanOrEqual(fixture.view.textView.textContainerOrigin.y, 12)
    }

    // MARK: Results and scrolling

    func testResultsStayAlignedAndLongResultsCopyInFull() throws {
        let document = "1000000000 * 1234567 + 100000 + 200000 + 300000 + 400000\n2 + 3\n4 + 5"
        let fixture = try Fixture(document: document, width: 900)
        let full = fixture.presentation.results.map(\.text)
        for width in [120, 700, 80, 350] as [CGFloat] {
            fixture.view.setResultsWidth(width)
            let buttons = fixture.buttons.sorted { $0.frame.minY < $1.frame.minY }
            let ordered = fixture.gutter.isFlipped ? buttons : buttons.reversed()
            XCTAssertEqual(ordered.map(\.title), full)
            for (button, result) in zip(ordered, fixture.presentation.results) {
                let line = fixture.firstFragment(at: result.lineOffset)
                XCTAssertEqual(button.frame.minY, line.minY, accuracy: 0.5)
                XCTAssertEqual(button.frame.height, line.height, accuracy: 0.5)
                XCTAssertGreaterThanOrEqual(button.frame.minX, 0)
                XCTAssertLessThanOrEqual(button.frame.maxX, fixture.gutter.bounds.maxX)
                XCTAssertEqual(button.lineBreakMode, .byTruncatingTail)
            }
        }
    }

    func testDraggingAThousandLinesKeepsTheTopLineAndStaysFast() throws {
        let sentence = String(repeating: "A long sentence that wraps when the column narrows. ", count: 4)
        let document = (0..<1_000).map { $0 % 10 == 0 ? sentence : "\($0) + 1" }.joined(separator: "\n")
        let fixture = try Fixture(document: document, width: 900)
        fixture.scroll(toLineAt: (document as NSString).range(of: "\n605 + 1").location + 1)
        let original = fixture.scroll.contentView.bounds.minY
        XCTAssertGreaterThan(original, 0)
        let character = fixture.topCharacter()

        let start = ContinuousClock.now
        fixture.drag(by: -250, steps: 20)
        let elapsed = ContinuousClock.now - start
        print("Divider drag, 1,000 lines: \(elapsed / 20) per step")
        XCTAssertNotEqual(fixture.scroll.contentView.bounds.minY, original, "The text above should have rewrapped")
        XCTAssertEqual(fixture.topCharacter(), character)
        XCTAssertLessThan(elapsed / 20, .milliseconds(100))

        fixture.drag(by: 250, steps: 5)
        XCTAssertEqual(fixture.scroll.contentView.bounds.minY, original, accuracy: 1)
    }
}

@MainActor
private final class Fixture {
    let view = TallyEditorView()
    let window: NSWindow
    let presentation: EditorPresentation

    init(document: String, width: CGFloat) throws {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 400), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.setFont(.monospacedSystemFont(ofSize: 15, weight: .regular))
        view.replaceDocument(with: document)
        let locale = Locale(identifier: "en_US")
        let results = try TallyEvaluator(parser: TallyParser(locale: locale)).evaluate(document, context: EvaluationContext(
            units: TallyUnits(), exchangeRates: NoRates(), dates: CalendarDateEvaluator(),
            clock: SystemEvaluationClock(), timeZones: SystemTimeZoneProvider()
        ))
        presentation = try EditorPresentation(results: results, formatter: TallyFormatter(precision: 6), locale: locale)
        view.show(presentation)
        view.layoutSubtreeIfNeeded()
    }

    var scroll: NSScrollView { view.subviews.compactMap { $0 as? NSScrollView }[0] }
    var divider: ResultsDivider { view.subviews.compactMap { $0 as? ResultsDivider }[0] }
    var gutter: NSView { view.subviews.first { !($0 is NSScrollView) && !($0 is ResultsDivider) }! }
    var buttons: [NSButton] { gutter.subviews.compactMap { $0 as? NSButton } }

    func resize(to width: CGFloat) {
        window.setContentSize(NSSize(width: width, height: 400))
        view.layoutSubtreeIfNeeded()
    }

    func event(_ type: NSEvent.EventType, x: CGFloat, clicks: Int = 1) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: NSPoint(x: x, y: 100), modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1
        )!
    }

    func drag(by distance: CGFloat, steps: Int) {
        divider.mouseDown(with: event(.leftMouseDown, x: 500))
        for step in 0..<steps {
            divider.mouseDragged(with: event(.leftMouseDragged, x: 500 + distance * CGFloat(step + 1) / CGFloat(steps)))
        }
        divider.mouseUp(with: event(.leftMouseUp, x: 500 + distance))
    }

    func firstFragment(at character: Int) -> NSRect {
        let layout = view.textView.layoutManager!
        let origin = view.textView.textContainerOrigin
        let rect = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: character), effectiveRange: nil)
        return gutter.convert(rect.offsetBy(dx: origin.x, dy: origin.y), from: view.textView)
    }

    func scroll(toLineAt character: Int) {
        let layout = view.textView.layoutManager!
        // Without the text's full height, AppKit moves the scroll position again later.
        layout.ensureLayout(for: view.textView.textContainer!)
        view.textView.sizeToFit()
        let rect = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: character), effectiveRange: nil)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: rect.minY + view.textView.textContainerOrigin.y + 4))
        scroll.reflectScrolledClipView(scroll.contentView)
        view.layoutSubtreeIfNeeded()
    }

    func topCharacter() -> Int {
        let layout = view.textView.layoutManager!
        let y = scroll.contentView.bounds.minY - view.textView.textContainerOrigin.y
        return layout.characterIndexForGlyph(at: layout.glyphIndex(for: NSPoint(x: 0, y: y), in: view.textView.textContainer!))
    }

    private struct NoRates: ExchangeRateProviding {
        func rate(from: String, to: String) -> ExchangeRate? { nil }
    }
}
