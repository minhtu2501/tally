import Foundation
import XCTest
@testable import TallyEngine

/// Coins together with `#tag` totals and `line3` references.
final class CoinTagAndReferenceTests: XCTestCase {
    func testTaggedCoinLinesAddUp() throws {
        XCTAssertEqual(try CoinFixtures.display("""
            Bán 0.1 BTC #an
            0.2 BTC #an
            BTC to USD #gia
            PEPE to USD #re
            #an total
            #an total / 2
            #re total
            """), ["0.1 BTC", "0.2 BTC", "44,731 USD", "0.00000374 USD", "0.3 BTC", "0.15 BTC", "0.00000374 USD"])
    }

    func testReferencesToCoinResultsKeepFullPrecision() throws {
        let results = try CoinFixtures.evaluate("1,000,000 vnd to BTC\nline1\nline1 to VND\nPEPE to USD\nline4\nline4 * 1,000,000")
        XCTAssertEqual(results[1].kind, results[0].kind)
        guard case let .value(.money(back, "VND")) = results[2].kind else { return XCTFail("\(results[2])") }
        XCTAssertLessThan(abs(back - 1_000_000), CoinFixtures.decimal("1e-20"))
        XCTAssertEqual(try CoinFixtures.display("PEPE to USD\nline1\nline1 * 1,000,000\nline2"),
                       ["0.00000374 USD", "0.00000374 USD", "3.74 USD", "0.00000374 USD"])
    }

    func testTheTargetCurrencyIsColoredWhateverIsConverted() throws {
        for line in [
            "100 USD to VND", "line1 to VND", "line1 to vnd", "line1 in usd", "prev to EUR", "tiền to VND", "line1 * 2 to VND",
            "tiền = line1 to VND", "Bán: line1 to VND", "BTC to USD", "line1 to BTC", "0.5 BTC to VND", "$FPT to USD", "100 $FPT to USD",
            "$FPT * 2 to USD", "(line1) to VND",
        ] {
            let last = try XCTUnwrap(CoinFixtures.evaluate("5 USD\ntiền = 100 USD\n" + line)[2].tokens.last)
            XCTAssertEqual(last.kind, .currency, line)
            XCTAssertEqual(last.range.location + last.range.length, line.utf16.count, line)
        }
        XCTAssertEqual(try CoinFixtures.evaluate("5 USD\nline1 to nhà")[1].tokens.last?.kind, .identifier)
    }

    func testNamesOfLinesAndCoinsDoNotClash() throws {
        XCTAssertFalse(CoinCatalog.coins.contains { LineReference.target(of: $0.symbol.lowercased()) != nil })
        let results = try CoinFixtures.evaluate("0.5 BTC\nLINE1\nLINK1 to USD\nline1 to USD\n100 USD to line1")
        for index in [1, 2, 4] { if case .value = results[index].kind { XCTFail("line \(index + 1)") } }
        XCTAssertEqual(results.map(\.references.count), [0, 0, 0, 1, 1])
    }
}
