import Foundation
import XCTest
@testable import TallyEngine

/// HNX and UPCoM stocks, which come from VNDirect.
final class VNDirectTests: XCTestCase {
    private var folder: URL!
    private var cache: URL { folder.appending(path: "stock-prices.json") }
    private let clock = TestClock(StockFixtures.now)

    override func setUp() { folder = StockFixtures.temporaryFolder() }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func service(_ transport: StockTransport) -> StockPriceService {
        StockPriceService(
            cacheURL: cache, now: { [clock] in clock.now },
            yahoo: YahooFinance(transport: { try await transport.send($0) }),
            vndirect: VNDirect(transport: { try await transport.send($0) })
        )
    }

    private func refresh(_ service: StockPriceService, _ tickers: String...) async throws {
        try await service.refresh(for: Set(tickers.map(StockFixtures.ticker)), isActive: true)
    }

    private func quote(_ service: StockPriceService, _ ticker: String) async -> StockQuote? {
        await service.snapshot().lookup(StockFixtures.ticker(ticker)).quote
    }

    private func decode(_ body: String, _ symbol: String = "FOX") throws -> StockQuote? {
        try VNDirect.decode(Data(body.utf8), symbol: symbol, now: StockFixtures.now)
    }

    // MARK: The bundled list

    func testBundledList() {
        func symbols(_ list: String) -> Set<String> { Set(list.split(separator: "\n").map { String($0.prefix { $0 != " " }) }) }
        let hnx = symbols(VietnameseListings.hnx), upcom = symbols(VietnameseListings.upcom)
        XCTAssertEqual(hnx.count, 299)
        XCTAssertEqual(upcom.count, 806)
        XCTAssertEqual(VietnameseListings.companies.count, 299 + 806)
        XCTAssertTrue(hnx.isSuperset(of: ["SHS", "PVS", "MBS", "IDC", "CEO"]))
        XCTAssertTrue(upcom.isSuperset(of: ["ACV", "VEA", "QNS", "FOX", "VGI"]))
        for symbol in ["FPT", "HPG", "VNM", "AMD", "IBM", "AAPL"] { XCTAssertNil(VietnameseListings.company(symbol), symbol) }
        for (symbol, name) in VietnameseListings.companies {
            XCTAssertNotNil(symbol.wholeMatch(of: #/[A-Z][A-Z0-9]{2,3}/#), symbol)
            XCTAssertFalse(name.isEmpty, symbol)
        }
        XCTAssertEqual(VietnameseListings.alsoInSP500.count, 34)
        XCTAssertTrue(VietnameseListings.alsoInSP500.isSubset(of: hnx.union(upcom)))
    }

    // MARK: Who is asked

    func testEachTickerGoesToOneSource() async throws {
        let transport = StockTransport(["CAT": .init(body: StockFixtures.recorded["AAPL"]!.replacingOccurrences(of: "AAPL", with: "CAT"))])
        let service = service(transport)
        for (ticker, asked, currency) in [
            ("$MBS", ["vnd:MBS"], "VND"),
            ("$FOX", ["vnd:FOX"], "VND"), // FPT Telecom, although Fox Corporation is in the S&P 500
            ("$FOX.VN", [], "VND"), // the same stock, already known
            ("$FOX.US", ["FOX"], nil),
            ("$MBS.US", ["MBS"], nil),
            ("$FPT", ["FPT.VN"], "VND"),
            ("$AMD", ["AMD.VN", "AMD"], "USD"), // on neither list: never sent to VNDirect
            ("$CAT", ["CAT"], "USD"), // on UPCoM and in the S&P 500
            ("$CAT.VN", ["vnd:CAT"], nil),
            ("$PVS", ["vnd:PVS"], nil), // VNDirect has nothing: stays blank, without trying the US
        ] as [(String, [String], String?)] {
            await transport.clear()
            try await refresh(service, ticker)
            let symbols = await transport.symbols
            XCTAssertEqual(symbols, asked, ticker)
            let code = await quote(service, ticker)?.currencyCode
            XCTAssertEqual(code, currency, ticker)
        }
        let status = await service.snapshot().status(for: Set(["$MBS", "$FPT"].map(StockFixtures.ticker)), now: clock.now)
        XCTAssertEqual(status.sources, [.yahoo, .vndirect])
        let one = await service.snapshot().status(for: [StockFixtures.ticker("$MBS")], now: clock.now)
        XCTAssertEqual(one.sources, [.vndirect])
    }

    func testRequestSendsOnlyTheTicker() async throws {
        let transport = StockTransport()
        let service = service(transport)
        try await refresh(service, "$MBS")
        clock.advance(299)
        try await refresh(service, "$MBS", "$MBS.VN")
        let requests = await transport.requests
        XCTAssertEqual(requests.map { $0.url!.absoluteString },
                       ["https://api-finfo.vndirect.com.vn/v4/stock_prices?sort=date&q=code:MBS~nmVolume:gt:0&size=5"])
        XCTAssertEqual(requests[0].allHTTPHeaderFields, [
            "User-Agent": "CurrencyClient/1.0", "Accept-Language": "en", "Accept": "application/json",
        ])
        XCTAssertFalse(requests[0].httpShouldHandleCookies)
        clock.advance(1)
        try await refresh(service, "$MBS")
        let count = await transport.requests.count
        XCTAssertEqual(count, 2)
    }

    // MARK: The earlier build

    /// It looked these tickers up at Yahoo only, and remembered `$MBS` as the US fund.
    func testTheEarlierBuildsAnswersDoNotStick() async throws {
        let checked = StockFixtures.now.timeIntervalSinceReferenceDate - 60
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("""
            {"listings":{
               "MBS.VN":{"isUnlisted":true,"checked":\(checked)},
               "MBS.US":{"isUnlisted":false,"checked":\(checked),"quote":{"price":8.5,"currencyCode":"USD",
                 "company":"Angel Oak Mortgage-Backed Securities ETF","exchange":"NYSEArca","asOf":\(checked),"fetched":\(checked)}}},
             "markets":{"MBS":"US","FOX":"US","AMD":"US"},"backoff":{"failures":0}}
            """.utf8).write(to: cache)
        let transport = StockTransport()
        let service = service(transport)
        let before = await service.snapshot()
        XCTAssertEqual(before.lookup(StockFixtures.ticker("$MBS")).outcome, .pending)
        XCTAssertEqual(before.lookup(StockFixtures.ticker("$MBS.US")).quote?.price, 8.5)
        XCTAssertEqual(before.markets, ["AMD": .unitedStates])
        try await refresh(service, "$MBS")
        let symbols = await transport.symbols
        XCTAssertEqual(symbols, ["vnd:MBS"])
        let price = await quote(service, "$MBS")?.price
        XCTAssertEqual(price, 14_500)
    }

    func testTheEarlierBuildsWaitStillHoldsYahooBack() async throws {
        let until = StockFixtures.now.timeIntervalSinceReferenceDate + 600
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"listings":{},"markets":{},"backoff":{"failures":1,"nextAttempt":\#(until)}}"#.utf8).write(to: cache)
        let transport = StockTransport()
        try await refresh(service(transport), "$FPT", "$MBS")
        let symbols = await transport.symbols
        XCTAssertEqual(symbols, ["vnd:MBS"])
    }

    // MARK: Back-off

    func testARefusalByOneSourceDoesNotStopTheOther() async throws {
        for (refused, tickers, others) in [
            ("vnd:FOX", ["$FOX.VN", "$MBS"], ["AAPL", "FPT.VN"]),
            ("AAPL", ["$AAPL", "$FPT"], ["vnd:FOX", "vnd:MBS"]),
        ] {
            try? FileManager.default.removeItem(at: folder)
            let transport = StockTransport([refused: .init(status: 429)])
            let first = service(transport)
            do {
                try await refresh(first, "$AAPL", "$FOX.VN", "$FPT", "$MBS")
                XCTFail("Expected a failure")
            } catch {
                XCTAssertTrue(error.localizedDescription.hasPrefix(refused == "AAPL" ? "Yahoo Finance: " : "VNDirect: "), error.localizedDescription)
            }
            var symbols = await transport.symbols
            XCTAssertEqual(symbols.sorted(), (others + [refused]).sorted(), "stops at the refusal, without trying \(tickers[1])")

            // The wait survives a relaunch, and the other source keeps its own rhythm.
            await transport.clear()
            clock.advance(599)
            try await refresh(service(transport), "$AAPL", "$FOX.VN", "$FPT", "$MBS")
            symbols = await transport.symbols
            XCTAssertEqual(symbols.sorted(), others.sorted())
            await transport.clear()
            clock.advance(1)
            _ = try? await refresh(service(transport), "$AAPL", "$FOX.VN", "$FPT", "$MBS")
            symbols = await transport.symbols
            XCTAssertEqual(symbols, [refused])
            // A second refusal in a row waits 20 minutes.
            await transport.clear()
            clock.advance(1_199)
            _ = try? await refresh(service(transport), tickers[0])
            symbols = await transport.symbols
            XCTAssertEqual(symbols, [])
        }
    }

    func testABodyThatIsNotPricesBacksOff() async throws {
        let transport = StockTransport(["vnd:MBS": .init(body: "<html>blocked</html>")])
        let service = service(transport)
        _ = try? await refresh(service, "$MBS")
        clock.advance(599)
        try await refresh(service, "$MBS")
        let symbols = await transport.symbols
        XCTAssertEqual(symbols, ["vnd:MBS"])
        let outcome = await service.snapshot().lookup(StockFixtures.ticker("$MBS")).outcome
        XCTAssertEqual(outcome, .pending)
    }

    // MARK: Quotes

    func testPricesAreInThousandsOfDong() throws {
        let fox = try XCTUnwrap(decode(StockFixtures.recordedVNDirect["FOX"]!))
        XCTAssertEqual(fox.price, 47_000)
        XCTAssertEqual(fox.currencyCode, "VND")
        XCTAssertEqual(fox.exchange, "UPCoM")
        XCTAssertEqual(fox.company, "FPT Telecom Joint Stock Company")
        for (close, price) in [("47.9", "47900"), ("0.7", "700"), ("2.2", "2200"), ("8.11", "8110"), ("1234.55", "1234550")] {
            let body = StockFixtures.recordedVNDirect["FOX"]!.replacingOccurrences(of: "\"close\":47.0", with: "\"close\":\(close)")
            XCTAssertEqual(try decode(body)?.price, CoinFixtures.decimal(price))
        }
    }

    func testTimesAreVietnamTime() throws {
        // 2026-12-18 11:23:36 at +07:00
        XCTAssertEqual(try decode(StockFixtures.recordedVNDirect["FOX"]!)?.asOf, Date(timeIntervalSince1970: 1_797_567_816))
    }

    func testADayWithoutATradeFallsBackToTheLastRealPrice() throws {
        let yesterday = #"{"code":"FOX","date":"2026-12-17","time":"15:12:04","floor":"UPCOM","close":47.2,"nmVolume":38588.0}"#
        XCTAssertEqual(try decode(StockFixtures.rows(StockFixtures.untradedFOX, yesterday))?.price, 47_200)
        for close in ["0", "0.0", "null", "-1", "\"47\""] {
            let today = #"{"code":"FOX","date":"2026-12-18","time":"09:00:00","floor":"UPCOM","close":\#(close),"nmVolume":5}"#
            XCTAssertEqual(try decode(StockFixtures.rows(today, yesterday))?.price, 47_200, close)
            XCTAssertNil(try decode(StockFixtures.rows(today)), close)
        }
        XCTAssertNil(try decode(StockFixtures.rows(StockFixtures.untradedFOX)))
    }

    func testUnusableAnswers() throws {
        XCTAssertNil(try decode(StockFixtures.rows()), "an unknown code gives an empty list")
        XCTAssertNil(try decode(StockFixtures.recordedVNDirect["MBS"]!), "another symbol")
        let fox = StockFixtures.recordedVNDirect["FOX"]!
        XCTAssertNil(try decode(fox.replacingOccurrences(of: "2026-12-18", with: "2026-12-20")), "from the future")
        XCTAssertNil(try decode(fox.replacingOccurrences(of: "2026-12-18", with: "18/12/2026")))
        XCTAssertNil(try decode(fox.replacingOccurrences(of: "11:23:36", with: "noon")))
        XCTAssertThrowsError(try decode("{}"))
        XCTAssertThrowsError(try decode("<html>"))
    }

    func testAStockWithoutATradeForAMonthIsBlank() async throws {
        let transport = StockTransport(["vnd:BAX": .init(body: StockFixtures.recordedVNDirect["BAX"]!.replacingOccurrences(of: "2026-12-16", with: "2026-11-16"))])
        let service = service(transport)
        try await refresh(service, "$BAX.VN")
        let outcome = await service.snapshot().lookup(StockFixtures.ticker("$BAX.VN")).outcome
        XCTAssertEqual(outcome, .unlisted)
    }

    func testOfflineStartUsesTheCache() async throws {
        try await refresh(service(StockTransport()), "$MBS")
        clock.advance(86_400)
        let offline = service(StockTransport(["vnd:MBS": .init(error: URLError(.notConnectedToInternet))]))
        _ = try? await refresh(offline, "$MBS")
        let price = await quote(offline, "$MBS")?.price
        XCTAssertEqual(price, 14_500)
    }
}
