import AppKit
import TallyEngine
import XCTest

/// The footer's Rates and Prices button: which icon it shows, what its tooltip says, which status lines its
/// popover lists, and when CoinGecko's credit stays beside it. `MarketStatusFooterTests` draws it. The statuses come from the engine's own
/// services, fed from files on disk, so they are the ones the app would show.
@MainActor
final class MarketStatusSummaryTests: XCTestCase {
    private var root: URL!
    /// Midnight UTC on the day the sample rate table is dated.
    private let tableDay = Date(timeIntervalSince1970: 1_797_897_600)  // 2026-12-22
    private var morning: Date { tableDay.addingTimeInterval(3 * 3600) }

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "MarketStatusSummaryTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: Nothing but currency rates

    func testANoteWithoutMarketDataShowsOnlyTheRatesLine() async throws {
        let status = MarketStatusSummary(rates: try await rates(.current))
        XCTAssertEqual(status.rows.map(\.source), [.rates])
        XCTAssertEqual(status.rows[0].title, "Currency rates · \(day(2026, 12, 22))")
        XCTAssertEqual(status.rows[0].symbol, "arrow.left.arrow.right")
        XCTAssertEqual(status.rows[0].help, "Currency rate status")
        XCTAssertFalse(status.needsAttention)
        XCTAssertEqual(status.symbol, MarketStatusSummary.calmSymbol)
        XCTAssertEqual(status.summary, "Currency rates are current")
        XCTAssertFalse(status.showsCoinGeckoCredit)
        XCTAssertEqual(status.coinHint, "Coin prices load when the open note uses a coin, such as 0.5 BTC.")
    }

    func testCachedRatesAreCurrentButStaleAndFallbackRatesWarn() async throws {
        let cached = MarketStatusSummary(rates: try await rates(.cached))
        XCTAssertEqual(cached.rows[0].title, "Cached rates · \(day(2026, 12, 22))")
        XCTAssertEqual(cached.symbol, MarketStatusSummary.calmSymbol)

        let stale = MarketStatusSummary(rates: try await rates(.stale))
        XCTAssertEqual(stale.rows[0].title, "Stale rates · \(day(2026, 12, 17))")
        XCTAssertEqual(stale.rows[0].symbol, MarketStatusSummary.attentionSymbol)
        XCTAssertEqual(stale.symbol, MarketStatusSummary.attentionSymbol)
        XCTAssertEqual(stale.summary, "Currency rates are stale")

        let fallback = MarketStatusSummary(rates: try await rates(.fallback))
        XCTAssertEqual(fallback.rows[0].title, "Bundled fallback rates · \(day(2025, 1, 1))")
        XCTAssertEqual(fallback.symbol, MarketStatusSummary.attentionSymbol)
        XCTAssertEqual(fallback.summary, "Using bundled fallback rates")
    }

    func testTheFirstLoadWarnsUntilRatesArrive() {
        let loading = MarketStatusSummary(rates: nil, isRefreshingRates: true)
        XCTAssertEqual(loading.rows[0].title, "Loading currency rates")
        XCTAssertEqual(loading.rows[0].symbol, "arrow.clockwise")
        XCTAssertEqual(loading.rows[0].details.first, "Checking for updated rates…")
        XCTAssertEqual(loading.symbol, MarketStatusSummary.attentionSymbol)
        XCTAssertEqual(loading.summary, "Loading currency rates")
        // Before the first refresh has even started.
        XCTAssertEqual(MarketStatusSummary(rates: nil).summary, "Loading currency rates")
    }

    func testRefreshingKnownRatesStaysCalmAndAFailedRefreshOnlyShowsInTheDetails() async throws {
        let current = try await rates(.current)
        let refreshing = MarketStatusSummary(rates: current, isRefreshingRates: true)
        XCTAssertEqual(refreshing.rows[0].symbol, "arrow.clockwise")
        XCTAssertFalse(refreshing.needsAttention)

        let failed = MarketStatusSummary(rates: current, rateError: "The Internet connection appears to be offline.")
        XCTAssertEqual(failed.rows[0].details, [
            "Refresh failed. The Internet connection appears to be offline.",
            "Pairs missing from the downloaded table may use bundled fallback rates.",
        ])
        XCTAssertFalse(failed.needsAttention, "the rates on hand are still current")
        XCTAssertEqual(failed.summary, "Currency rates are current")

        // The state of the rates on hand is what warns, whether or not the refresh failed.
        for (state, summary) in [(RateState.stale, "Currency rates are stale"), (.fallback, "Using bundled fallback rates")] {
            let status = MarketStatusSummary(rates: try await rates(state), rateError: "Offline.")
            XCTAssertEqual(status.rows[0].details.first, "Refresh failed. Offline.")
            XCTAssertEqual(status.symbol, MarketStatusSummary.attentionSymbol)
            XCTAssertEqual(status.summary, summary)
        }
    }

    func testABundledPairWarnsEvenThoughTheTableIsCurrent() async throws {
        for state in [RateState.current, .cached] {
            let rates = try await rates(state)
            let one = MarketStatusSummary(rates: rates, usage: RateUsage(bundledPairs: ["GBP to USD"]))
            XCTAssertEqual(one.rows[0].title, rates.datedTitle, "the line still dates the table")
            XCTAssertEqual(one.rows[0].symbol, MarketStatusSummary.attentionSymbol)
            XCTAssertEqual(one.rows[0].details, [
                "Not in the downloaded table, so a bundled fallback rate is used: GBP to USD.",
                "Pairs missing from the downloaded table may use bundled fallback rates.",
            ])
            XCTAssertEqual(one.symbol, MarketStatusSummary.attentionSymbol)
            XCTAssertEqual(one.summary, "GBP to USD uses a bundled fallback rate")

            let two = MarketStatusSummary(rates: rates, usage: RateUsage(bundledPairs: ["GBP to USD", "JPY to VND"]))
            XCTAssertEqual(two.rows[0].details.first, "Not in the downloaded table, so a bundled fallback rate is used: GBP to USD, JPY to VND.")
            XCTAssertEqual(two.summary, "2 currency pairs use bundled fallback rates")
        }
        // Without any table, every pair is bundled, and the line already says so.
        let fallback = MarketStatusSummary(rates: try await rates(.fallback), usage: RateUsage(bundledPairs: ["GBP to USD"]))
        XCTAssertEqual(fallback.summary, "Using bundled fallback rates")
        XCTAssertEqual(fallback.rows[0].details, ["Pairs missing from the downloaded table may use bundled fallback rates."])
    }

    // MARK: Coins

    func testCoinsFromTheDailyTableHaveNoCredit() async throws {
        let snapshot = try await rateService(.current).snapshot()
        let fresh = snapshot.coinStatus(for: ["BTC"], now: tableDay.addingTimeInterval(30 * 60))
        let status = MarketStatusSummary(rates: RateSummary(snapshot: snapshot, now: morning), coins: fresh)
        XCTAssertEqual(status.rows.map(\.source), [.rates, .coins])
        XCTAssertEqual(status.rows[1].title, fresh.title)
        XCTAssertEqual(status.rows[1].title, "Coin prices · \(day(2026, 12, 22))")
        XCTAssertEqual(status.rows[1].symbol, "bitcoinsign.circle")
        XCTAssertEqual(status.rows[1].help, "Coin price status")
        XCTAssertFalse(status.showsCoinGeckoCredit)
        XCTAssertFalse(status.rows[1].showsCoinGeckoCredit)
        XCTAssertNil(status.coinHint)
        XCTAssertEqual(status.summary, "Rates and prices are current")

        let stale = MarketStatusSummary(
            rates: RateSummary(snapshot: snapshot, now: morning), coins: snapshot.coinStatus(for: ["BTC"], now: morning)
        )
        XCTAssertEqual(stale.rows[1].title, "Stale coin prices · \(day(2026, 12, 22))")
        XCTAssertEqual(stale.rows[1].symbol, MarketStatusSummary.attentionSymbol)
        XCTAssertEqual(stale.symbol, MarketStatusSummary.attentionSymbol)
        XCTAssertEqual(stale.summary, "Coin prices are stale")
        XCTAssertFalse(stale.showsCoinGeckoCredit)
    }

    func testCoinGeckoPricesKeepTheirCreditBesideTheButton() async throws {
        let snapshot = try await rateService(.current).snapshot()
            .with(coinPrices: ["BTC": CoinPrice(usd: 100_000, asOf: morning.addingTimeInterval(-60))])
        let coins = snapshot.coinStatus(for: ["BTC"], now: morning)
        let shown = RateUsage(usesCoinGecko: true)
        let status = MarketStatusSummary(rates: RateSummary(snapshot: snapshot, now: morning), usage: shown, coins: coins)
        XCTAssertTrue(coins.usesCoinGecko)
        XCTAssertTrue(status.showsCoinGeckoCredit, "the credit stays in the footer")
        XCTAssertTrue(status.rows[1].showsCoinGeckoCredit, "and beside the coin line in the popover")
        // Both credits follow the results on screen, not the prices at hand.
        XCTAssertTrue(MarketStatusSummary(rates: RateSummary(snapshot: snapshot, now: morning), usage: shown).showsCoinGeckoCredit)
        let unused = MarketStatusSummary(rates: RateSummary(snapshot: snapshot, now: morning), coins: coins)
        XCTAssertFalse(unused.showsCoinGeckoCredit)
        XCTAssertFalse(unused.rows[1].showsCoinGeckoCredit)
        XCTAssertEqual(status.rows[1].title, coins.title)
        XCTAssertFalse(status.needsAttention)

        // Stale CoinGecko prices are still CoinGecko's, so the credit stays while the button warns.
        let later = morning.addingTimeInterval(2 * 3600)
        let stale = MarketStatusSummary(
            rates: RateSummary(snapshot: snapshot, now: later), usage: shown, coins: snapshot.coinStatus(for: ["BTC"], now: later)
        )
        XCTAssertTrue(stale.showsCoinGeckoCredit)
        XCTAssertEqual(stale.summary, "Coin prices are stale")
    }

    func testMissingAndUnloadedCoinsWarn() async throws {
        let snapshot = try await rateService(.current).snapshot()
        let rates = RateSummary(snapshot: snapshot, now: morning)
        let missing = MarketStatusSummary(rates: rates, coins: snapshot.coinStatus(for: ["BTC", "PEPE"], now: tableDay.addingTimeInterval(60)))
        XCTAssertEqual(missing.rows[1].symbol, MarketStatusSummary.attentionSymbol)
        XCTAssertEqual(missing.rows[1].help, "No price for PEPE")
        XCTAssertEqual(missing.rows[1].details, ["No price for PEPE"])
        XCTAssertEqual(missing.summary, "No price for PEPE")

        let none = MarketStatusSummary(rates: rates, coins: snapshot.coinStatus(for: ["PEPE"], now: morning), coinError: "Timed out.")
        XCTAssertEqual(none.rows[1].title, "No coin prices yet")
        XCTAssertEqual(none.rows[1].details, ["Coin refresh failed. Timed out.", "No price for PEPE"])
        XCTAssertEqual(none.summary, "No coin prices yet")
    }

    func testAFailedRefreshWithFreshPricesOnlyShowsInTheDetails() async throws {
        let snapshot = try await rateService(.current).snapshot()
        let symbols = TallyParser().marketSymbols(in: "0.5 BTC\n100 $FPT\n2 chỉ vàng")
        let now = morning.addingTimeInterval(60)
        let status = MarketStatusSummary(
            rates: RateSummary(snapshot: snapshot, now: now),
            coins: snapshot.coinStatus(for: ["BTC"], now: tableDay.addingTimeInterval(60)), coinError: "Timed out.",
            stocks: try await stockSnapshot().status(for: symbols.tickers, now: now), stockError: "Yahoo Finance: Timed out.",
            gold: try await goldSnapshot(board: morning).status(for: symbols.gold, now: now), goldError: "Timed out."
        )
        XCTAssertEqual(status.rows.dropFirst().map(\.details.first), [
            "Coin refresh failed. Timed out.", "Stock refresh failed. Yahoo Finance: Timed out.", "Gold refresh failed. Timed out.",
        ])
        XCTAssertEqual(status.rows.dropFirst().map(\.symbol), ["bitcoinsign.circle", "chart.line.uptrend.xyaxis", "scalemass"])
        XCTAssertFalse(status.needsAttention)
        XCTAssertEqual(status.summary, "Rates and prices are current")
    }

    // MARK: Stocks

    func testStockLinesKeepTheirWordsAndWarnWhenStaleOrMissing() async throws {
        let rates = try await rates(.current)
        let stocks = try await stockSnapshot()
        let tickers = TallyParser().marketSymbols(in: "100 $FPT\n10 $AAPL").tickers

        let fresh = stocks.status(for: tickers, now: morning.addingTimeInterval(60))
        let current = MarketStatusSummary(rates: rates, stocks: fresh)
        XCTAssertEqual(current.rows.map(\.source), [.rates, .stocks])
        XCTAssertEqual(current.rows[1].title, "\(fresh.title) · \(fresh.credit)")
        XCTAssertTrue(current.rows[1].title.hasSuffix(" · Yahoo Finance, may be delayed"), current.rows[1].title)
        XCTAssertEqual(current.rows[1].symbol, "chart.line.uptrend.xyaxis")
        XCTAssertEqual(current.rows[1].help, "Stock price status")
        XCTAssertEqual(current.rows[1].details.last?.hasPrefix("Stocks on HNX and UPCoM come from VNDirect"), true)
        XCTAssertFalse(current.needsAttention)

        let stale = MarketStatusSummary(rates: rates, stocks: stocks.status(for: tickers, now: morning.addingTimeInterval(2 * 3600)))
        XCTAssertTrue(stale.rows[1].title.hasPrefix("Stale stock prices · "))
        XCTAssertEqual(stale.summary, "Stock prices are stale")

        let withUnknown = TallyParser().marketSymbols(in: "100 $FPT\n10 $MSFT").tickers
        let missing = MarketStatusSummary(rates: rates, stocks: stocks.status(for: withUnknown, now: morning.addingTimeInterval(60)))
        XCTAssertEqual(missing.rows[1].symbol, MarketStatusSummary.attentionSymbol)
        XCTAssertEqual(missing.summary, "No price for $MSFT")

        let none = MarketStatusSummary(rates: rates, stocks: StockSnapshot().status(for: tickers))
        XCTAssertTrue(none.rows[1].title.hasPrefix("No stock prices yet · "), none.rows[1].title)
        XCTAssertEqual(none.summary, "No stock prices yet")
    }

    // MARK: Gold

    func testGoldLinesKeepTheirWordsAndWarnForAnOldBoard() async throws {
        let rates = try await rates(.current)
        let types = TallyParser().marketSymbols(in: "2 chỉ vàng").gold

        let fresh = try await goldSnapshot(board: morning).status(for: types, now: morning.addingTimeInterval(60))
        let current = MarketStatusSummary(rates: rates, gold: fresh)
        XCTAssertEqual(current.rows.map(\.source), [.rates, .gold])
        XCTAssertEqual(current.rows[1].title, "\(fresh.title) · \(fresh.credit)")
        XCTAssertTrue(current.rows[1].title.hasSuffix(" · PNJ, unofficial"), current.rows[1].title)
        XCTAssertEqual(current.rows[1].symbol, "scalemass")
        XCTAssertEqual(current.rows[1].help, "Gold price status")
        XCTAssertFalse(current.needsAttention)

        let stale = MarketStatusSummary(
            rates: rates, gold: try await goldSnapshot(board: morning).status(for: types, now: morning.addingTimeInterval(2 * 3600))
        )
        XCTAssertEqual(stale.summary, "Gold prices are stale")

        let oldBoard = try await goldSnapshot(board: morning.addingTimeInterval(-2 * 86_400)).status(for: types, now: morning.addingTimeInterval(60))
        let old = MarketStatusSummary(rates: rates, gold: oldBoard)
        XCTAssertTrue(old.rows[1].title.contains(" · board 2 days old · "), old.rows[1].title)
        XCTAssertEqual(old.rows[1].symbol, MarketStatusSummary.attentionSymbol)
        XCTAssertEqual(old.rows[1].help, "The price board was last updated 2 days ago")
        XCTAssertEqual(old.summary, "The gold price board is 2 days old")
        XCTAssertEqual(MarketStatusSummary(rates: rates, gold: oldBoard, goldError: "Timed out.").summary, "The gold price board is 2 days old")

        let none = MarketStatusSummary(rates: rates, gold: GoldSnapshot().status(for: types))
        XCTAssertEqual(none.summary, "No gold prices yet")
    }

    // MARK: Several at once

    func testEverythingCurrentListsFourRowsInOrderWithACalmIcon() async throws {
        let all = try await everything(at: morning.addingTimeInterval(60))
        XCTAssertEqual(all.rows.map(\.source), [.rates, .coins, .stocks, .gold])
        XCTAssertEqual(all.symbol, MarketStatusSummary.calmSymbol)
        XCTAssertEqual(all.summary, "Rates and prices are current")
        XCTAssertTrue(all.showsCoinGeckoCredit)
        XCTAssertNil(all.coinHint)
    }

    func testSeveralSourcesNeedingAttentionAreCounted() async throws {
        let later = try await everything(at: morning.addingTimeInterval(2 * 3600))
        XCTAssertEqual(later.rows.compactMap(\.attention), ["Coin prices are stale", "Stock prices are stale", "Gold prices are stale"])
        XCTAssertEqual(later.symbol, MarketStatusSummary.attentionSymbol)
        XCTAssertEqual(later.summary, "3 price sources need attention")

        let two = MarketStatusSummary(rows: [
            MarketStatusSummary.Row(rates: nil, isRefreshing: false, error: nil),
            later.rows[2],
        ])
        XCTAssertEqual(two.summary, "2 price sources need attention")
    }

    func testTheButtonTakesItsIconAndWordsFromTheStatuses() async throws {
        let calm = try await everything(at: morning.addingTimeInterval(60))
        XCTAssertEqual(calm.button, .init(label: "Rates and prices", symbol: "clock", summary: "Rates and prices are current"))
        let warning = MarketStatusSummary(rates: try await rates(.stale))
        XCTAssertEqual(
            warning.button, .init(label: "Rates and prices", symbol: "clock.badge.exclamationmark", summary: "Currency rates are stale")
        )
        XCTAssertEqual(MarketStatusSummary.label, "Rates and prices")
        XCTAssertEqual(MarketStatusSummary.attentionSymbol, "clock.badge.exclamationmark")
        XCTAssertNotNil(NSImage(systemSymbolName: MarketStatusSummary.calmSymbol, accessibilityDescription: nil))
        XCTAssertNotNil(NSImage(systemSymbolName: MarketStatusSummary.attentionSymbol, accessibilityDescription: nil))
    }

    // MARK: Fixtures

    /// A UTC day as the status lines write it, in this Mac's own format.
    private func day(_ year: Int, _ month: Int, _ day: Int) -> String {
        let date = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: .gmt, year: year, month: month, day: day).date!
        return date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: .gmt))
    }

    private enum RateState { case current, cached, stale, fallback }

    private func rateService(_ state: RateState) async throws -> CurrencyRateService {
        let cache = root.appending(path: "exchange-rates-\(UUID().uuidString).json")
        let day = state == .stale ? "2026-12-17" : "2026-12-22"
        let table = #"{"date":"\#(day)","usd":{"usd":1,"vnd":25000,"eur":0.95,"btc":0.00001}}"#
        if state == .cached || state == .stale { try Data(table.utf8).write(to: cache) }
        let service = CurrencyRateService(cacheURL: cache, transport: { request in
            guard state == .current else { throw URLError(.notConnectedToInternet) }
            return (Data(table.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        })
        if state == .current { try await service.refresh() }
        return service
    }

    private func rates(_ state: RateState) async throws -> RateSummary {
        RateSummary(snapshot: await (try rateService(state)).snapshot(), now: morning)
    }

    private func stockSnapshot() async throws -> StockSnapshot {
        let date = morning.timeIntervalSinceReferenceDate
        func listing(_ price: Int, _ currency: String, _ exchange: String) -> [String: Any] {
            ["checked": date, "isUnlisted": false, "quote": [
                "price": price, "currencyCode": currency, "company": "Example", "exchange": exchange, "asOf": date, "fetched": date,
            ] as [String: Any]]
        }
        let cache: [String: Any] = [
            "listings": ["FPT.VN": listing(100_000, "VND", "HOSE"), "AAPL.US": listing(200, "USD", "NasdaqGS")],
            "markets": ["FPT": "VN", "AAPL": "US"],
        ]
        let url = root.appending(path: "stock-prices-\(UUID().uuidString).json")
        try JSONSerialization.data(withJSONObject: cache).write(to: url)
        return await StockPriceService(cacheURL: url).snapshot()
    }

    private func goldSnapshot(board: Date) async throws -> GoldSnapshot {
        let fetched = morning.timeIntervalSinceReferenceDate
        let cache: [String: Any] = [
            "quotes": ["SJC": [
                "type": "SJC", "product": "Vàng miếng SJC 999.9", "buy": 131_000_000, "sell": 135_000_000, "source": "PNJ",
                "asOf": board.timeIntervalSinceReferenceDate, "timeKind": "board",
                "boardTime": board.timeIntervalSinceReferenceDate, "fetched": fetched,
            ] as [String: Any]],
            "schedules": [String: Any](),
        ]
        let url = root.appending(path: "gold-prices-\(UUID().uuidString).json")
        try JSONSerialization.data(withJSONObject: cache).write(to: url)
        return await GoldPriceService(cacheURL: url).snapshot()
    }

    /// A note with rates, a CoinGecko coin, two stocks and gold, all fetched at `morning`, as seen at `now`.
    private func everything(at now: Date) async throws -> MarketStatusSummary {
        let snapshot = try await rateService(.current).snapshot()
            .with(coinPrices: ["BTC": CoinPrice(usd: 100_000, asOf: morning)])
        let symbols = TallyParser().marketSymbols(in: "0.5 BTC\n100 $FPT\n10 $AAPL\n2 chỉ vàng")
        return MarketStatusSummary(
            rates: RateSummary(snapshot: snapshot, now: now), usage: RateUsage(usesCoinGecko: true),
            coins: snapshot.coinStatus(for: symbols.coins, now: now),
            stocks: try await stockSnapshot().status(for: symbols.tickers, now: now),
            gold: try await goldSnapshot(board: morning).status(for: symbols.gold, now: now)
        )
    }
}
