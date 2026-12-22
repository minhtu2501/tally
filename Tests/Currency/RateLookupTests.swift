import Foundation
import XCTest
@testable import TallyEngine

/// Each line lists the exchange rates its own calculation looked up, whatever became of the line.
final class RateLookupTests: XCTestCase {
    /// Each line as `USD>VND`, with `?` after a pair without a rate.
    private func pairs(_ document: String, snapshot: ExchangeRateSnapshot? = nil) throws -> [[String]] {
        try CoinFixtures.evaluate(document, snapshot: snapshot).map { line in
            line.rates.map { "\($0.source)>\($0.destination)\($0.rate == nil ? "?" : "")" }
        }
    }

    func testEachLineListsItsOwnRatesInOrder() throws {
        XCTAssertEqual(try pairs("""
            1 + 2
            20 USD to VND
            (1 EUR to USD) + (2 ETH to USD)
            # Trip
            5 USD
            0.5 BTC
            1 EUR to EUR
            10 km to m
            BTC to USD
            """), [[], ["USD>VND"], ["EUR>USD", "ETH>USD"], [], [], [], [], [], ["BTC>USD"]])
    }

    func testAFailedLineKeepsItsRatesToItself() throws {
        let lines = try CoinFixtures.evaluate("(2 ETH to USD) + 5 kg\n1 + 2\n(1 GBP to USD) + 5 kg\n3 EUR to USD")
        XCTAssertEqual(lines.map { $0.rates.map(\.source) }, [["ETH"], [], ["GBP"], ["EUR"]])
        guard case .error = lines[0].kind, case .error = lines[2].kind else { return XCTFail("both lines are wrong") }
        XCTAssertEqual(lines[2].rates[0].rate?.source, .fallback, "the daily table has no pounds")
        XCTAssertEqual(lines[3].rates[0].rate?.source, .cache)
    }

    func testALineThatUsesAnothersValueLooksUpNothing() throws {
        XCTAssertEqual(try pairs("""
            price = 2 ETH to USD
            price * 2
            prev + 1 USD
            line1 / 2
            total
            price to VND
            """), [["ETH>USD"], [], [], [], [], ["USD>VND"]])
    }

    func testAMissingRateIsListedWithoutOne() throws {
        let snapshot = CoinFixtures.snapshot(live: [:])
        XCTAssertEqual(try pairs("1 TON to USD\n2 ETH to TON\n1 USD to XAF\n1 ETH to USD", snapshot: snapshot), [
            ["TON>USD?"], ["ETH>TON?"], ["USD>XAF?"], ["ETH>USD"],
        ])
    }

    func testTheRateIsTheOneTheResultUsed() throws {
        struct Odd: ExchangeRateProviding {
            func rate(from source: String, to destination: String) -> ExchangeRate? {
                let multiplier: Decimal = switch source {
                case "EUR": 3
                case "GBP": 0
                default: .nan
                }
                return ExchangeRate(multiplier: multiplier, asOf: CoinFixtures.now, source: .refreshed)
            }
        }
        let base = AcceptanceEnvironment.context(units: TallyUnits(), dates: CalendarDateEvaluator())
        let context = EvaluationContext(units: base.units, exchangeRates: Odd(), dates: base.dates, clock: base.clock, timeZones: base.timeZones)
        let lines = try TallyEvaluator(parser: TallyParser()).evaluate("2 EUR to USD\n2 GBP to USD\n2 JPY to USD", context: context)
        XCTAssertEqual(lines[0].kind, .value(.money(6, currencyCode: "USD")))
        XCTAssertEqual(lines[0].rates, [RateLookup(
            source: "EUR", destination: "USD", rate: ExchangeRate(multiplier: 3, asOf: CoinFixtures.now, source: .refreshed)
        )])
        for line in lines[1...] {
            guard case .error = line.kind else { return XCTFail("no result without a usable rate") }
            XCTAssertEqual(line.rates.map(\.rate), [nil])
        }
    }

    func testGoldBoughtWithForeignMoneyListsItsRate() throws {
        let base = AcceptanceEnvironment.context(units: TallyUnits(), dates: CalendarDateEvaluator())
        let context = EvaluationContext(
            units: base.units, exchangeRates: CoinFixtures.snapshot(), dates: base.dates, clock: base.clock, timeZones: base.timeZones,
            gold: GoldFixtures.snapshot()
        )
        let lines = try TallyEvaluator(parser: TallyParser(locale: Locale(identifier: "en_US")))
            .evaluate("5000 USD sang chỉ vàng\n50000000 VND sang chỉ vàng", context: context)
        XCTAssertEqual(lines.map { $0.rates.map(\.destination) }, [["VND"], []])
        guard case .value = lines[0].kind, case .value = lines[1].kind else { return XCTFail("\(lines.map(\.kind))") }
    }
}
