import AppKit
import TallyEngine
import XCTest

/// How `1250000 bằng chữ` shows in the editor, on hover, when copied, in text exports and in Copy as Image.
@MainActor
final class AmountInWordsDisplayTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let long = "một trăm hai mươi ba tỷ bốn trăm năm mươi sáu triệu bảy trăm tám mươi chín nghìn không trăm mười hai đồng"
    private let note = """
    Hợp đồng thuê nhà
    Tiền nhà: 123.456.789.012 vnd bằng chữ
    Cọc: 5tr vnd
    line2 + line3
    15 bằng chữ
    """

    override func setUp() async throws { try await SettleUpRowsTests.loadSnapshot() }

    private func snapshot(_ text: String) -> NoteExportSnapshot {
        NoteExportSnapshot(noteID: UUID(), title: "Hợp đồng", text: text, locale: vietnamese)
    }

    private func services() throws -> TallyEditor.Services {
        TallyServices.make(snapshot: try XCTUnwrap(SettleUpRowsTests.snapshot), precision: 6, numberLocale: vietnamese)
    }

    func testLongWordsWrapBetweenWordsAndTheLineMakesRoom() throws {
        for dark in [false, true] {
            for (width, size) in [(940, 15), (940, 13), (940, 20), (760, 15), (620, 15), (620, 12), (420, 15), (1_400, 24)] as [(CGFloat, CGFloat)] {
                let label = "\(Int(width)) pt wide, \(Int(size)) pt\(dark ? ", dark" : "")"
                let editor = try RowsEditor(note, width: width, size: size, dark: dark)
                let button = try editor.button(onLine: 1)
                XCTAssertTrue(button.title.contains("\n"), label)
                XCTAssertEqual(button.title.replacingOccurrences(of: "\n", with: " "), long, label)
                try editor.checkRoom(for: button, onLine: 1, label)
                try editor.checkFollowingLinesAreLevel(label)
            }
        }
        let normal = try RowsEditor(note)
        XCTAssertEqual(try normal.button(onLine: 1).title.components(separatedBy: "\n").count, 3)
        // A short amount stays on one row, and its line as tall as any other.
        XCTAssertEqual(try normal.button(onLine: 4).title, "mười lăm đồng")
        XCTAssertEqual(normal.fragments(line: 4)[0].height, normal.fragments(line: 0)[0].height, accuracy: 0.01)
        XCTAssertEqual(try normal.button(onLine: 3).title, "123.461.789.012 ₫")
    }

    /// At the default width and font no amount up to hundreds of billions is cut off, on the last line either.
    func testNothingIsCutOffAtTheDefaultWidth() throws {
        for amount in ["777.777.777.777", "999.999.999.999", "-444.444.444.444", "555.555.555.555,55 usd", "100", "1.005.000"] {
            let editor = try RowsEditor("\(amount) bằng chữ")
            let button = try editor.button(onLine: 0)
            XCTAssertEqual(button.title.replacingOccurrences(of: "\n", with: " "), editor.presentation.results[0].text)
            try editor.checkRoom(for: button, onLine: 0, amount)
        }
    }

    /// Even in the narrowest column every row holds at least one whole word.
    func testTheNarrowestColumnShowsWholeWords() throws {
        let editor = try RowsEditor(note)
        editor.view.setResultsWidth(1)
        editor.view.layoutSubtreeIfNeeded()
        let button = try editor.button(onLine: 1)
        XCTAssertEqual(button.title.replacingOccurrences(of: "\n", with: " "), long)
        XCTAssertGreaterThan(button.title.components(separatedBy: "\n").count, 8)
        try editor.checkRoom(for: button, onLine: 1, "narrowest")
        try editor.checkFollowingLinesAreLevel("narrowest")
    }

    func testRoomComesAndGoesWithTypingThePhrase() throws {
        let editor = try RowsEditor("123456789012\n5")
        let normal = editor.fragments(line: 0)[0].height
        editor.edit("123456789012", to: "123456789012 bằng chữ")
        XCTAssertEqual(try editor.button(onLine: 0).title.components(separatedBy: "\n").count, 3)
        XCTAssertGreaterThan(editor.fragments(line: 1)[0].minY, normal * 2.5)
        try editor.checkFollowingLinesAreLevel("words")
        editor.edit(" bằng chữ", to: "")
        XCTAssertEqual(try editor.button(onLine: 0).title, "123.456.789.012")
        XCTAssertEqual(editor.fragments(line: 0)[0].height, normal, accuracy: 0.01)
        try editor.checkFollowingLinesAreLevel("number")
    }

    func testCopyClickAndHover() throws {
        let editor = try RowsEditor("123456789012 bằng chữ\n1250000,6 vnd bằng chữ\n5 kg bằng chữ")
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("AmountInWordsDisplayTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        editor.view.pasteboard = pasteboard
        let button = try editor.button(onLine: 0)
        XCTAssertTrue(button.title.contains("\n"))
        editor.click(button, command: true)
        XCTAssertEqual(pasteboard.string(forType: .string), long)

        XCTAssertEqual(button.toolTip, "123.456.789.012\n\nClick to reuse on a line below. ⌘-click to copy \(long)")
        XCTAssertEqual(editor.presentation.results[1].detail, "1.250.001 ₫\nRounded from 1.250.000,6 ₫.")
        // A value without words shows as usual, and the hover says why.
        XCTAssertEqual(editor.presentation.results[2].text, "5 kg")
        XCTAssertFalse(editor.presentation.results[2].isInWords)
        XCTAssertEqual(editor.presentation.results[2].detail, "Only a number or an amount of money can be written in words.")
        XCTAssertEqual(try editor.button(onLine: 2).toolTip,
                       "Only a number or an amount of money can be written in words.\n\nClick to reuse on a line below. ⌘-click to copy 5 kg")
        XCTAssertEqual(editor.presentation.explanations, [])
        // The selection sum adds up the numbers.
        XCTAssertEqual(editor.presentation.results[0].value, .number(123_456_789_012))
        // An edit above moves the words with their line.
        XCTAssertEqual(editor.presentation.adjusted(for: TextShift([])).results, editor.presentation.results)

        let end = (editor.view.textView.string as NSString).length
        editor.view.textView.insertText("\n", replacementRange: NSRange(location: end, length: 0))
        editor.click(button)
        XCTAssertTrue(editor.view.textView.string.hasSuffix("\nline1"), editor.view.textView.string)
    }

    /// The hover gives the amount the words say in full, and what it was rounded from, whatever Maximum Decimal
    /// Places and the number format.
    func testHoverIsIndependentOfTheDisplayPrecision() throws {
        let cases: [(line: String, en: String, vi: String)] = [
            ("0.99 USD bằng chữ", "0.99 USD", "0,99 USD"),
            ("1.495 USD bằng chữ", "1.50 USD\nRounded from 1.495 USD.", "1,50 USD\nRounded from 1,495 USD."),
            ("1.495 VND bằng chữ", "1 ₫\nRounded from 1.495 ₫.", "1 ₫\nRounded from 1,495 ₫."),
            ("1234567.5 bằng chữ", "1,234,568\nRounded from 1,234,567.5.", "1.234.568\nRounded from 1.234.567,5."),
        ]
        for precision in [0, 2, 6] {
            for (identifier, isEnglish) in [("en_US", true), ("vi_VN", false)] {
                let locale = Locale(identifier: identifier)
                let services = TallyServices.make(snapshot: try XCTUnwrap(SettleUpRowsTests.snapshot), precision: precision,
                                                  numberLocale: locale)
                for (line, en, vi) in cases {
                    // Written in the note's own number format.
                    let typed = isEnglish ? line : line.replacingOccurrences(of: ".", with: ",")
                    let results = try services.evaluator.evaluate(typed, context: services.context)
                    let shown = try EditorPresentation(results: results, formatter: services.formatter, locale: locale)
                    XCTAssertEqual(shown.results.first?.detail, isEnglish ? en : vi, "\(typed), \(identifier), \(precision) decimals")
                }
            }
        }
    }

    /// The hover writes numbers in the Number Format setting, as the results column does, not the interface's.
    func testHoverFollowsTheNumberFormatSetting() throws {
        let german = Locale(identifier: "de_DE")
        let english = Locale(identifier: "en_US")
        for precision in [0, 2, 6] {
            let services = TallyServices.make(snapshot: try XCTUnwrap(SettleUpRowsTests.snapshot), precision: precision,
                                              numberLocale: german)
            let results = try services.evaluator.evaluate("12,50 USD bằng chữ\n-1,494999999 USD bằng chữ\n12,50 USD",
                                                          context: services.context)
            let shown = try EditorPresentation(results: results, formatter: services.formatter, locale: english)
            XCTAssertEqual(shown.results[0].text, "mười hai đô la Mỹ năm mươi xu")
            XCTAssertEqual(shown.results[0].detail, "12,50 USD", "\(precision) decimals")
            XCTAssertEqual(shown.results[1].detail, "-1,49 USD\nRounded from -1,49499999… USD.", "\(precision) decimals")
            // The column itself follows Decimals; the hover above does not.
            XCTAssertEqual(shown.results[2].text, precision == 0 ? "13 USD" : "12,5 USD")
        }
    }

    func testTextExportsKeepTheWordsOnOneLine() throws {
        let plain = try NoteExporter.export(snapshot: snapshot(note), services: services(), format: .plainText)
        XCTAssertTrue(plain.contains("Tiền nhà: 123.456.789.012 vnd bằng chữ  →  \(long)\n"), plain)
        let markdown = try NoteExporter.export(snapshot: snapshot(note), services: services(), format: .markdown)
        XCTAssertTrue(markdown.components(separatedBy: "\n").contains { $0.contains(long) }, markdown)
    }

    func testCopyAsImageShowsAllTheWords() throws {
        let font = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
        func render(_ text: String) throws -> RenderedNoteImage {
            try NoteImageRenderer.render(NoteImageExporter.prepare(snapshot: snapshot(text), selection: nil, services: services()),
                                         font: font, theme: .standard, appearance: NSAppearance(named: .aqua)!)
        }
        let last = "Tiền nhà: 123.456.789.012 vnd bằng chữ"
        for text in [note, last] {
            let image = try render(text)
            let line = try XCTUnwrap(image.document.lines.first { $0.result == long })
            let width = image.layoutMetrics.resultsColumnWidth - 32
            let rows = NoteImageRenderer.resultRows(for: line, font: font, width: width)
            XCTAssertGreaterThan(rows.count, 1)
            XCTAssertLessThanOrEqual(rows.count, 4)
            XCTAssertEqual(rows.joined(separator: " "), long)
            let readable = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
            for row in rows {
                XCTAssertLessThanOrEqual(ceil((row as NSString).size(withAttributes: [.font: readable]).width), width, row)
            }
            // The card grows for the extra rows.
            let number = try render(text.replacingOccurrences(of: "vnd bằng chữ", with: "vnd"))
            XCTAssertGreaterThan(image.pointSize.height, number.pointSize.height + CGFloat(rows.count - 2) * 15)
        }
    }
}
