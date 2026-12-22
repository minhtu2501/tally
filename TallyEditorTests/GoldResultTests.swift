import AppKit
import TallyEngine
import XCTest

@MainActor
final class GoldResultTests: XCTestCase {
    private let english = Locale(identifier: "en_US")

    private func presentation(_ results: [LineResult]) throws -> EditorPresentation {
        try EditorPresentation(results: results, formatter: TallyFormatter(precision: 6), locale: english)
    }

    private func results(for text: String, gold: GoldSnapshot = GoldSnapshot()) throws -> [LineResult] {
        let context = EvaluationContext(
            units: TallyUnits(), exchangeRates: NoRates(), dates: CalendarDateEvaluator(),
            clock: SystemEvaluationClock(), timeZones: SystemTimeZoneProvider(), gold: gold
        )
        return try TallyEvaluator(parser: TallyParser(locale: english)).evaluate(text, context: context)
    }

    func testBlankGoldResultExplainsWhyLikeAStock() throws {
        let shown = try presentation(results(for: "5 + 5\n2 chỉ vàng\n100 $FPT"))
        XCTAssertEqual(shown.results, [.init(lineOffset: 0, text: "10", value: .number(10))])
        XCTAssertEqual(shown.explanations, [
            .init(lineOffset: 6, text: "No price for SJC gold bars yet."),
            .init(lineOffset: 17, text: "No price for $FPT yet."),
        ])
    }

    func testHoverShowsBothPricesAndTheSource() async throws {
        let gold = try await snapshot()
        let shown = try presentation(results(for: "2 chỉ vàng nhẫn mua vào", gold: gold))
        let result = try XCTUnwrap(shown.results.first)
        XCTAssertEqual(result.text, "25,200,000 ₫")
        XCTAssertTrue(result.isMarketDerived)
        let detail = try XCTUnwrap(result.detail)
        XCTAssertTrue(detail.hasPrefix("Gold: 9999 gold rings, Nhẫn Trơn PNJ 999.9\nSell 130,500,000 ₫ · buy 126,000,000 ₫ per lượng"), detail)
        XCTAssertTrue(detail.contains("Uses the buying price (mua vào)\nPNJ, unofficial, may be delayed"), detail)
    }

    func testStatusLine() async throws {
        let gold = try await snapshot()
        let fetched = try XCTUnwrap(gold.quote(for: .sjcBar)?.fetched)
        let fresh = gold.status(for: [.sjcBar], now: fetched.addingTimeInterval(60))
        XCTAssertEqual(fresh.title, "Gold prices · \(fetched.formatted(date: .abbreviated, time: .shortened))")
        XCTAssertEqual(fresh.credit, "PNJ, unofficial")
        XCTAssertEqual(fresh.detail, "Gold price status")
        let stale = gold.status(for: [.sjcBar], now: fetched.addingTimeInterval(2 * 60 * 60))
        XCTAssertTrue(stale.title.hasPrefix("Stale gold prices · "))
        // Fetched a minute ago, but the board itself has not been updated since the day before.
        let twoDaysLater = fetched.addingTimeInterval(50 * 60 * 60)
        let old = try await snapshot(now: twoDaysLater).status(for: [.sjcBar], now: twoDaysLater.addingTimeInterval(60))
        XCTAssertFalse(old.isStale)
        XCTAssertTrue(old.isWorrying)
        XCTAssertEqual(old.title, "Gold prices · \(twoDaysLater.formatted(date: .abbreviated, time: .shortened)) · board 2 days old")
        XCTAssertEqual(old.detail, "The price board was last updated 2 days ago")
        XCTAssertFalse(fresh.isWorrying)

        let none = GoldSnapshot().status(for: [.ring])
        XCTAssertTrue(none.isWorrying)
        XCTAssertEqual(none.title, "No gold prices yet")
        XCTAssertEqual(none.detail, "No price for 9999 gold rings")
    }

    func testStatusLineFromTheFallback() async throws {
        let board = """
            {"locations":[{"name":"TPHCM","gold_type":[\
            {"name":"SJC","gia_ban":"135.500","gia_mua":"131.500","updated_at":"19/12/2026 14:00:00"}]}]}
            """
        let source = PNJGoldBoard(transport: { request in
            (Data(board.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        })
        let now = Date(timeIntervalSince1970: 1_797_840_000)
        let status = try await snapshot(from: source, now: now).status(for: [.sjcBar], now: now)
        // A price can hold over a weekend, so this is worth saying but not a warning.
        XCTAssertEqual(status.title, "Gold prices · \(now.formatted(date: .abbreviated, time: .shortened)) · unchanged for 2 days")
        XCTAssertFalse(status.isWorrying)

        let oldBoard = board.replacingOccurrences(of: #"{"locations""#, with: #"{"updated_text":"Giá vàng ngày:  19/12/2026 14:30:00","locations""#)
        let oldSource = PNJGoldBoard(transport: { request in
            (Data(oldBoard.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        })
        let old = try await snapshot(from: oldSource, now: now).status(for: [.sjcBar], now: now)
        XCTAssertEqual(old.title, "Gold prices · \(now.formatted(date: .abbreviated, time: .shortened)) · board 2 days old")
        XCTAssertTrue(old.isWorrying)
    }

    /// The service loads PNJ's board from a recorded response, without the network.
    private func snapshot(now: Date = Date(timeIntervalSince1970: 1_797_840_000)) async throws -> GoldSnapshot {
        let board = """
            {"data":[{"masp":"SJC","tensp":"Vàng miếng SJC 999.9","giaban":13550,"giamua":13150},\
            {"masp":"N24K","tensp":"Nhẫn Trơn PNJ 999.9","giaban":13050,"giamua":12600}],\
            "updateDate":"21/12/2026 14:54:12"}
            """
        let source = PNJGold(transport: { request in
            (Data(board.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        })
        return try await snapshot(from: source, now: now)
    }

    private func snapshot(from source: any GoldPriceSource, now: Date) async throws -> GoldSnapshot {
        let folder = FileManager.default.temporaryDirectory.appending(path: "TallyGoldResultTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let service = GoldPriceService(cacheURL: folder.appending(path: "gold-prices.json"), now: { now }, sources: [source])
        try await service.refresh(for: [.sjcBar], isActive: true)
        return await service.snapshot()
    }
}

private struct NoRates: ExchangeRateProviding {
    func rate(from sourceCurrencyCode: String, to destinationCurrencyCode: String) -> ExchangeRate? { nil }
}
