import Foundation
import XCTest
@testable import TallyEngine

final class CoinNoteTests: XCTestCase {
    private let english = Locale(identifier: "en_US")
    private let vietnamese = Locale(identifier: "vi_VN")

    // MARK: Catalog

    func testCatalogSymbolsAndIDsAreUniqueAndCoverTheRequiredCoins() {
        let coins = CoinCatalog.coins
        XCTAssertEqual(Set(coins.map(\.symbol)).count, coins.count)
        XCTAssertEqual(Set(coins.map(\.coinGeckoID)).count, coins.count)
        XCTAssertGreaterThanOrEqual(coins.count, 50)
        for symbol in ["BTC", "ETH", "USDT", "USDC", "BNB", "SOL", "XRP", "DOGE", "ADA", "TRX", "TON", "SUI", "PEPE"] {
            XCTAssertTrue(CoinCatalog.isCoin(symbol), symbol)
        }
    }

    /// ISO codes and units win, so no listed coin may share a spelling with one.
    func testNoCoinSharesACodeWithACurrencyOrUnit() {
        let iso = Set(Locale.Currency.isoCurrencies.map(\.identifier))
        for coin in CoinCatalog.coins {
            XCTAssertFalse(iso.contains(coin.symbol), coin.symbol)
            XCTAssertNil(TallyUnits().unit(for: coin.symbol), coin.symbol)
        }
        XCTAssertFalse(CoinCatalog.isCoin("MNT"), "MNT is the Mongolian tugrik")
    }

    // MARK: Examples

    func testDocumentedExamples() throws {
        XCTAssertEqual(try CoinFixtures.display("0.5 BTC to VND\n2 ETH in USD\nBTC to USD\n100 USDT to VND"), [
            "581,503,000 ₫", "2,854.02 USD", "44,731 USD", "2,596,929.4 ₫",
        ])
        XCTAssertEqual(try CoinFixtures.display("vốn = 0,25 BTC\nvốn to VND\n1.000.000 vnd to BTC", locale: vietnamese), [
            "0,25 BTC", "290.751.500 ₫", "0,00085984 BTC",
        ])
    }

    func testSmallCoinAmountMatchesTheExactQuotient() throws {
        guard case let .value(.money(amount, code)) = try CoinFixtures.evaluate("1,000,000 vnd to BTC")[0].kind else {
            return XCTFail("Expected money")
        }
        XCTAssertEqual(code, "BTC")
        let expected = Decimal(1_000_000) / (Decimal(26_000) * Decimal(44_731))
        XCTAssertLessThan(abs(amount - expected), CoinFixtures.decimal("1e-30"))
    }

    func testArithmeticPercentagesVariablesAndTotals() throws {
        XCTAssertEqual(try CoinFixtures.display("""
            a = 0.5 BTC
            a + 0.25 BTC
            a + 10%
            20% of a
            a / 4
            2 * a
            a / 0.25 BTC
            prev

            1 ETH
            2 ETH
            total
            avg
            total to USD

            a + 1 ETH
            """), [
            "0.5 BTC", "0.75 BTC", "0.55 BTC", "0.1 BTC", "0.125 BTC", "1 BTC", "2", "2", "",
            "1 ETH", "2 ETH", "3 ETH", "1.5 ETH", "", "", "",
        ])
    }

    func testCoinToCoinAndScales() throws {
        XCTAssertEqual(try CoinFixtures.display("2 BTC to ETH\n2K DOGE to USD\n5SOL to USD"),
                       ["62.69192227 ETH", "91.58 USD", "277.85 USD"])
    }

    // MARK: Recognition

    func testCoinsAreUppercaseOnly() throws {
        for line in ["0.5 btc", "0.5 Btc to USD", "btc to USD", "100 USD to btc", "5 sol", "x = 100 USD\nx to eth"] {
            XCTAssertEqual(try CoinFixtures.display(line).last, "", line)
        }
    }

    func testUserVariablesWin() throws {
        XCTAssertEqual(try CoinFixtures.display("SOL = 5\nSOL * 2\nSOL to USD\n3 SOL\n100 USD to SOL\ntotal"),
                       ["5", "10", "", "", "", "15"])
        // A variable that holds the same coin does not hide the coin itself.
        XCTAssertEqual(try CoinFixtures.display("BTC = 0.5 BTC\nBTC to USD\n1 BTC to USD"),
                       ["0.5 BTC", "22,365.5 USD", "44,731 USD"])
    }

    /// Words that look like symbols, in places where a currency code cannot stand.
    func testProseThatLooksLikeSymbolsIsUnchanged() throws {
        let lines = [
            "LINK in bio", "SOL in the morning", "NEAR to me", "ADA to all", "LINK to try", "DOT", "SOL + 5",
            "TON of work", "SUI", "Mình mua SOL ở gần nhà", "3 NEAR me", "SOL: ánh nắng", "DOT DOT DOT",
            "LINK in All", "NEAR to kg", "time in SOL", "ADA", "OP = art", "# 5 BTC", "// 5 BTC",
        ]
        for line in lines {
            let result = try CoinFixtures.evaluate(line)[0]
            if case .value = result.kind { XCTFail("\(line) gave \(result.kind)") }
        }
        XCTAssertEqual(try CoinFixtures.evaluate("LINK in bio")[0].kind,
                       .error(Diagnostic(message: "Unknown variable LINK", range: .init(location: 0, length: 4))))
        XCTAssertEqual(try CoinFixtures.evaluate("SOL in the morning")[0].kind, .comment)
        XCTAssertEqual(try CoinFixtures.evaluate("Mình mua SOL ở gần nhà")[0].kind, .comment)
    }

    func testEarlierUnitsAndCurrenciesKeepTheirMeaning() throws {
        XCTAssertEqual(try CoinFixtures.display("3 GB to MB\n5 t to kg\n100 USD to VND\n5 in to cm\n100 MNT"),
                       ["3,000 MB", "5,000 kg", "2,600,000 ₫", "12.7 cm", "100 MNT"])
    }

    // MARK: Display

    func testCoinDisplayKeepsSmallAmounts() {
        let formatter = TallyFormatter(precision: 2)
        func show(_ amount: String, _ locale: Locale) -> String {
            formatter.format(.money(CoinFixtures.decimal(amount), currencyCode: "BTC"), locale: locale)
        }
        XCTAssertEqual(show("0.5", english), "0.5 BTC")
        XCTAssertEqual(show("1234.123456789", english), "1,234.12345679 BTC")
        XCTAssertEqual(show("1234.123456789", vietnamese), "1.234,12345679 BTC")
        XCTAssertEqual(show("0.00000001", english), "0.00000001 BTC")
        XCTAssertEqual(show("0.00000000085984", english), "0.00000000086 BTC")
        XCTAssertEqual(show("-0.0000000000123", english), "-0.0000000000123 BTC")
        XCTAssertEqual(show("0", english), "0 BTC")
    }

    func testCheapCoinPricesAreReadableButPlainFiatIsUnchanged() throws {
        XCTAssertEqual(try CoinFixtures.display("""
            PEPE to USD
            p = PEPE to USD
            p * 2
            PEPE to VND
            DOGE to USD
            1,000,000 PEPE to USD
            0.00000374 USD
            0.1 USD + 0.004 USD
            """), [
            "0.00000374 USD", "0.00000374 USD", "0.00000748 USD", "0.0972 ₫", "0.0458 USD", "3.74 USD",
            "0 USD", "0.1 USD",
        ])
        XCTAssertEqual(try CoinFixtures.display("PEPE to USD", locale: vietnamese, precision: 0), ["0,00000374 USD"])
    }

    // MARK: Which coins a note uses

    func testUsedCoins() {
        func used(_ text: String) -> Set<String> { TallyParser(locale: english).marketSymbols(in: text).coins }
        XCTAssertEqual(used("0.5 BTC to VND\n100 USD to ETH\nSOL to USD\nrent = 5 USDT"), ["BTC", "ETH", "SOL", "USDT"])
        XCTAssertEqual(used("x = 100 USD\nx to BTC"), ["BTC"])
        XCTAssertEqual(used("Bán BTC rồi\n// 5 BTC\n# 5 ETH\nLINK in bio\nSOL = 5\nSOL to USD\n5 btc\n100 USD to VND"), [])
        XCTAssertEqual(used(""), [])
    }
}
