import Foundation
import XCTest
@testable import TallyEngine

final class StockPriceTests: XCTestCase {
    private var folder: URL!
    private let clock = TestClock(StockFixtures.now)

    override func setUp() { folder = StockFixtures.temporaryFolder() }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func service(_ transport: StockTransport) -> StockPriceService {
        StockPriceService(
            cacheURL: folder.appending(path: "stock-prices.json"), now: { [clock] in clock.now },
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

    // MARK: Requests

    func testRequestSendsOnlyTheTicker() async throws {
        let transport = StockTransport()
        try await refresh(service(transport), "$BRK-B")
        let requests = await transport.requests
        XCTAssertEqual(requests.map { $0.url!.absoluteString },
                       ["https://query1.finance.yahoo.com/v8/finance/chart/BRK-B?range=1d&interval=1d"])
        XCTAssertEqual(requests[0].allHTTPHeaderFields, [
            "User-Agent": "CurrencyClient/1.0", "Accept-Language": "en", "Accept": "application/json",
        ])
        XCTAssertFalse(requests[0].httpShouldHandleCookies)
    }

    func testNoRequestWhileInactiveOrWithoutTickers() async throws {
        let transport = StockTransport()
        let service = service(transport)
        try await service.refresh(for: [StockFixtures.ticker("$FPT")], isActive: false)
        try await service.refresh(for: [], isActive: true)
        let symbols = await transport.symbols
        XCTAssertEqual(symbols, [])
    }

    func testEachTickerRefreshesAtMostEveryFiveMinutes() async throws {
        let transport = StockTransport()
        let first = service(transport)
        try await refresh(first, "$FPT")
        clock.advance(200)
        try await refresh(first, "$FPT", "$HPG") // a new ticker does not wait for the old one
        try await refresh(service(transport), "$FPT", "$HPG") // nor does a relaunch start over
        var symbols = await transport.symbols
        XCTAssertEqual(symbols, ["FPT.VN", "HPG.VN"])
        clock.advance(100)
        try await refresh(first, "$FPT", "$FPT.VN", "$HPG") // one listing, however it is spelled
        symbols = await transport.symbols
        XCTAssertEqual(symbols, ["FPT.VN", "HPG.VN", "FPT.VN"])
    }

    func testOverlappingRefreshesDoNotRepeatARequest() async throws {
        let transport = StockTransport()
        let service = service(transport)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for ticker in ["$AMD", "$FPT", "$AMD", "$AAPL", "$FPT"] {
                group.addTask { try await service.refresh(for: [StockFixtures.ticker(ticker)], isActive: true) }
            }
            try await group.waitForAll()
        }
        let symbols = await transport.symbols
        XCTAssertEqual(symbols.sorted(), ["AAPL", "AMD", "AMD.VN", "FPT.VN"])
        let amd = await quote(service, "$AMD")
        XCTAssertEqual(amd?.currencyCode, "USD")
    }

    // MARK: Markets

    func testMarketResolution() async throws {
        let transport = StockTransport()
        let service = service(transport)
        for (ticker, asked, currency) in [
            ("$FPT", ["FPT.VN"], "VND"),
            ("$AMD", ["AMD.VN", "AMD"], "USD"), // three characters, not listed in Vietnam
            ("$AAPL", ["AAPL"], "USD"),
            ("$VNM", ["VNM.VN"], "VND"), // live in both: Vietnam wins
            ("$VNM.US", ["VNM"], "USD"),
            ("$BRK-B", ["BRK-B"], "USD"),
        ] {
            await transport.clear()
            try await refresh(service, ticker)
            let symbols = await transport.symbols
            XCTAssertEqual(symbols, asked, ticker)
            let code = await quote(service, ticker)?.currencyCode
            XCTAssertEqual(code, currency, ticker)
        }
    }

    func testListingWithoutARecentTradeCountsAsNotListed() async throws {
        let monthAgo = StockFixtures.now.timeIntervalSince1970 - 30 * 86_400
        let dead = StockFixtures.recorded["HPG.VN"]!.replacingOccurrences(of: "HPG.VN", with: "AMD.VN")
            .replacingOccurrences(of: "1797566545", with: String(Int(monthAgo - 60)))
        let transport = StockTransport(["AMD.VN": .init(body: dead), "FPT.VN": .init(body: StockFixtures.fpt(time: monthAgo + 60))])
        let service = service(transport)
        try await refresh(service, "$AMD", "$AMD.VN", "$FPT")
        let resolved = await quote(service, "$AMD")
        let explicit = await quote(service, "$AMD.VN")
        let recent = await quote(service, "$FPT")
        XCTAssertEqual(resolved?.company, "Advanced Micro Devices, Inc.")
        XCTAssertNil(explicit)
        XCTAssertEqual(recent?.price, 47_900)
    }

    func testTheMarketNeverFlips() async throws {
        let transport = StockTransport(["VNM.VN": .init(status: 404, body: StockFixtures.notFound)])
        let american = service(transport)
        try await refresh(american, "$VNM")
        var code = await quote(american, "$VNM")?.currencyCode
        XCTAssertEqual(code, "USD")

        // Vietnam lists it later: the remembered market stays, even after a relaunch.
        await transport.set("VNM.VN", .init(body: StockFixtures.recorded["VNM.VN"]!))
        clock.advance(3 * 86_400)
        let relaunched = service(transport)
        await transport.clear()
        try await refresh(relaunched, "$VNM")
        code = await quote(relaunched, "$VNM")?.currencyCode
        XCTAssertEqual(code, "USD")
        let symbols = await transport.symbols
        XCTAssertEqual(symbols, ["VNM"])
    }

    func testAMissingAnswerKeepsTheLastQuoteInsteadOfTryingTheOtherMarket() async throws {
        let transport = StockTransport()
        let service = service(transport)
        try await refresh(service, "$VNM")
        await transport.set("VNM.VN", .init(status: 404, body: StockFixtures.notFound))
        clock.advance(301)
        try await refresh(service, "$VNM")
        var kept = await quote(service, "$VNM")
        XCTAssertEqual(kept?.price, 52_900)
        clock.advance(31 * 86_400)
        try await refresh(service, "$VNM")
        kept = await quote(service, "$VNM")
        XCTAssertNil(kept, "A listing without trades for 30 days ends blank, not as the US fund")
        let symbols = await transport.symbols
        XCTAssertEqual(symbols, ["VNM.VN", "VNM.VN", "VNM.VN"])
    }

    /// A failed Vietnamese lookup says nothing about the listing, so the US must not be tried.
    func testAFailureNeverPicksTheOtherMarket() async throws {
        let transport = StockTransport(["VNM.VN": .init(error: URLError(.timedOut))])
        let service = service(transport)
        _ = try? await refresh(service, "$VNM")
        let symbols = await transport.symbols
        XCTAssertEqual(symbols, ["VNM.VN"])
        let lookup = await service.snapshot().lookup(StockFixtures.ticker("$VNM"))
        XCTAssertEqual(lookup.outcome, .pending)
        await transport.set("VNM.VN", .init(body: StockFixtures.recorded["VNM.VN"]!))
        clock.advance(600)
        try await refresh(service, "$VNM")
        let code = await quote(service, "$VNM")?.currencyCode
        XCTAssertEqual(code, "VND")
    }

    func testUnknownTickersAreRememberedForADay() async throws {
        let transport = StockTransport()
        let service = service(transport)
        try await refresh(service, "$ZZZ")
        let outcome = await service.snapshot().lookup(StockFixtures.ticker("$ZZZ")).outcome
        XCTAssertEqual(outcome, .unlisted)
        clock.advance(86_399)
        try await refresh(service, "$ZZZ")
        var symbols = await transport.symbols
        XCTAssertEqual(symbols, ["ZZZ.VN", "ZZZ"])
        clock.advance(1)
        try await refresh(service, "$ZZZ")
        symbols = await transport.symbols
        XCTAssertEqual(symbols, ["ZZZ.VN", "ZZZ", "ZZZ.VN", "ZZZ"])
    }

    // MARK: Back-off

    func testBlocksAndErrorsStopTheBatchAndBackOff() async throws {
        for reply in [StockTransport.Reply(status: 401), .init(status: 403), .init(status: 429), .init(status: 500),
                      .init(body: "<html>consent</html>"), .init(error: URLError(.notConnectedToInternet))] {
            try? FileManager.default.removeItem(at: folder)
            let transport = StockTransport(["AAPL": reply])
            let service = service(transport)
            do {
                try await refresh(service, "$AAPL", "$FPT", "$HPG")
                XCTFail("Expected a failure for \(reply)")
            } catch {}
            clock.advance(599)
            try await refresh(service, "$AAPL", "$FPT", "$HPG")
            var symbols = await transport.symbols
            XCTAssertEqual(symbols, ["AAPL"])
            await transport.set("AAPL", .init(body: StockFixtures.recorded["AAPL"]!))
            clock.advance(1)
            try await refresh(service, "$AAPL", "$FPT", "$HPG")
            symbols = await transport.symbols
            XCTAssertEqual(symbols, ["AAPL", "AAPL", "FPT.VN", "HPG.VN"])
        }
    }

    // MARK: Quotes

    func testUnusableQuotesAreNotPrices() throws {
        func decode(_ body: String) throws -> StockQuote? {
            try YahooFinance.decode(Data(body.utf8), symbol: "FPT.VN", now: StockFixtures.now)
        }
        XCTAssertEqual(try decode(StockFixtures.fpt())?.price, 47_900)
        for price in ["0", "-5", "null", "\"47900\"", "1e999"] {
            XCTAssertNil(try decode(StockFixtures.fpt(price: price)), price)
        }
        XCTAssertNil(try decode(StockFixtures.recorded["PVS"]!))
        XCTAssertNil(try decode(StockFixtures.recorded["HPG.VN"]!), "another symbol")
        XCTAssertNil(try decode(StockFixtures.fpt().replacingOccurrences(of: "\"VND\"", with: "\"GBp\"")), "pence are not pounds")
        XCTAssertNil(try decode(StockFixtures.fpt().replacingOccurrences(of: "EQUITY", with: "CRYPTOCURRENCY")))
        XCTAssertNil(try decode(StockFixtures.fpt(time: StockFixtures.now.timeIntervalSince1970 + 2 * 86_400)), "from the future")
        XCTAssertNil(try decode(StockFixtures.notFound))
        XCTAssertThrowsError(try decode("{}"))
        XCTAssertThrowsError(try decode("<html>"))
    }

    // MARK: Offline and status

    func testOfflineStartUsesTheCache() async throws {
        try await refresh(service(StockTransport()), "$FPT", "$AMD", "$ZZZ")
        clock.advance(2 * 86_400)
        let offline = service(StockTransport(["FPT.VN": .init(error: URLError(.notConnectedToInternet)),
                                              "AMD": .init(error: URLError(.notConnectedToInternet))]))
        _ = try? await refresh(offline, "$FPT", "$AMD")
        let snapshot = await offline.snapshot()
        XCTAssertEqual(snapshot.lookup(StockFixtures.ticker("$FPT")).quote?.price, 47_900)
        XCTAssertEqual(snapshot.lookup(StockFixtures.ticker("$AMD")).quote?.exchange, "NasdaqGS")
        XCTAssertTrue(snapshot.status(for: [StockFixtures.ticker("$FPT")], now: clock.now).isStale)
    }

    func testStatusReportsTheOldestFetchInUse() async throws {
        let service = service(StockTransport())
        try await refresh(service, "$FPT")
        clock.advance(1_800)
        try await refresh(service, "$AAPL")
        let snapshot = await service.snapshot()
        let status = snapshot.status(for: ["$FPT", "$AAPL", "$NEWCO"].reduce(into: []) { $0.insert(StockFixtures.ticker($1)) }, now: clock.now)
        XCTAssertEqual(status.updated, StockFixtures.now)
        XCTAssertFalse(status.isStale)
        XCTAssertEqual(status.missing, ["$NEWCO"])
        XCTAssertEqual(status.sources, [.yahoo])
        XCTAssertTrue(snapshot.status(for: [StockFixtures.ticker("$FPT")], now: clock.now.addingTimeInterval(1_801)).isStale)
    }
}
