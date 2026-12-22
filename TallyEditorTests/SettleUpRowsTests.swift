import AppKit
import TallyEngine
import XCTest

/// A settle-up result too wide for the results column goes on several rows in the editor, one under
/// another as in Copy as Image, and its line makes room for them.
@MainActor
final class SettleUpRowsTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let three = "Ăn tối 300K #an\nTaxi 120K #minh\nCafe 80K #an\nchia đều #an #minh #lan\neach = line4"
    private let five = """
    Vé xe 1tr2 vnd #an
    Khách sạn 2tr4 vnd #minh
    Ăn tối 850K vnd #lan
    Cafe 150K vnd #hoa
    split #an #minh #lan #hoa #tuan
    each = prev
    Taxi về 135K vnd #tuan
    """
    nonisolated(unsafe) static var snapshot: ExchangeRateSnapshot?

    override func setUp() async throws { try await Self.loadSnapshot() }

    static func loadSnapshot() async throws {
        guard snapshot == nil else { return }
        let cacheURL = FileManager.default.temporaryDirectory.appending(path: "SettleUpRowsTests-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: cacheURL) }
        let payload: [String: Any] = ["date": "2026-12-19", "usd": ["usd": 1, "eur": 0.92, "vnd": 25_000]]
        try JSONSerialization.data(withJSONObject: payload).write(to: cacheURL)
        let service = CurrencyRateService(cacheURL: cacheURL, transport: { _ in throw URLError(.notConnectedToInternet) })
        snapshot = await service.snapshot()
    }

    // MARK: One row or several

    func testAResultThatFitsStaysOnOneRow() throws {
        let editor = try RowsEditor(three)
        let button = try editor.button(onLine: 3)
        XCTAssertEqual(button.title, "lan→an 166.666,67 · minh→an 46.666,67")
        XCTAssertFalse(button.title.contains("\n"))
        // No room is made: the line is as tall as any other, and so is its result.
        let line = editor.fragments(line: 3)
        XCTAssertEqual(line.count, 1)
        XCTAssertEqual(line[0].height, editor.fragments(line: 0)[0].height, accuracy: 0.01)
        XCTAssertEqual(editor.fragments(line: 4)[0].minY, line[0].maxY, accuracy: 0.01)
        XCTAssertEqual(editor.inGutter(line[0]).minY, button.frame.minY, accuracy: 0.5)
        XCTAssertEqual(editor.inGutter(line[0]).height, button.frame.height, accuracy: 0.5)
    }

    func testAResultThatDoesNotFitTakesRowsAndItsLineMakesRoom() throws {
        for dark in [false, true] {
            for (width, size) in [(940, 15), (940, 13), (940, 20), (760, 15), (620, 15), (620, 12), (1_400, 24)] as [(CGFloat, CGFloat)] {
                let label = "\(Int(width)) pt wide, \(Int(size)) pt\(dark ? ", dark" : "")"
                let editor = try RowsEditor(five, width: width, size: size, dark: dark)
                try editor.checkRows(onLine: 4, transfers: 4, label)
                try editor.checkFollowingLinesAreLevel(label)
            }
        }
    }

    func testTheRowsFollowTheRuleCopyAsImageUses() throws {
        let editor = try RowsEditor(five)
        let button = try editor.button(onLine: 4)
        let result = try XCTUnwrap(editor.presentation.results.first { !$0.transfers.isEmpty })
        let width = try XCTUnwrap(button.cell as? NSButtonCell).titleRect(forBounds: button.bounds).width
        let line = NoteImageLine(number: 5, source: "", result: result.text, highlights: [], resultParts: result.transfers,
                                 resultIsTransfers: true)
        XCTAssertEqual(button.title.components(separatedBy: "\n"), NoteImageRenderer.resultRows(for: line, font: editor.font, width: width))
        XCTAssertEqual(result.text, "tuan→minh 920.000 ₫ · hoa→minh 560.000 ₫ · hoa→an 210.000 ₫ · lan→an 70.000 ₫")
    }

    func testOneTooLongTransferKeepsItsAmount() throws {
        let name = "extraordinarylongname" + String(repeating: "longname", count: 9)
        let editor = try RowsEditor("120 USD #an\nsplit #an #\(name)", locale: Locale(identifier: "en_US"))
        let button = try editor.button(onLine: 1)
        let rows = button.title.components(separatedBy: "\n")
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows[0].contains("…"), rows[0])
        XCTAssertTrue(rows[0].hasSuffix("→an 60 USD"), rows[0])
        try editor.checkRowsFit(button)
        // Copying, hovering and VoiceOver still have the whole names.
        XCTAssertEqual(button.accessibilityLabel(), "Result, \(name)→an 60 USD")
    }

    // MARK: Reflow

    func testRoomComesAndGoesWithTheWidthAndTheFont() throws {
        let editor = try RowsEditor(five)
        let normal = editor.fragments(line: 0)[0].height
        XCTAssertEqual(try editor.button(onLine: 4).title.components(separatedBy: "\n").count, 2)

        editor.window.setContentSize(NSSize(width: 620, height: 600))
        editor.view.layoutSubtreeIfNeeded()
        XCTAssertEqual(try editor.button(onLine: 4).title.components(separatedBy: "\n").count, 4)
        try editor.checkFollowingLinesAreLevel("narrow")

        // Dragging the divider far to the left gives the result one row again, and the room goes.
        editor.view.setResultsWidth(1_000)
        editor.view.layoutSubtreeIfNeeded()
        editor.window.setContentSize(NSSize(width: 1_600, height: 600))
        editor.view.layoutSubtreeIfNeeded()
        XCTAssertFalse(try editor.button(onLine: 4).title.contains("\n"))
        XCTAssertEqual(editor.fragments(line: 4).reduce(0) { $0 + $1.height }, normal * CGFloat(editor.fragments(line: 4).count), accuracy: 0.01)
        try editor.checkFollowingLinesAreLevel("wide")

        editor.view.setResultsWidth(nil)
        editor.window.setContentSize(NSSize(width: 940, height: 600))
        editor.view.setFont(.monospacedSystemFont(ofSize: 22, weight: .regular))
        editor.view.layoutSubtreeIfNeeded()
        try editor.checkRows(onLine: 4, transfers: 4, "22 pt")
        try editor.checkFollowingLinesAreLevel("22 pt")
    }

    func testRoomGoesWhenTheResultShrinks() throws {
        let editor = try RowsEditor(five)
        let last = editor.fragments(line: 6)[0].minY
        try editor.checkRows(onLine: 4, transfers: 4, "five people")
        editor.edit("split #an #minh #lan #hoa #tuan", to: "split #an #minh")
        XCTAssertFalse(try editor.button(onLine: 4).title.contains("\n"))
        XCTAssertEqual(editor.fragments(line: 4).count, 1)
        XCTAssertEqual(editor.fragments(line: 4)[0].height, editor.fragments(line: 0)[0].height, accuracy: 0.01)
        XCTAssertEqual(editor.fragments(line: 6)[0].minY, last - editor.fragments(line: 0)[0].height, accuracy: 0.01)
        try editor.checkFollowingLinesAreLevel("two people")

        editor.edit("split #an #minh", to: "split #an #minh #lan #hoa #tuan")
        try editor.checkRows(onLine: 4, transfers: 4, "five people again")
        XCTAssertEqual(editor.fragments(line: 6)[0].minY, last, accuracy: 0.01)
    }

    func testTheLastLineMakesRoomInsideTheNote() throws {
        let note = five.components(separatedBy: "\n").prefix(5).joined(separator: "\n")
        let editor = try RowsEditor(note, width: 620)
        try editor.checkRows(onLine: 4, transfers: 4, "last line")
        let button = try editor.button(onLine: 4)
        let bottom = editor.view.textView.convert(NSPoint(x: 0, y: editor.view.textView.bounds.maxY), to: editor.gutter).y
        XCTAssertLessThanOrEqual(button.frame.maxY, max(bottom, editor.gutter.bounds.maxY) + 0.5)
        XCTAssertGreaterThanOrEqual(editor.view.textView.frame.height,
                                    editor.fragments(line: 0)[0].minY + 8 * editor.fragments(line: 0)[0].height - 0.5)
    }

    func testRoomAboveTheVisibleTextDoesNotScrollIt() throws {
        let filler = (1...40).map { "\($0) + 1" }.joined(separator: "\n")
        let editor = try RowsEditor(five + "\n" + filler, height: 300)
        let clip = editor.view.textView.enclosingScrollView!.contentView
        let target = (editor.view.textView.string as NSString).range(of: "30 + 1").location
        editor.view.revealRange(NSRange(location: target, length: 0), showIndicator: false)
        func top() -> CGFloat { editor.view.textView.convert(editor.fragments(at: target)[0], to: clip).minY - clip.bounds.minY }
        let before = top()
        XCTAssertGreaterThan(clip.bounds.minY, 0)

        // Typing scrolls to the caret, so the change comes from elsewhere, as from the other window.
        let fewer = editor.view.textView.string.replacingOccurrences(of: "split #an #minh #lan #hoa #tuan", with: "split #an #minh")
        let target2 = (fewer as NSString).range(of: "30 + 1").location
        editor.view.replaceDocument(with: fewer)
        try editor.reevaluate()
        // The line above, out of sight, lost its room.
        XCTAssertEqual(editor.fragments(line: 4)[0].height, editor.fragments(line: 0)[0].height, accuracy: 0.01)
        XCTAssertEqual(editor.view.textView.convert(editor.fragments(at: target2)[0], to: clip).minY - clip.bounds.minY, before, accuracy: 0.5)
        editor.view.replaceDocument(with: five + "\n" + filler)
        try editor.reevaluate()
        XCTAssertGreaterThan(editor.fragments(line: 4)[0].height, editor.fragments(line: 0)[0].height)
        XCTAssertEqual(top(), before, accuracy: 0.5)
    }

    // MARK: Using the line and its result

    func testCaretSelectionAndClicksAroundARowsLine() throws {
        let editor = try RowsEditor(five)
        let text = editor.view.textView.string as NSString
        let settleUp = text.range(of: "split #an #minh #lan #hoa #tuan")
        // The caret at the end of the line is as tall as the text, not as the room below it.
        let caret = editor.view.textView.firstRect(forCharacterRange: NSRange(location: NSMaxRange(settleUp), length: 0), actualRange: nil)
        XCTAssertEqual(caret.height, editor.fragments(line: 0)[0].height, accuracy: 1)
        // Moving down from the line goes to the next line, not into the room.
        editor.view.textView.setSelectedRange(NSRange(location: NSMaxRange(settleUp), length: 0))
        editor.view.textView.moveDown(nil)
        XCTAssertEqual(LineReference.lineNumber(at: editor.view.textView.selectedRange().location, in: text), 6)
        editor.view.textView.moveUp(nil)
        XCTAssertEqual(LineReference.lineNumber(at: editor.view.textView.selectedRange().location, in: text), 5)

        // ⌘-click copies the whole result, a click inserts a reference to its line.
        let button = try editor.button(onLine: 4)
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("SettleUpRowsTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        editor.view.pasteboard = pasteboard
        editor.click(button, command: true)
        XCTAssertEqual(pasteboard.string(forType: .string), "tuan→minh 920.000 ₫ · hoa→minh 560.000 ₫ · hoa→an 210.000 ₫ · lan→an 70.000 ₫")
        XCTAssertTrue(try XCTUnwrap(button.toolTip).hasPrefix("Split evenly between 5 people"))
        XCTAssertTrue(try XCTUnwrap(button.toolTip).hasSuffix("⌘-click to copy \(pasteboard.string(forType: .string)!)"))
        editor.view.textView.setSelectedRange(NSRange(location: text.length, length: 0))
        editor.click(button)
        XCTAssertTrue(editor.view.textView.string.hasSuffix("Taxi về 135K vnd #tuan line5"), editor.view.textView.string)
    }

    func testTheQuickNotepadShowsTheSameRows() throws {
        let app = try SharedNote(five)
        for surface in [app.main, app.quick] {
            surface.window.setContentSize(NSSize(width: 620, height: 400))
            surface.settled()
            let button = try XCTUnwrap(surface.buttons.first { $0.title.contains("→") })
            XCTAssertEqual(button.title.components(separatedBy: "\n").count, 4, button.title)
            // Typing a new person reflows the rows, without leaving room behind.
            surface.replace("#tuan\n", with: "#tuan #binh\n")
            let more = try XCTUnwrap(surface.settled().buttons.first { $0.title.contains("→") })
            XCTAssertGreaterThan(more.title.components(separatedBy: "\n").count, 1)
            surface.replace(" #lan #hoa #tuan #binh\n", with: "\n")
            let fewer = try XCTUnwrap(surface.settled().buttons.first { $0.title.contains("→") })
            XCTAssertFalse(fewer.title.contains("\n"), fewer.title)
            let layout = try XCTUnwrap(surface.textView.layoutManager)
            let settleUp = (surface.textView.string as NSString).range(of: "split #an #minh").location
            let fragment = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: settleUp), effectiveRange: nil)
            XCTAssertEqual(fragment.height, layout.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil).height, accuracy: 0.01)
            app.undo()
            app.undo()
            surface.settled()
        }
    }

    // MARK: Review round 1

    /// Every line break the evaluator splits lines at ends the line that gets the room, not only `\n`.
    func testEveryLineBreakTheEvaluatorAcceptsMakesRoom() throws {
        let note = "120000 #an\n40000 #lan\nsplit #an #minh #lan #hoa #tuan\n4 + 9\n5 + 5"
        for separator in ["\n", "\r\n", "\r", "\u{0B}", "\u{0C}", "\u{85}", "\u{2028}", "\u{2029}"] {
            let label = "U+" + separator.unicodeScalars.map { String(format: "%04X", $0.value) }.joined(separator: " U+")
            let text = note.replacingOccurrences(of: "\n", with: separator)
            XCTAssertEqual(SourceLine.split(text).count, 5, label)
            let editor = try RowsEditor(text, width: 620)
            try editor.checkRows(onLine: 2, transfers: 4, label)
            let rows = try editor.button(onLine: 2)
            let following = try editor.button(onLine: 3)
            XCTAssertLessThanOrEqual(following.frame.maxY, rows.frame.minY + 0.5, label)
            try editor.checkFollowingLinesAreLevel(label)
        }
    }

    /// When the rows the viewport sits in shrink, the view stays at the end of their line, not past what follows.
    func testShrinkingRowsUnderTheViewportKeepsTheFollowingLines() throws {
        let people = (0..<24).map { "#person\($0)" }
        let payments = people.map { "x \($0)" }.joined(separator: "\n")
        let note = "x = 0 USD\n2500 USD - x * 24 #an\n" + payments + "\nsplit #an " + people.joined(separator: " ") + "\n"
            + (1...60).map { "\($0) + 1" }.joined(separator: "\n")
        let editor = try RowsEditor(note, width: 620, height: 106)
        let clip = try XCTUnwrap(editor.view.textView.enclosingScrollView).contentView
        let top = editor.fragments(line: 26)[0].minY + 300
        clip.scroll(to: NSPoint(x: 0, y: top))
        editor.view.layoutSubtreeIfNeeded()
        XCTAssertTrue(try editor.button(onLine: 26).frame.intersects(editor.gutter.bounds))
        // The other window changes the amounts; the new result has fewer rows.
        editor.view.replaceDocument(with: note.replacingOccurrences(of: "x = 0 USD", with: "x = 100 USD"))
        editor.view.layoutSubtreeIfNeeded()
        clip.scroll(to: NSPoint(x: 0, y: top))
        editor.view.layoutSubtreeIfNeeded()
        try editor.reevaluate()
        let end = editor.fragments(line: 26).last!.maxY
        XCTAssertLessThan(end, top, "The rows should have shrunk below the old view")
        XCTAssertLessThanOrEqual(clip.bounds.minY, end + 0.5)
        XCTAssertGreaterThanOrEqual(clip.bounds.minY, editor.fragments(line: 26).last!.minY - 0.5)
    }

    /// Rows take a new font family even when its size, the rows and the column stay the same.
    func testRowsTakeANewFontFamilyOfTheSameSize() throws {
        let editor = try RowsEditor(five, width: 620)
        editor.view.setResultsWidth(230)
        editor.view.layoutSubtreeIfNeeded()
        for family in [TallyPreferences.EditorFont.system, .reader, .mono] {
            let font = family.font(size: 15)
            editor.view.setFont(font)
            editor.view.layoutSubtreeIfNeeded()
            let button = try editor.button(onLine: 4)
            XCTAssertTrue(button.title.contains("\n"), "\(family)")
            let shown = try XCTUnwrap(button.attributedTitle.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
            XCTAssertEqual(shown.familyName, font.familyName, "\(family)")
        }
    }

    // MARK: Review round 2

    /// An edit above a settle-up line keeps its rows on their line whatever line break comes before it,
    /// and when the result settles to one row the room goes.
    func testAnEditAboveKeepsTheRowsAndReleasesTheRoomAfterAnyLineBreak() throws {
        let lines = ["120000 #an", "Apple", "Banana", "Cherry", "split #an #minh #lan #hoa #tuan", "4 + 9", "8 + 9"]
        for separator in ["\n", "\r\n", "\r", "\u{0B}", "\u{0C}", "\u{85}", "\u{2028}", "\u{2029}"] {
            let label = "U+" + separator.unicodeScalars.map { String(format: "%04X", $0.value) }.joined(separator: " U+")
            let note = lines[0..<4].joined(separator: "\n") + separator + lines[4...].joined(separator: "\n")
            let editor = try RowsEditor(note, width: 620)
            try editor.checkRows(onLine: 4, transfers: 4, label)
            let transfers = try editor.button(onLine: 4).title
            // Before the edit is evaluated, the rows stay with their line.
            editor.view.textView.insertText("0", replacementRange: (editor.view.textView.string as NSString).range(of: "120000"))
            editor.view.layoutSubtreeIfNeeded()
            func buttons(in view: NSView) -> [NSButton] { view.subviews.flatMap { ($0 as? NSButton).map { [$0] } ?? buttons(in: $0) } }
            XCTAssertTrue(buttons(in: editor.view).contains { $0.title == transfers }, label)
            try editor.reevaluate()
            XCTAssertEqual(try editor.button(onLine: 4).title, "settled", label)
            let normal = editor.fragments(line: 0)[0].height
            XCTAssertEqual(editor.fragments(line: 4).last!.height, normal, accuracy: 0.01, label)
            XCTAssertEqual(editor.fragments(line: 5)[0].minY, editor.fragments(line: 4)[0].minY + normal, accuracy: 0.01, label)
            try editor.checkFollowingLinesAreLevel(label)
        }
    }

    /// Clicking the result of the caret's own line puts the reference on a new line right after it,
    /// whatever line break ends it.
    func testClickingTheCaretLinesResultInsertsRightAfterItAfterAnyLineBreak() throws {
        for separator in ["\n", "\r\n", "\r", "\u{0B}", "\u{0C}", "\u{85}", "\u{2028}", "\u{2029}"] {
            let label = "U+" + separator.unicodeScalars.map { String(format: "%04X", $0.value) }.joined(separator: " U+")
            let split = "split #an #minh #lan #hoa #tuan"
            let note = "120000 #an\r\n40000 #lan\u{2029}" + split + separator + "4 + 9\r\n7 + 2"
            let editor = try RowsEditor(note, width: 620)
            let text = editor.view.textView.string as NSString
            editor.view.textView.setSelectedRange(NSRange(location: text.range(of: split).location + 3, length: 0))
            editor.click(try editor.button(onLine: 2))
            XCTAssertTrue(editor.view.textView.string.contains(split + "\nline3" + separator + "4 + 9"),
                          "\(label): \(editor.view.textView.string.debugDescription)")
        }
    }
}

/// An editor showing one note, as the app shows it.
@MainActor
final class RowsEditor {
    let window: NSWindow
    let view = TallyEditorView()
    let font: NSFont
    let services: TallyEditor.Services
    let locale: Locale
    private(set) var presentation = EditorPresentation.empty

    init(
        _ note: String, width: CGFloat = 940, height: CGFloat = 600, size: CGFloat = 15, dark: Bool = false,
        locale: Locale = Locale(identifier: "vi_VN")
    ) throws {
        self.locale = locale
        services = TallyServices.make(snapshot: try XCTUnwrap(SettleUpRowsTests.snapshot), precision: 6, numberLocale: locale)
        font = .monospacedSystemFont(ofSize: size, weight: .regular)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height), styleMask: [.titled, .resizable],
                          backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = view
        view.setFont(font)
        view.replaceDocument(with: note)
        try reevaluate()
    }

    func reevaluate() throws {
        let results = try services.evaluator.evaluate(view.textView.string, context: services.context)
        presentation = try EditorPresentation(results: results, formatter: services.formatter, locale: locale)
        view.show(presentation)
        view.layoutSubtreeIfNeeded()
    }

    /// Types over `old`, as the user does, then shows the new results.
    func edit(_ old: String, to new: String) {
        view.textView.insertText(new, replacementRange: (view.textView.string as NSString).range(of: old))
        view.layoutSubtreeIfNeeded()
        try? reevaluate()
    }

    var gutter: NSView { view.subviews.first { $0.subviews.contains { $0 is NSButton } } ?? view.subviews[1] }
    var lineNumbers: LineNumberGutter { view.subviews.compactMap { $0 as? LineNumberGutter }.first! }

    func lineStart(_ line: Int) -> Int { LineReference.lineStarts(in: view.textView.string as NSString)[line] }

    /// The result beside a 0-based line.
    func button(onLine line: Int) throws -> NSButton {
        let start = lineStart(line)
        let result = try XCTUnwrap(presentation.results.first { $0.lineOffset == start }, "No result on line \(line)")
        func buttons(in view: NSView) -> [NSButton] { view.subviews.flatMap { ($0 as? NSButton).map { [$0] } ?? buttons(in: $0) } }
        return try XCTUnwrap(buttons(in: view).first { $0.accessibilityLabel() == "Result, \(result.text)" })
    }

    /// The rows of a 0-based line's text, in text view coordinates.
    func fragments(line: Int) -> [NSRect] { fragments(at: lineStart(line)) }

    /// The source line around `offset`, with its line break, by the evaluator's rule.
    func sourceLine(at offset: Int) -> NSRange {
        let text = view.textView.string as NSString
        let starts = LineReference.lineStarts(in: text)
        let index = (starts.lastIndex { $0 <= offset } ?? 0)
        let end = index + 1 < starts.count ? starts[index + 1] : text.length
        return NSRange(location: starts[index], length: end - starts[index])
    }

    func fragments(at offset: Int) -> [NSRect] {
        let layout = view.textView.layoutManager!
        let paragraph = sourceLine(at: offset)
        let glyphs = layout.glyphRange(forCharacterRange: paragraph, actualCharacterRange: nil)
        var rects: [NSRect] = []
        let origin = view.textView.textContainerOrigin
        layout.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, _, _ in rects.append(rect.offsetBy(dx: origin.x, dy: origin.y)) }
        return rects
    }

    /// Only the text's own part of each row, without room made below it.
    func usedFragments(line: Int) -> [NSRect] {
        let layout = view.textView.layoutManager!
        let paragraph = sourceLine(at: lineStart(line))
        let glyphs = layout.glyphRange(forCharacterRange: paragraph, actualCharacterRange: nil)
        var rects: [NSRect] = []
        let origin = view.textView.textContainerOrigin
        layout.enumerateLineFragments(forGlyphRange: glyphs) { rect, used, _, _, _ in
            rects.append(NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: used.height).offsetBy(dx: origin.x, dy: origin.y))
        }
        return rects
    }

    func inGutter(_ rect: NSRect) -> NSRect { view.textView.convert(rect, to: gutter) }

    func checkRowsFit(_ button: NSButton, file: StaticString = #filePath, line: UInt = #line) throws {
        let width = try XCTUnwrap(button.cell as? NSButtonCell).titleRect(forBounds: button.bounds).width
        let shown = try XCTUnwrap(button.attributedTitle.attribute(.font, at: 0, effectiveRange: nil) as? NSFont ?? button.font)
        let readable = max(min(12, font.pointSize), font.pointSize * 0.8)
        XCTAssertGreaterThanOrEqual(shown.pointSize, readable - 0.01, file: file, line: line)
        for row in button.title.components(separatedBy: "\n") {
            XCTAssertLessThanOrEqual((row as NSString).size(withAttributes: [.font: shown]).width, width, row, file: file, line: line)
        }
    }

    /// The result beside `line` is on several rows that hold all `transfers`, and the line is tall enough for them.
    func checkRows(onLine index: Int, transfers: Int, _ label: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let button = try button(onLine: index)
        let rows = button.title.components(separatedBy: "\n")
        XCTAssertGreaterThan(rows.count, 1, label, file: file, line: line)
        let result = try XCTUnwrap(presentation.results.first { $0.lineOffset == lineStart(index) })
        XCTAssertEqual(result.transfers.count, transfers, label, file: file, line: line)
        XCTAssertEqual(rows.joined(separator: " ").replacingOccurrences(of: " · ", with: " ").replacingOccurrences(of: "· ", with: ""),
                       result.transfers.joined(separator: " "), label, file: file, line: line)
        for row in rows.dropLast() { XCTAssertTrue(row.hasSuffix(" ·"), "\(label): \(row)", file: file, line: line) }
        try checkRoom(for: button, onLine: index, label, file: file, line: line)
    }

    /// The button's rows fit the column, are level with the line, and the line has exactly the room they need.
    func checkRoom(for button: NSButton, onLine index: Int, _ label: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let rows = button.title.components(separatedBy: "\n")
        XCTAssertFalse(button.title.contains("…"), label, file: file, line: line)
        try checkRowsFit(button, file: file, line: line)

        let advance = ceil(view.textView.layoutManager!.defaultLineHeight(for: view.textView.font!))
        let fragments = fragments(line: index)
        // Tops, as the line's own text may take several rows too.
        let first = inGutter(fragments[0])
        XCTAssertEqual(button.frame.maxY, first.maxY, accuracy: 0.5, label, file: file, line: line)
        XCTAssertEqual(button.frame.height, CGFloat(rows.count) * advance, accuracy: 0.5, label, file: file, line: line)
        // Exactly the room the rows need beyond the line's own text.
        let used = usedFragments(line: index)
        let textBottom = used.last!.maxY
        let lineBottom = fragments.last!.maxY
        XCTAssertEqual(lineBottom, max(textBottom, fragments[0].minY + CGFloat(rows.count) * advance), accuracy: 0.5, label, file: file, line: line)
    }

    /// Every result is level with its line, and every line number with its line's first row.
    func checkFollowingLinesAreLevel(_ label: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let starts = LineReference.lineStarts(in: view.textView.string as NSString)
        for (index, start) in starts.enumerated() where start < view.textView.string.utf16.count {
            let first = fragments(line: index)[0]
            if presentation.results.contains(where: { $0.lineOffset == start }) {
                let button = try button(onLine: index)
                XCTAssertEqual(button.frame.maxY, inGutter(first).maxY, accuracy: 0.5, "\(label): line \(index + 1)", file: file, line: line)
            }
            let baseline = view.textView.convert(first, to: lineNumbers)
            let number = lineNumbers.rows.first { $0.number == index + 1 }
            XCTAssertNotNil(number, "\(label): line number \(index + 1)", file: file, line: line)
            if let number {
                XCTAssertTrue(baseline.minY < number.baseline && number.baseline <= baseline.minY + usedFragments(line: index)[0].height + 0.5,
                              "\(label): line number \(index + 1) at \(number.baseline), line at \(baseline)", file: file, line: line)
            }
            if index > 0 {
                // A line starts right below the room the line above made, never inside it.
                XCTAssertEqual(first.minY, fragments(line: index - 1).last!.maxY, accuracy: 0.01, "\(label): line \(index + 1)", file: file, line: line)
            }
        }
    }

    func click(_ button: NSButton, command: Bool = false) {
        let point = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: command ? .command : [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            )!
        }
        NSApplication.shared.postEvent(event(.leftMouseUp), atStart: true)
        button.mouseDown(with: event(.leftMouseDown))
    }
}
