import Foundation
import XCTest
@testable import TallyEngine

final class StockNoteTests: XCTestCase {
    private let english = Locale(identifier: "en_US")
    private let vietnamese = Locale(identifier: "vi_VN")
    private var folder: URL!
    private var stocks = StockSnapshot()

    override func setUp() async throws {
        folder = StockFixtures.temporaryFolder()
        let transport = StockTransport()
        let service = StockPriceService(
            cacheURL: folder.appending(path: "stock-prices.json"), now: { StockFixtures.now },
            yahoo: YahooFinance(transport: { try await transport.send($0) }),
            vndirect: VNDirect(transport: { try await transport.send($0) })
        )
        let tickers = ["$FPT", "$HPG", "$AAPL", "$VNM", "$VNM.US", "$BRK-B", "$MSN.US", "$ZZZ", "$MBS", "$CAT.VN"].map(StockFixtures.ticker)
        try await service.refresh(for: Set(tickers), isActive: true)
        stocks = await service.snapshot()
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func evaluate(_ document: String, locale: Locale? = nil) throws -> [LineResult] {
        let base = AcceptanceEnvironment.context(units: TallyUnits(), dates: CalendarDateEvaluator())
        let context = EvaluationContext(
            units: base.units, exchangeRates: CoinFixtures.snapshot(), dates: base.dates,
            clock: base.clock, timeZones: base.timeZones, stocks: stocks
        )
        return try TallyEvaluator(parser: TallyParser(locale: locale ?? english)).evaluate(document, context: context)
    }

    private func display(_ document: String, locale: Locale? = nil) throws -> [String] {
        try evaluate(document, locale: locale).map { result in
            guard case let .value(value) = result.kind else { return "" }
            return TallyFormatter(precision: 6).format(value, locale: locale ?? english, isMarketDerived: result.isMarketDerived)
        }
    }

    // MARK: Syntax

    func testDocumentedExamples() throws {
        XCTAssertEqual(try display("$FPT\n100 $FPT\n10 $AAPL to VND\nvốn = 100 $FPT + 200 $HPG\n$VNM.VN\n$VNM.US\n$VNM\n$BRK-B\n$BRK.B"), [
            "47,900 ₫", "4,790,000 ₫", "85,469,800 ₫", "8,790,000 ₫", "52,900 ₫", "16.06 USD", "52,900 ₫",
            "566.62 USD", "566.62 USD",
        ])
        XCTAssertEqual(try display("1.000 $FPT\n1,5 $AAPL\n2K $FPT", locale: vietnamese),
                       ["47.900.000 ₫", "493,1 USD", "95.800.000 ₫"])
    }

    func testArithmeticPercentagesVariablesAndTotals() throws {
        XCTAssertEqual(try display("""
            a = 100 $FPT
            a + 10%
            20% of a
            a to USD
            a / $FPT
            3 x $FPT
            $FPT * 2 - $HPG
            (1 + 1) $AAPL
            $AAPL to BTC

            10 $FPT
            10 $HPG
            total

            $MSN.US
            """), [
            "4,790,000 ₫", "5,269,000 ₫", "958,000 ₫", "184.23 USD", "100", "143,700 ₫", "75,800 ₫",
            "657.46 USD", "0.00734904 BTC", "", "479,000 ₫", "200,000 ₫", "679,000 ₫", "", "0.247 USD",
        ])
    }

    func testTickerSpelling() {
        func scan(_ text: String) -> String? { StockTicker.scan(text[...]).map { "\($0.ticker) \($0.length)" } }
        XCTAssertEqual(scan("$FPT"), "$FPT 4")
        XCTAssertEqual(scan("$VNM.VN to USD"), "$VNM.VN 7")
        XCTAssertEqual(scan("$VNM.US"), "$VNM.US 7")
        XCTAssertEqual(scan("$BRK-B"), "$BRK-B 6")
        XCTAssertEqual(scan("$BRK.B.US"), "$BRK-B.US 9")
        XCTAssertEqual(scan("$E1VFVN30.VN"), "$E1VFVN30.VN 12")
        XCTAssertEqual(scan("$FPT-$HPG"), "$FPT 4")
        XCTAssertEqual(scan("$FPT-5"), "$FPT 4")
        XCTAssertEqual(scan("$FPT-fee"), "$FPT 4")
        XCTAssertEqual(scan("$FPT. "), "$FPT 4")
        for text in ["$100", "$ 100", "$", "$fpt", "$Fpt", "$FPTx", "$FPTé", "$85/hour", "$_A", "FPT", "$ABCDEFGHIJK"] {
            XCTAssertNil(scan(text), text)
        }
    }

    /// These lines gave no value before tickers existed, and must keep the exact same classification.
    func testExistingNotesWithDollarSignsAreUnchanged() throws {
        let comments = [
            "buy $FPT shares", "Mua $FPT hôm nay nhé", "Mình giữ $AAPL", "$FPT = 100", "fees: $85/hour", "Giá: $fpt",
            "$FPT price today is high",
        ]
        for line in comments { XCTAssertEqual(try evaluate(line)[0].kind, .comment, line) }
        for line in ["$100", "$ 100", "$85/hour", "$fpt", "100 $", "$100 + $200", "US$100", "buy $FPT", "$FPT $HPG"] {
            guard case .error = try evaluate(line)[0].kind else { XCTFail(line); continue }
        }
        XCTAssertEqual(try display("$AAPL: 100\nprice ($): 5"), ["100", "5"])
    }

    // MARK: With tags and references

    func testTaggedStockLinesAddUp() throws {
        XCTAssertEqual(try display("""
            $FPT #an
            Mua 100 $FPT #an
            Giữ $HPG #an #minh
            0.1 BTC to VND #an
            #an total
            #minh total
            Cổ phiếu: 10 $AAPL #us
            #us total to VND
            """), [
            "47,900 ₫", "4,790,000 ₫", "20,000 ₫", "116,300,600 ₫", "121,158,500 ₫", "20,000 ₫", "3,287.3 USD", "85,469,800 ₫",
        ])
        let tagged = try evaluate("$FPT #an")[0]
        XCTAssertEqual(tagged.tokens.map(\.kind), [.currency, .tag])
        XCTAssertEqual(tagged.stocks.map(\.ticker.description), ["$FPT"])
        // The amount of a tagged note does not move to the ticker.
        XCTAssertEqual(try display("Mua $FPT 300K #an\nMua $FPT $HPG #an"), ["300,000", ""])
        XCTAssertEqual(try display("$ZZZ #an\n5 #an\n#an total"), ["", "5", "5"])
    }

    func testReferencesToStockResultsKeepFullPrecision() throws {
        let results = try evaluate("$FPT / 7\nline1\nline1 * 7\n$MSN.US\nline4\nline4 to VND")
        XCTAssertEqual(results[1].kind, results[0].kind)
        XCTAssertEqual(try display("$FPT / 7\nline1 * 7\n$MSN.US\nline3\nline3 * 10,000"),
                       ["6,842.86 ₫", "47,900 ₫", "0.247 USD", "0.247 USD", "2,467 USD"])
        XCTAssertEqual(results[4].kind, results[3].kind)
        XCTAssertEqual(results[4].stocks, [], "the quote belongs to the line that names the ticker")
    }

    func testTickersAndLineNamesDoNotClash() throws {
        let results = try evaluate("5\n$LINE1\n$line1\n2 $LINE1")
        XCTAssertEqual(results[1].stocks.map(\.ticker.description), ["$LINE1"])
        XCTAssertEqual(results[2].stocks, [])
        XCTAssertEqual(results.map(\.references.count), [0, 0, 1, 0])
        for result in results.dropFirst() { if case .value = result.kind { XCTFail(result.line.text) } }
    }

    // MARK: Explanations

    func testLinesCarryTheirQuotes() throws {
        let results = try evaluate("100 $FPT + $AAPL to VND\n$VNM\n5 + 5")
        XCTAssertEqual(results[0].stocks.map(\.ticker.description), ["$FPT", "$AAPL"])
        let text = results[1].stocks[0].explanation(locale: english, timeZone: .gmt)
        for part in ["Vietnam Dairy Products", "HOSE", "52,900 VND", "Dec 18, 2026", "4:02", "Yahoo Finance"] {
            XCTAssertTrue(text.contains(part), "\(part) in \(text)")
        }
        XCTAssertEqual(results[2].stocks, [])
    }

    func testHoverNamesVNDirect() throws {
        let results = try evaluate("10 $MBS\n$MBS.VN")
        XCTAssertEqual(try display("10 $MBS\n$MBS.VN"), ["145,000 ₫", "14,500 ₫"])
        let text = results[0].stocks[0].explanation(locale: english, timeZone: .gmt)
        for part in ["$MBS: MB Securities Joint Stock Company, HNX", "14,500 VND", "Dec 18, 2026", "4:29", "VNDirect, unofficial, may be delayed"] {
            XCTAssertTrue(text.contains(part), "\(part) in \(text)")
        }
        XCTAssertFalse(text.contains("Yahoo"))
    }

    func testBlankResultsExplainThemselves() throws {
        let results = try evaluate("$ZZZ\n10 $NEWCO\nVốn: 5 $ZZZ\n$CAT.VN")
        for result in results { if case .value = result.kind { XCTFail("\(result)") } }
        XCTAssertTrue(results[0].stocks[0].explanation(locale: english).contains("No listing for $ZZZ with a trade in the last 30 days on Yahoo Finance."))
        XCTAssertTrue(results[1].stocks[0].explanation(locale: english).contains("No price for $NEWCO yet"))
        XCTAssertEqual(results[2].stocks.map(\.ticker.description), ["$ZZZ"])
        XCTAssertEqual(results[3].stocks[0].explanation(locale: english),
                       "No trade in $CAT.VN in the last 30 days on VNDirect. For a US stock with the same ticker, type $CAT.US.")
    }

    // MARK: Which tickers a note uses

    func testOnlyTickersInCalculationsAreUsed() {
        func used(_ text: String) -> [String] {
            TallyParser(locale: english).marketSymbols(in: text).tickers.map(\.description).sorted()
        }
        XCTAssertEqual(used("100 $FPT\nx = $AAPL + $BRK-B\n$VNM.US to VND"), ["$AAPL", "$BRK-B", "$FPT", "$VNM.US"])
        XCTAssertEqual(used("Mua $FPT hôm nay\n// $HPG\n# $HPG\n$100\n$aapl\nbuy $VCB shares"), [])
    }
}
