import AppKit
import TallyEngine
import XCTest

@MainActor
final class StockResultTests: XCTestCase {
    private func presentation(_ results: [LineResult]) throws -> EditorPresentation {
        try EditorPresentation(results: results, formatter: TallyFormatter(precision: 6), locale: Locale(identifier: "en_US"))
    }

    private func results(for text: String) throws -> [LineResult] {
        // No prices are loaded, so a ticker has a blank result with a reason.
        let parser = TallyParser(locale: Locale(identifier: "en_US"))
        let context = EvaluationContext(
            units: TallyUnits(), exchangeRates: NoRates(), dates: CalendarDateEvaluator(),
            clock: SystemEvaluationClock(), timeZones: SystemTimeZoneProvider()
        )
        return try TallyEvaluator(parser: parser).evaluate(text, context: context)
    }

    func testBlankStockResultKeepsItsExplanation() throws {
        let shown = try presentation(results(for: "5 + 5\n100 $FPT\nplain words here"))
        XCTAssertEqual(shown.results, [.init(lineOffset: 0, text: "10", value: .number(10))])
        XCTAssertEqual(shown.explanations, [.init(lineOffset: 6, text: "No price for $FPT yet.")])
    }

    func testHoveringAResultShowsTheQuoteAndItFollowsEdits() throws {
        let quote = StockLookup(ticker: try XCTUnwrap(tickers(in: "$FPT").first), outcome: .unlisted)
        let line = SourceLine(number: 0, utf16Offset: 0, text: "5")
        let shown = try presentation([LineResult(line: line, kind: .value(.number(5)), stocks: [quote])])
        let detail = try XCTUnwrap(shown.results.first?.detail)
        XCTAssertTrue(detail.contains("$FPT"))
        XCTAssertEqual(shown.adjusted(for: TextShift([])).results.first?.detail, detail)
        let edited = shown.adjusted(replacing: NSRange(location: 1, length: 0), newLength: 1) { $0 == 0 }
        XCTAssertEqual(edited.results.first?.detail, detail)

        let view = TallyEditorView()
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 300)
        view.setFont(.monospacedSystemFont(ofSize: 15, weight: .regular))
        view.replaceDocument(with: "5")
        view.show(shown)
        view.layoutSubtreeIfNeeded()
        func buttons(in view: NSView) -> [NSButton] {
            view.subviews.flatMap { ($0 as? NSButton).map { [$0] } ?? buttons(in: $0) }
        }
        let tip = try XCTUnwrap(buttons(in: view).first?.toolTip)
        XCTAssertTrue(tip.hasPrefix(detail) && tip.contains("⌘-click to copy 5"), tip)
    }

    private func tickers(in text: String) -> [StockTicker] {
        TallyParser().marketSymbols(in: text).tickers.sorted { $0.description < $1.description }
    }
}

private struct NoRates: ExchangeRateProviding {
    func rate(from sourceCurrencyCode: String, to destinationCurrencyCode: String) -> ExchangeRate? { nil }
}
