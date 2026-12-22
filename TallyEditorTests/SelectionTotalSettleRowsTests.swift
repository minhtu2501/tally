import AppKit
import TallyEngine
import XCTest

/// The selection readout together with settle-up results on several rows, and with every line break the
/// evaluator accepts.
@MainActor
final class SelectionTotalSettleRowsTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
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

    override func setUp() async throws {
        guard Self.snapshot == nil else { return }
        let cacheURL = FileManager.default.temporaryDirectory.appending(path: "SelectionTotalSettleRows-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: cacheURL) }
        let payload: [String: Any] = ["date": "2026-12-19", "usd": ["usd": 1, "eur": 0.92, "vnd": 25_000]]
        try JSONSerialization.data(withJSONObject: payload).write(to: cacheURL)
        let service = CurrencyRateService(cacheURL: cacheURL, transport: { _ in throw URLError(.notConnectedToInternet) })
        Self.snapshot = await service.snapshot()
    }

    /// A settle-up line whose result takes several rows is left out like any aggregate, and the other
    /// lines add up as the engine adds them.
    func testASelectionOverASettleUpLineOnSeveralRows() async throws {
        let (view, coordinator, services) = try mounted(five)
        try await waitUntil { coordinator.hasPublished(self.five) }
        XCTAssertGreaterThan(rows(of: 4, in: view), 1, "The settle-up line makes room for several rows")
        view.textView.selectAll(nil)
        let total = try XCTUnwrap(view.selectionTotal)
        XCTAssertEqual(total.count, 6)
        XCTAssertEqual(total.leftOut, 1)
        XCTAssertTrue(total.help().contains("1 total line is left out"), total.help())
        XCTAssertEqual(total.outcome, try expected(five, lines: [0, 1, 2, 3, 5, 6], services: services))

        // Only the settle-up line and the one after it: `each = prev` is one share, and counts.
        let starts = LineReference.lineStarts(in: five as NSString)
        view.textView.setSelectedRange(NSRange(location: starts[4], length: starts[6] - 1 - starts[4]))
        XCTAssertEqual(view.selectionTotal?.count, 1)
        XCTAssertEqual(view.selectionTotal?.leftOut, 1)
    }

    /// When an edit changes how many rows the settle-up result takes, the readout has no amounts until the
    /// results of the new text are shown, and then has the new ones.
    func testFreshnessWhileSettleUpRowsChangeHeight() async throws {
        let (view, coordinator, services) = try mounted(five)
        try await waitUntil { coordinator.hasPublished(self.five) }
        let tall = rows(of: 4, in: view)
        XCTAssertGreaterThan(tall, 1)
        view.textView.selectAll(nil)
        let before = try XCTUnwrap(view.selectionTotal)

        // From the other window: the selection stays, the text and the rows change.
        let two = five.replacingOccurrences(of: "split #an #minh #lan #hoa #tuan", with: "split #an #minh")
        view.replaceDocument(with: two)
        coordinator.update(using: services, locale: vietnamese)
        view.textView.selectAll(nil)
        view.layoutSubtreeIfNeeded()
        XCTAssertNil(view.selectionTotal, "The rows moved with the edit, but their amounts are for the old text")
        try await waitUntil { coordinator.hasPublished(two) && view.selectionTotal != nil }
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(rows(of: 4, in: view), 1, "Two people fit on one row")
        let after = try XCTUnwrap(view.selectionTotal)
        XCTAssertEqual(after.outcome, try expected(two, lines: [0, 1, 2, 3, 5, 6], services: services))
        XCTAssertNotEqual(after.outcome, before.outcome, "`each = prev` is now one share of two")

        // And back to several rows, by typing.
        view.textView.insertText("split #an #minh #lan #hoa #tuan",
                                 replacementRange: (view.textView.string as NSString).range(of: "split #an #minh"))
        view.textView.selectAll(nil)
        XCTAssertNil(view.selectionTotal)
        try await waitUntil { coordinator.hasPublished(self.five) && view.selectionTotal != nil }
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(rows(of: 4, in: view), tall)
        XCTAssertEqual(view.selectionTotal, before)
    }

    /// Lines end where the evaluator ends them, at U+2028 and CRLF as at LF.
    func testLineBreaksTheEvaluatorAccepts() async throws {
        let note = "100\u{2028}200\r\n300\u{2028}ghi chú\n400"
        let results = try TallyEvaluator(parser: TallyParser(locale: vietnamese))
            .evaluate(note, context: try services().context)
        XCTAssertEqual(results.count, 5, "The evaluator splits at U+2028 and CRLF")
        let (view, coordinator, _) = try mounted(note)
        try await waitUntil { coordinator.hasPublished(note) }
        let text = note as NSString
        let second = text.range(of: "200")
        // Within the second line only.
        view.textView.setSelectedRange(second)
        XCTAssertNil(view.selectionTotal)
        // From the end of the first line, across U+2028, into the second.
        view.textView.setSelectedRange(NSRange(location: 2, length: second.location - 1))
        XCTAssertEqual(view.selectionTotal?.text, "2 lines · Sum 300 · Avg 150")
        // Up to the start of the third line, after CRLF: the third line is not touched.
        let third = text.range(of: "300").location
        view.textView.setSelectedRange(NSRange(location: 0, length: third))
        XCTAssertEqual(view.selectionTotal?.count, 2)
        // Only the CR of a CRLF still belongs to the second line.
        view.textView.setSelectedRange(NSRange(location: NSMaxRange(second), length: 1))
        XCTAssertNil(view.selectionTotal)
        view.textView.setSelectedRange(NSRange(location: NSMaxRange(second), length: 3))
        XCTAssertEqual(view.selectionTotal?.text, "2 lines · Sum 500 · Avg 250")
        // Everything: the comment between U+2028 and LF has no result.
        view.textView.selectAll(nil)
        XCTAssertEqual(view.selectionTotal?.text, "4 lines · Sum 1.000 · Avg 250")
    }

    // MARK: Helpers

    private func services() throws -> TallyEditor.Services {
        TallyServices.make(snapshot: try XCTUnwrap(Self.snapshot), precision: 6, numberLocale: vietnamese)
    }

    private func mounted(_ note: String) throws -> (TallyEditorView, TallyEditor.Coordinator, TallyEditor.Services) {
        let services = try services()
        let view = TallyEditorView()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 940, height: 600), styleMask: [.titled],
                              backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.setFont(.monospacedSystemFont(ofSize: 15, weight: .regular))
        let coordinator = TallyEditor.Coordinator()
        coordinator.view = view
        view.textView.delegate = coordinator
        view.replaceDocument(with: note)
        coordinator.update(using: services, locale: vietnamese)
        view.layoutSubtreeIfNeeded()
        addTeardownBlock { coordinator.stop() }
        return (view, coordinator, services)
    }

    /// How many rows tall a 0-based line is laid out, counting the room it makes for a result on several rows.
    private func rows(of line: Int, in view: TallyEditorView) -> Int {
        view.layoutSubtreeIfNeeded()
        let text = view.textView.string as NSString
        let starts = LineReference.lineStarts(in: text)
        let layout = view.textView.layoutManager!
        func height(_ line: Int) -> CGFloat {
            let range = LineReference.lineRange(at: starts[line], in: text)
            let glyphs = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            var height: CGFloat = 0
            layout.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, _, _ in height += rect.height }
            return height
        }
        return Int((height(line) / height(0)).rounded())
    }

    /// What the engine's `total` and `avg` make of those lines' values, formatted as the results column does.
    private func expected(_ note: String, lines: [Int], services: TallyEditor.Services) throws -> SelectionTotal.Outcome {
        let results = try services.evaluator.evaluate(note, context: services.context)
        let values: [Value] = lines.compactMap { if case .value(let value) = results[$0].kind { value } else { nil } }
        XCTAssertEqual(values.count, lines.count)
        let totals = TallyEvaluator.totals(of: values, context: services.context)
        return .totals(sum: services.formatter.format(try totals.sum.get(), locale: vietnamese),
                       average: services.formatter.format(try totals.average.get(), locale: vietnamese))
    }

    private func waitUntil(timeout: Duration = .seconds(3), _ condition: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            if ContinuousClock.now >= deadline { return XCTFail("Timed out") }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
