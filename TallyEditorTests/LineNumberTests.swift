import AppKit
import TallyEngine
import XCTest

/// The numbers left of the text must name the same lines as `lineN`.
@MainActor
final class LineNumberTests: XCTestCase {
    private let sentence = String(repeating: "A long sentence that wraps onto several rows. ", count: 5)

    // MARK: Agreement with the engine

    func testLineStartsMatchTheEnginesLines() {
        let pieces = ["", "1 + 1", "\n", "\r\n", "\r", "\n\r", "\u{0B}", "\u{0C}", "\u{85}", "\u{2028}", "\u{2029}", "# Nửa", "// ghi chú", "👩‍👩‍👧", "e\u{301}"]
        var seed: UInt64 = 7
        for _ in 0..<2_000 {
            var text = ""
            for _ in 0..<8 {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                text += pieces[Int(seed >> 33) % pieces.count]
            }
            let starts = LineReference.lineStarts(in: text as NSString)
            XCTAssertEqual(starts, SourceLine.split(text).map(\.utf16Offset), text.debugDescription)
            for (index, start) in starts.enumerated() {
                XCTAssertEqual(LineReference.lineNumber(at: start, in: text as NSString), index + 1, text.debugDescription)
            }
        }
    }

    func testEveryKindOfLineHasTheNumberItsReferenceUses() throws {
        let note = "# Trip\n\n// comment\n100\nJust a sentence\n\n200\n"
        let fixture = Fixture(note)
        try fixture.check()
        XCTAssertEqual(fixture.numbers, Array(1...8))

        for value in ["100", "200"] {
            let number = try XCTUnwrap(fixture.number(besideLineAt: (note as NSString).range(of: value).location))
            let results = try TallyEvaluator(parser: TallyParser()).evaluate(note + "line\(number)", context: Self.context)
            guard case let .value(.number(amount)) = results.last?.kind else { return XCTFail("line\(number) has no value") }
            XCTAssertEqual("\(amount)", value)
        }
    }

    func testClickingAResultInsertsTheNumberBesideIt() throws {
        let app = try SharedNote("# Trip\n\n100\n" + sentence + "\n250\n")
        for surface in [app.main, app.quick] {
            let view = surface.settled().view
            let gutter = try XCTUnwrap(view.subviews.compactMap { $0 as? LineNumberGutter }.first)
            let button = try XCTUnwrap(surface.buttons.first { $0.title == "250" })
            // The number in the same row as the result.
            let frame = gutter.convert(button.bounds, from: button)
            let row = try XCTUnwrap(gutter.rows.first { frame.minY < $0.baseline && $0.baseline <= frame.maxY })
            XCTAssertEqual(row.number, 5)
            surface.caret(at: app.length)
            surface.click("250")
            XCTAssertTrue(app.text.hasSuffix("\nline5"), app.text)
            app.undo()
            surface.settled()
        }
    }

    // MARK: Rows

    func testWrappedLinesGetOneNumberAtTheirFirstRow() throws {
        let fixture = Fixture("1\n\(sentence)\n\n\(sentence)\n5", width: 620)
        try fixture.check()
        XCTAssertEqual(fixture.numbers, [1, 2, 3, 4, 5])
        let baselines = fixture.gutter.rows.map(\.baseline)
        XCTAssertGreaterThan(baselines[2] - baselines[1], 2.5 * (baselines[1] - baselines[0]), "Line 2 should wrap")
    }

    func testEveryNumberSitsOnItsRowsBaseline() throws {
        for size in [11, 15, 32] as [CGFloat] {
            let fixture = Fixture("1\n\n3\n\t4\n\r\nnửa\u{2028}\u{2029}9\n")
            fixture.window.setContentSize(NSSize(width: 700, height: 700))
            fixture.view.setFont(.monospacedSystemFont(ofSize: size, weight: .regular))
            try fixture.check()
            let baselines = fixture.gutter.rows.map(\.baseline)
            XCTAssertEqual(baselines.count, 9)
            let spacing = zip(baselines.dropFirst(), baselines).map { $0 - $1 }
            for step in spacing { XCTAssertEqual(step, spacing[0], accuracy: 0.01, "\(size) pt: \(spacing)") }
            // The first character typed on a blank line leaves its number in place.
            let rows = fixture.gutter.rows
            fixture.caret(at: 2)
            fixture.type("2")
            XCTAssertEqual(fixture.gutter.rows, rows)
        }
    }

    func testEmptyNoteAndEmptyLastLine() throws {
        let fixture = Fixture("")
        try fixture.check()
        XCTAssertEqual(fixture.numbers, [1])
        XCTAssertEqual(fixture.gutter.caretLine, 1)
        let empty = fixture.gutter.rows
        fixture.type("7")
        XCTAssertEqual(fixture.gutter.rows, empty, "The number must not move when the line gets its first character")
        fixture.text.insertNewline(nil)
        try fixture.check()
        let before = fixture.gutter.rows
        XCTAssertEqual(before.map(\.number), [1, 2])
        XCTAssertEqual(fixture.gutter.caretLine, 2)
        fixture.type("7")
        XCTAssertEqual(fixture.gutter.rows, before)
    }

    // MARK: Edits

    func testNumbersFollowEveryKindOfEdit() throws {
        let fixture = Fixture("1\n2\n3\n4")
        let text = fixture.text
        func expect(_ count: Int, caret: Int, line: UInt = #line) throws {
            try fixture.check(line: line)
            XCTAssertEqual(fixture.numbers, Array(1...count), line: line)
            XCTAssertEqual(fixture.gutter.caretLine, caret, line: line)
        }
        fixture.caret(at: 1)
        text.insertNewline(nil)
        try expect(5, caret: 2)
        fixture.type("a\nb\r\nc")
        try expect(7, caret: 4)
        text.deleteBackward(nil)
        text.deleteBackward(nil)
        try expect(6, caret: 3)
        text.undoManager?.undo()
        try fixture.check()
        text.undoManager?.redo()
        try fixture.check()
        fixture.view.replaceDocument(with: "x\n\(sentence)\n\ny\nz")
        try fixture.check()
        XCTAssertEqual(fixture.numbers, [1, 2, 3, 4, 5])

        // Moving the last line to the top.
        fixture.view.replaceDocument(with: "z\nx\n\(sentence)\n\ny")
        try fixture.check()
        text.selectAll(nil)
        text.deleteBackward(nil)
        try expect(1, caret: 1)
    }

    func testBothWindowsAndUndoKeepTheirNumbers() throws {
        let app = try SharedNote("100\nline1 * 2")
        app.main.caret(at: 0)
        app.main.textView.insertNewline(nil)
        for surface in [app.main, app.quick] {
            XCTAssertEqual(Self.numbers(surface.settled().view), [1, 2, 3])
        }
        app.undo()
        for surface in [app.main, app.quick] { XCTAssertEqual(Self.numbers(surface.settled().view), [1, 2]) }
        app.redo()
        for surface in [app.main, app.quick] { XCTAssertEqual(Self.numbers(surface.settled().view), [1, 2, 3]) }
    }

    func testComposingVietnameseKeepsTheCompositionAndTheNumbers() throws {
        let fixture = Fixture("1\n\n3")
        fixture.caret(at: 2)
        for step in ["a", "ă", "ăn"] {
            fixture.text.setMarkedText(step, selectedRange: NSRange(location: step.utf16.count, length: 0),
                                       replacementRange: NSRange(location: NSNotFound, length: 0))
            try fixture.check()
            XCTAssertTrue(fixture.text.hasMarkedText())
            XCTAssertEqual(fixture.numbers, [1, 2, 3])
            XCTAssertEqual(fixture.gutter.caretLine, 2)
        }
        fixture.text.insertText("ăn", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertEqual(fixture.text.string, "1\năn\n3")
    }

    // MARK: Scrolling, sizes and width

    func testScrollingResizingAndFontsKeepNumbersAligned() throws {
        let note = (1...400).map { $0 % 9 == 0 ? sentence : $0 % 5 == 0 ? "" : "\($0) + 1" }.joined(separator: "\n") + "\n"
        let fixture = Fixture(note)
        fixture.settle()
        let clip = fixture.scroll.contentView
        for y in [0, 7.5, 333, 2_000, 5_001, 100_000] as [CGFloat] {
            let target = clip.constrainBoundsRect(NSRect(origin: NSPoint(x: 0, y: y), size: clip.bounds.size))
            clip.scroll(to: target.origin)
            try fixture.check()
            XCTAssertLessThan(fixture.gutter.rows.count, 30, "Only visible lines are drawn")
        }
        XCTAssertEqual(fixture.numbers.last, 401)

        clip.scroll(to: NSPoint(x: 0, y: 2_000))
        for width in [480, 900, 700] as [CGFloat] {
            fixture.window.setContentSize(NSSize(width: width, height: 400))
            try fixture.check()
        }
        for width in [300, 120, nil] as [CGFloat?] {
            fixture.view.setResultsWidth(width)
            try fixture.check()
        }
        for size in [11, 32, 15] as [CGFloat] {
            fixture.view.setFont(.monospacedSystemFont(ofSize: size, weight: .regular))
            try fixture.check()
        }
    }

    func testTheTextMovesOnlyAtAThousandLines() throws {
        let fixture = Fixture("1")
        let start = fixture.scroll.frame.minX
        for count in [9, 10, 99, 100, 999] {
            fixture.view.replaceDocument(with: Array(repeating: "1", count: count).joined(separator: "\n"))
            fixture.layout()
            XCTAssertEqual(fixture.scroll.frame.minX, start, "\(count) lines")
        }
        fixture.caret(at: fixture.text.string.utf16.count)
        fixture.text.insertNewline(nil)
        try fixture.check()
        XCTAssertGreaterThan(fixture.scroll.frame.minX, start)
        fixture.text.deleteBackward(nil)
        try fixture.check()
        XCTAssertEqual(fixture.scroll.frame.minX, start)
    }

    func testReachingAThousandLinesKeepsTheSameTextAtTheTop() throws {
        let fixture = Fixture("")
        // Lines that just fit, so losing the width of one digit wraps them all.
        let digit = ("1" as NSString).size(withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)]).width
        fixture.view.setResultsWidth(200)
        let others = 700 - fixture.text.textContainer!.size.width
        fixture.window.setContentSize(NSSize(width: others + ceil(50 * digit), height: 400))
        fixture.layout()
        let full = String(repeating: "1", count: 50)
        fixture.view.replaceDocument(with: Array(repeating: full, count: 998).joined(separator: "\n") + "\n2")
        fixture.settle()
        fixture.scroll.contentView.scroll(to: NSPoint(x: 0, y: 9_000))
        fixture.layout()
        let before = fixture.gutter.rows, height = fixture.text.frame.height
        XCTAssertGreaterThan(try XCTUnwrap(before.first).number, 100)
        fixture.text.textStorage?.append(NSAttributedString(string: "\n", attributes: fixture.text.typingAttributes))
        try fixture.check()
        XCTAssertGreaterThan(fixture.text.frame.height, height + 5_000, "The lines should have rewrapped")
        XCTAssertEqual(fixture.gutter.rows.first?.number, before.first?.number)
        fixture.settle()
        try fixture.check()
        XCTAssertEqual(fixture.gutter.rows.first?.number, before.first?.number)
    }

    func testEveryFontSizeLeavesRoomForTheText() {
        for size in [11, 15, 32] as [CGFloat] {
            let font = NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
            let gutter = LineNumberGutter(), column = ResultsColumn(font: font)
            gutter.setEditorFont(font)
            let numbers = gutter.width(forLineCount: 12_345)
            XCTAssertGreaterThan(numbers, gutter.width(forLineCount: 1_234))
            for total in stride(from: 520, through: 1_400, by: 40) as StrideThrough<CGFloat> {
                let results = column.width(chosen: 5_000, total: total, lineNumbers: numbers)
                XCTAssertGreaterThanOrEqual(total - results - numbers, column.minimumInputWidth - 1)
            }
        }
    }

    // MARK: Outside the text

    func testNumbersAreNotTextAndPassInputOn() throws {
        let fixture = Fixture("100\n200\n300")
        XCTAssertFalse(fixture.gutter.isAccessibilityElement())
        XCTAssertFalse(fixture.gutter.acceptsFirstResponder)
        XCTAssertFalse(fixture.view.accessibilityChildren()?.contains { ($0 as AnyObject) === fixture.gutter } ?? false)
        XCTAssertEqual(fixture.text.string, "100\n200\n300")

        // Clicking a number puts the caret at the start of its line.
        fixture.caret(at: 0)
        let point = fixture.gutter.convert(NSPoint(x: 5, y: fixture.gutter.rows[1].baseline - 3), to: nil)
        XCTAssertTrue(fixture.view.hitTest(point) === fixture.gutter)
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: fixture.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            )!
        }
        NSApplication.shared.postEvent(event(.leftMouseUp), atStart: true)
        fixture.gutter.mouseDown(with: event(.leftMouseDown))
        XCTAssertEqual(fixture.text.selectedRange(), NSRange(location: 4, length: 0))
        fixture.layout()
        XCTAssertEqual(fixture.gutter.caretLine, 2)
    }

    private static func numbers(_ view: TallyEditorView) -> [Int] {
        view.subviews.compactMap { $0 as? LineNumberGutter }[0].rows.map(\.number)
    }

    fileprivate static let context = EvaluationContext(
        units: TallyUnits(), exchangeRates: NoRates(), dates: CalendarDateEvaluator(),
        clock: SystemEvaluationClock(), timeZones: SystemTimeZoneProvider()
    )

    private struct NoRates: ExchangeRateProviding {
        func rate(from: String, to: String) -> ExchangeRate? { nil }
    }
}

@MainActor
private final class Fixture {
    let view = TallyEditorView()
    let window: NSWindow

    init(_ document: String, width: CGFloat = 700) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 400), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.setFont(.monospacedSystemFont(ofSize: 15, weight: .regular))
        view.replaceDocument(with: document)
        layout()
    }

    var text: NSTextView { view.textView }
    var scroll: NSScrollView { text.enclosingScrollView! }
    var gutter: LineNumberGutter { view.subviews.compactMap { $0 as? LineNumberGutter }[0] }
    var numbers: [Int] { gutter.rows.map(\.number) }

    /// Finishes laying out the whole note, so its height and the scroll position are final.
    func settle() {
        text.layoutManager?.ensureLayout(for: text.textContainer!)
        text.sizeToFit()
        layout()
    }
    func layout() { view.layoutSubtreeIfNeeded() }
    func caret(at location: Int) { text.setSelectedRange(NSRange(location: location, length: 0)); layout() }
    func type(_ string: String) { text.insertText(string, replacementRange: text.selectedRange()); layout() }

    func number(besideLineAt offset: Int) -> Int? {
        let row = firstRow(at: offset)
        return gutter.rows.first { row.minY < $0.baseline && $0.baseline <= row.maxY }?.number
    }

    /// The first visual row of the line that starts at `offset`, as the gutter sees it.
    private func firstRow(at offset: Int) -> NSRect {
        let manager = text.layoutManager!, origin = text.textContainerOrigin
        let rect = offset == text.string.utf16.count ? manager.extraLineFragmentRect
            : manager.lineFragmentRect(forGlyphAt: manager.glyphIndexForCharacter(at: offset), effectiveRange: nil)
        return gutter.convert(rect.offsetBy(dx: origin.x, dy: origin.y), from: text)
    }

    /// Every line whose first row is on screen has its engine number inside that row, and nothing else is numbered.
    func check(file: StaticString = #filePath, line: UInt = #line) throws {
        layout()
        var expected: [Int] = []
        for source in SourceLine.split(text.string) {
            let row = firstRow(at: source.utf16Offset)
            guard row.maxY > gutter.bounds.minY + 0.01, row.minY < gutter.bounds.maxY - 0.01 else { continue }
            expected.append(source.number + 1)
            XCTAssertEqual(number(besideLineAt: source.utf16Offset), source.number + 1, file: file, line: line)
        }
        XCTAssertEqual(numbers, expected, file: file, line: line)
        XCTAssertEqual(gutter.frame.maxX, scroll.frame.minX, file: file, line: line)
        XCTAssertEqual(gutter.frame.height, scroll.frame.height, file: file, line: line)
    }
}
