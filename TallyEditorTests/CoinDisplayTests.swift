import Foundation
import TallyEngine
import XCTest

/// The formatter the app uses, which wraps the engine's.
final class CoinDisplayTests: XCTestCase {
    func testTheAppShowsACheapCoinPrice() async throws {
        let offline = CurrencyRateService(
            cacheURL: FileManager.default.temporaryDirectory.appending(path: "TallyCoinDisplay-\(UUID().uuidString)"),
            transport: { _ in throw URLError(.notConnectedToInternet) }
        )
        let price = CoinPrice(usd: Decimal(string: "0.00000374")!, asOf: Date(timeIntervalSince1970: 1_797_567_038))
        let snapshot = await offline.snapshot().with(coinPrices: ["PEPE": price])
        let english = Locale(identifier: "en_US")
        let services = TallyServices.make(snapshot: snapshot, precision: 6, numberLocale: english)
        let results = try services.evaluator.evaluate("PEPE to USD\nline1\n0.00000374 USD", context: services.context)
        let shown = try EditorPresentation(results: results, formatter: services.formatter, locale: english)
        XCTAssertEqual(shown.results.map(\.text), ["0.00000374 USD", "0.00000374 USD", "0 USD"])
        XCTAssertEqual(shown.references.map(\.help), ["Line 1: 0.00000374 USD"])
    }

    @MainActor
    func testCoinGeckoCreditIsLegible() {
        XCTAssertEqual(CoinGeckoCredit.title, "Powered by CoinGecko")
        XCTAssertGreaterThanOrEqual(CoinGeckoCredit.fontSize, 10)
    }
}
