import TallyEngine
import XCTest

/// Which rates and prices each note's results used, line by line. The daily table has dollars, euros, dong and
/// bitcoin; CoinGecko has ether; pounds and yen come from the bundled table; TON has no price at all.
final class RateUsageTests: XCTestCase {
    private let market = FakeMarket()
    private var root: URL!
    private var services: TallyEditor.Services!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appending(path: "RateUsageTests-\(UUID().uuidString)")
        let market = market
        let rates = CurrencyRateService(cacheURL: root.appending(path: "rates.json"), now: { market.now }, transport: { request in
            market.answer(to: request, #"{"date":"2026-12-22","usd":{"usd":1,"vnd":25000,"eur":0.5,"btc":0.00001}}"#)
        })
        try await rates.refresh()
        let stocks = StockPriceService(cacheURL: root.appending(path: "stocks.json"), now: { market.now }, yahoo: market.yahoo, vndirect: market.vndirect)
        try await stocks.refresh(for: TallyParser().marketSymbols(in: "1 $AAPL").tickers, isActive: true)
        let gold = GoldPriceService(cacheURL: root.appending(path: "gold.json"), now: { market.now }, sources: [market.gold])
        try await gold.refresh(for: [.sjcBar, .ring], isActive: true)
        services = TallyServices.make(
            snapshot: await rates.snapshot().with(coinPrices: ["ETH": CoinPrice(usd: 4_000, asOf: market.now)]),
            stocks: await stocks.snapshot(), gold: await gold.snapshot(), precision: 2, numberLocale: Locale(identifier: "en_US")
        )
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: root) }

    private func usage(_ note: String) throws -> RateUsage {
        let lines = try services.evaluator.evaluate(note, context: services.context)
        let presentation = try EditorPresentation(results: lines, formatter: services.formatter, locale: Locale(identifier: "en_US"))
        return RateUsage(of: lines, shownBy: presentation, rates: services.context.exchangeRates)
    }

    private func symbols(_ coins: Set<String> = [], tickers note: String = "", gold: Set<GoldType> = []) -> MarketSymbols {
        MarketSymbols(coins: coins, tickers: TallyParser().marketSymbols(in: note).tickers, gold: gold)
    }

    func testAResultCountsForTheRatesItsLineUsed() throws {
        XCTAssertEqual(try usage("1 + 2\n20 USD to EUR"), RateUsage())
        XCTAssertEqual(try usage("2 ETH to USD"), RateUsage(symbols: symbols(["ETH"]), usesCoinGecko: true))
        XCTAssertEqual(try usage("0.1 BTC to EUR"), RateUsage(symbols: symbols(["BTC"])), "the daily table's price needs no credit")
        XCTAssertEqual(try usage("0.1 BTC to ETH"), RateUsage(symbols: symbols(["BTC", "ETH"]), usesCoinGecko: true))
        XCTAssertEqual(
            try usage("100 JPY to VND\n1 GBP to USD\n5 GBP to USD\n1 EUR to USD").bundledPairs, ["JPY to VND", "GBP to USD"],
            "each pair once, in the order used"
        )
        XCTAssertEqual(try usage("1 $AAPL\n2 chỉ vàng"), RateUsage(symbols: symbols(tickers: "1 $AAPL", gold: [.sjcBar])))
    }

    func testAWrongLineCountsForNothingWhateverTheOthersShow() throws {
        let wrong = "(1 GBP to USD) + 5 kg\n(2 ETH to USD) + 5 kg\n(1 $AAPL) + 5 kg\n(1 chỉ vàng) + 5 kg\nNote: (2 ETH to USD) + 5 kg"
        XCTAssertEqual(try usage(wrong), RateUsage())
        for (other, expected) in [
            ("1 + 2", RateUsage()),
            ("1 $AAPL", RateUsage(symbols: symbols(tickers: "1 $AAPL"))),
            ("0.1 BTC to USD", RateUsage(symbols: symbols(["BTC"]))),
            ("3 ETH to USD", RateUsage(symbols: symbols(["ETH"]), usesCoinGecko: true)),
            ("100 JPY to USD", RateUsage(bundledPairs: ["JPY to USD"])),
        ] {
            XCTAssertEqual(try usage("\(wrong)\n\(other)"), expected, other)
            XCTAssertEqual(try usage("\(other)\n\(wrong)"), expected, other)
        }
    }

    func testResultsWorkedOutFromOtherLinesAddNothingOfTheirOwn() throws {
        let used = RateUsage(symbols: symbols(["ETH"]), usesCoinGecko: true)
        XCTAssertEqual(try usage("price = 2 ETH to USD\nprice * 2\nline1 / 2\ntotal"), used)
        // The first line is wrong, so nothing below it has its rate.
        XCTAssertEqual(try usage("price = (2 ETH to USD) + 5 kg\nprice * 2\nline1 / 2\n7"), RateUsage())
    }

    func testAnAmountOfACoinUsesItWithoutAnyRate() throws {
        XCTAssertEqual(try usage("2 ETH"), RateUsage(symbols: symbols(["ETH"])), "no price is shown, so there is nobody to credit")
        XCTAssertEqual(try usage("2 ETH\n1 ETH to USD"), RateUsage(symbols: symbols(["ETH"]), usesCoinGecko: true))
    }

    func testALineThatWaitsForAPriceSaysForWhat() throws {
        XCTAssertEqual(try usage("1 TON to USD"), RateUsage(symbols: symbols(["TON"])))
        XCTAssertEqual(try usage("1 $MSFT"), RateUsage(symbols: symbols(tickers: "1 $MSFT")))
        // Ether has its price, but the line shows none, so there is nothing of CoinGecko's on screen.
        XCTAssertEqual(try usage("1 ETH to TON"), RateUsage(symbols: symbols(["ETH", "TON"])))
        XCTAssertEqual(try usage("1 USD to XAF"), RateUsage(), "no currency table has it, and none is awaited")
    }
}
