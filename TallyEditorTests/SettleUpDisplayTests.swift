import AppKit
import TallyEngine
import XCTest

/// How a settle-up line such as `chia đều #an #minh #lan` shows in the results column, on hover,
/// in text exports and in Copy as Image.
@MainActor
final class SettleUpDisplayTests: XCTestCase {
    private let font = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
    private let vietnamese = Locale(identifier: "vi_VN")
    private let three = "Ăn tối 300K #an\nTaxi 120K #minh\nCafe 80K #an\nchia đều #an #minh #lan"
    private let threeInDong = "Ăn tối 300K vnd #an\nTaxi 120K vnd #minh\nCafe 80K vnd #an\nchia đều #an #minh #lan"
    private let five = """
    Vé xe 1tr2 vnd #an
    Khách sạn 2tr4 vnd #minh
    Ăn tối 850K vnd #lan
    Cafe 150K vnd #hoa
    split #an #minh #lan #hoa #tuan
    """

    private var snapshot: ExchangeRateSnapshot?

    override func setUp() async throws {
        let cacheURL = FileManager.default.temporaryDirectory.appending(path: "SettleUpDisplayTests-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: cacheURL) }
        let payload: [String: Any] = ["date": "2026-12-19", "usd": ["usd": 1, "eur": 0.92, "vnd": 25_000]]
        try JSONSerialization.data(withJSONObject: payload).write(to: cacheURL)
        let service = CurrencyRateService(cacheURL: cacheURL, transport: { _ in throw URLError(.notConnectedToInternet) })
        snapshot = await service.snapshot()
    }

    private func services() -> TallyEditor.Services {
        TallyServices.make(snapshot: snapshot!, precision: 6, numberLocale: vietnamese)
    }

    private func presentation(_ note: String) throws -> EditorPresentation {
        let services = services()
        let results = try services.evaluator.evaluate(note, context: services.context)
        return try EditorPresentation(results: results, formatter: services.formatter, locale: vietnamese)
    }

    func testResultAndHover() throws {
        let shown = try presentation(three + "\neach = line4")
        let result = try XCTUnwrap(shown.results.first { $0.text.contains("→") })
        XCTAssertEqual(result.text, "lan→an 166.666,67 · minh→an 46.666,67")
        XCTAssertEqual(result.detail, """
        Split evenly between 3 people: 500.000 from 3 lines above, 166.666,67 each.
        an paid 380.000 and gets back 213.333,34.
        minh paid 120.000 and owes 46.666,67.
        lan paid 0 and owes 166.666,67.
        Rounded to 0,01 per person, so these amounts can differ from exact shares by up to 0,01.
        """)
        XCTAssertEqual(shown.results.last?.text, "166.666,67")
        XCTAssertEqual(shown.references.first?.help, "Line 4: 166.666,67")
        // The hover and text move with edits like a stock result's.
        XCTAssertEqual(shown.adjusted(for: TextShift([])).results, shown.results)

        let ambiguous = try presentation("300K #an\n120K #an #minh\nsplit #an #minh")
        XCTAssertEqual(ambiguous.explanations.last?.text,
                       "Line 2 is tagged #an and #minh, so it isn't clear who paid. Keep one of these tags on that line to split the costs.")
    }

    func testTwoTransfersAreReadableAtTheDefaultWindowWidth() throws {
        for note in [three, threeInDong] {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 940, height: 600), styleMask: [.titled],
                                  backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let view = TallyEditorView()
            window.contentView = view
            view.setFont(font)
            view.replaceDocument(with: note)
            view.show(try presentation(note))
            view.layoutSubtreeIfNeeded()
            func buttons(in view: NSView) -> [NSButton] {
                view.subviews.flatMap { ($0 as? NSButton).map { [$0] } ?? buttons(in: $0) }
            }
            let button = try XCTUnwrap(buttons(in: view).first { $0.title.contains("→") })
            let available = try XCTUnwrap(button.cell as? NSButtonCell).titleRect(forBounds: button.bounds).width
            let needed = ceil((button.title as NSString).size(withAttributes: [.font: try XCTUnwrap(button.font)]).width)
            XCTAssertLessThanOrEqual(needed, available, "\(button.title) is cut off")
            XCTAssertGreaterThanOrEqual(try XCTUnwrap(button.font).pointSize, 12)
            XCTAssertTrue(try XCTUnwrap(button.toolTip).hasPrefix("Split evenly between 3 people"))
        }
    }

    func testTextExportsCarryTheWholeResult() throws {
        let snapshot = NoteExportSnapshot(noteID: UUID(), title: "Đà Lạt", text: five, locale: vietnamese)
        let shown = try XCTUnwrap(presentation(five).results.last?.text)
        XCTAssertEqual(shown.components(separatedBy: " · ").count, 4)
        let plain = try NoteExporter.export(snapshot: snapshot, services: services(), format: .plainText)
        XCTAssertTrue(plain.hasSuffix("split #an #minh #lan #hoa #tuan  →  \(shown)"), plain)
        let markdown = try NoteExporter.export(snapshot: snapshot, services: services(), format: .markdown)
        XCTAssertTrue(markdown.contains(shown), markdown)
    }

    func testCopyAsImagePutsLongResultsOnSeveralRows() throws {
        let services = services()
        func render(_ text: String) throws -> RenderedNoteImage {
            let document = try NoteImageExporter.prepare(
                snapshot: NoteExportSnapshot(noteID: UUID(), title: "Đà Lạt", text: text, locale: vietnamese),
                selection: nil, services: services
            )
            return try NoteImageRenderer.render(document, font: font, theme: .standard, appearance: NSAppearance(named: .aqua)!)
        }
        let image = try render(five)
        let line = try XCTUnwrap(image.document.lines.last)
        XCTAssertEqual(line.result, try presentation(five).results.last?.text)
        XCTAssertEqual(line.resultParts.count, 4)

        let width = image.layoutMetrics.resultsColumnWidth - 32
        let rows = NoteImageRenderer.resultRows(for: line, font: font, width: width)
        XCTAssertGreaterThan(rows.count, 1)
        XCTAssertEqual(rows.joined(separator: " ").replacingOccurrences(of: " · ", with: " ").replacingOccurrences(of: "· ", with: ""),
                       line.resultParts.joined(separator: " "))
        let readable = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        for row in rows {
            XCTAssertLessThanOrEqual(ceil((row as NSString).size(withAttributes: [.font: readable]).width), width, row)
        }
        // The card grows to make room for the extra rows.
        let plain = try render(five.replacingOccurrences(of: "split #an #minh #lan #hoa #tuan", with: "1 + 1"))
        XCTAssertGreaterThan(image.pointSize.height, plain.pointSize.height + CGFloat(rows.count - 2) * 15)

        // A short result stays on one row.
        let short = try XCTUnwrap(NoteImageExporter.prepare(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "x", text: "100 #a\nsplit #a #b", locale: vietnamese),
            selection: nil, services: services
        ).lines.last)
        XCTAssertEqual(NoteImageRenderer.resultRows(for: short, font: font, width: width), ["b→a 50"])
    }

    func testCopyAsImageKeepsTheAmountOfOneLongTransfer() throws {
        let name = "extraordinarylongname" + String(repeating: "longname", count: 9)
        let english = Locale(identifier: "en_US")
        let services = TallyServices.make(snapshot: snapshot!, precision: 6, numberLocale: english)
        for text in ["120 USD #an\nsplit #an #\(name)", "120 USD #\(name)\n30 USD #an\nsplit #an #\(name) #b"] {
            let document = try NoteImageExporter.prepare(
                snapshot: NoteExportSnapshot(noteID: UUID(), title: "Long", text: text, locale: english),
                selection: nil, services: services
            )
            let image = try NoteImageRenderer.render(document, font: font, theme: .standard, appearance: NSAppearance(named: .aqua)!)
            let line = try XCTUnwrap(image.document.lines.last)
            let width = image.layoutMetrics.resultsColumnWidth - 32
            let rows = NoteImageRenderer.resultRows(for: line, font: font, width: width)
            let readable = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
            for row in rows {
                XCTAssertLessThanOrEqual(ceil((row as NSString).size(withAttributes: [.font: readable]).width), width, row)
            }
            XCTAssertTrue(rows.joined().contains("…"), "\(rows)")
            for part in line.resultParts {
                let amount = String(part[part.range(of: " ")!.upperBound...])
                XCTAssertTrue(rows.contains { $0.contains(amount) }, "\(amount) in \(rows)")
            }
            if text.hasPrefix("120 USD #an") { XCTAssertTrue(rows.contains { $0.hasSuffix("→an 60 USD") }, "\(rows)") }
        }
    }
}
