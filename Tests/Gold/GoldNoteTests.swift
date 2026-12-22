import Foundation
import XCTest
@testable import TallyEngine

/// Gold phrases in notes, priced from the recorded PNJ board: SJC bars sell at 135,500,000 ₫ and buy at
/// 131,500,000 ₫ per lượng; rings sell at 130,500,000 ₫ and buy at 126,000,000 ₫.
final class GoldNoteTests: XCTestCase {
    private let english = Locale(identifier: "en_US")
    private let vietnamese = Locale(identifier: "vi_VN")

    private func evaluate(_ document: String, locale: Locale? = nil, gold: GoldSnapshot = GoldFixtures.snapshot()) throws -> [LineResult] {
        let base = AcceptanceEnvironment.context(units: TallyUnits(), dates: CalendarDateEvaluator())
        let context = EvaluationContext(
            units: base.units, exchangeRates: CoinFixtures.snapshot(daily: CoinFixtures.dailyTable(extra: #","xau":0.00025"#)),
            dates: base.dates, clock: base.clock, timeZones: base.timeZones, gold: gold
        )
        return try TallyEvaluator(parser: TallyParser(locale: locale ?? english)).evaluate(document, context: context)
    }

    private func display(_ document: String, locale: Locale? = nil, gold: GoldSnapshot = GoldFixtures.snapshot()) throws -> [String] {
        try evaluate(document, locale: locale, gold: gold).map { result in
            switch result.kind {
            case .value(let value):
                TallyFormatter(precision: 6).format(value, locale: locale ?? english, isMarketDerived: result.isMarketDerived)
            case .error(let diagnostic): "error: \(diagnostic.message)"
            default: ""
            }
        }
    }

    // MARK: Phrases and units

    func testWeights() throws {
        XCTAssertEqual(try display("""
            2 chỉ vàng
            1 lượng vàng
            1 cây vàng
            5 phân vàng
            vàng
            chỉ vàng
            lượng vàng
            1,5 chỉ vàng
            """), [
            "27,100,000 ₫", "135,500,000 ₫", "135,500,000 ₫", "6,775,000 ₫", "135,500,000 ₫", "13,550,000 ₫",
            "135,500,000 ₫", "",
        ])
        XCTAssertEqual(try display("2 chỉ vàng\n1,5 chỉ vàng\n10 phân vàng", locale: vietnamese),
                       ["27.100.000 ₫", "20.325.000 ₫", "13.550.000 ₫"])
    }

    func testUnaccentedAndCaseInsensitive() throws {
        XCTAssertEqual(try display("""
            2 chi vang
            1 luong vang
            1 cay vang
            5 phan vang
            vang
            2 chi vang nhan
            1 luong sjc
            2 Chỉ Vàng SJC
            1 LƯỢNG VÀNG
            2 chi vang mua vao
            2 chi vang ban ra
            """), [
            "27,100,000 ₫", "135,500,000 ₫", "135,500,000 ₫", "6,775,000 ₫", "135,500,000 ₫", "26,100,000 ₫",
            "135,500,000 ₫", "27,100,000 ₫", "135,500,000 ₫", "26,300,000 ₫", "27,100,000 ₫",
        ])
        // Decomposed Unicode, as some keyboards type it.
        let decomposed = "2 chỉ vàng nhẫn mua vào".decomposedStringWithCanonicalMapping
        XCTAssertEqual(try display(decomposed), ["25,200,000 ₫"])
    }

    func testGoldTypes() throws {
        XCTAssertEqual(try display("""
            2 chỉ vàng SJC
            2 chỉ vàng nhẫn
            1 lượng SJC
            2 chỉ SJC
            vàng SJC
            vàng nhẫn
            1 lượng vàng miếng
            1 lượng vàng miếng SJC
            """), [
            "27,100,000 ₫", "26,100,000 ₫", "135,500,000 ₫", "27,100,000 ₫", "135,500,000 ₫", "130,500,000 ₫",
            "135,500,000 ₫", "135,500,000 ₫",
        ])
    }

    func testBuyingAndSellingPrices() throws {
        XCTAssertEqual(try display("""
            2 chỉ vàng mua vào
            2 chỉ vàng bán ra
            2 chỉ vàng mua
            2 chỉ vàng bán
            1 lượng vàng nhẫn mua vào
            1 lượng SJC mua vào
            vàng mua vào
            vàng nhẫn bán ra
            """), [
            "26,300,000 ₫", "27,100,000 ₫", "26,300,000 ₫", "27,100,000 ₫", "126,000,000 ₫", "131,500,000 ₫",
            "131,500,000 ₫", "130,500,000 ₫",
        ])
    }

    /// The bare word is a lượng as the whole line or in a calculation, never as what a label describes.
    func testBareGoldWord() throws {
        XCTAssertEqual(try display("""
            vàng
            vàng #an
            vàng // hôm nay
            vàng * 2
            2 * vang
            vàng - 1 chỉ vàng
            vàng to USD
            vàng sang USD
            vang sang usd
            (vàng) sang USD
            (vàng + 10%) sang USD
            vàng sang chỉ vàng
            #an total
            """), [
            "135,500,000 ₫", "135,500,000 ₫", "135,500,000 ₫", "271,000,000 ₫", "271,000,000 ₫", "121,950,000 ₫",
            "5,211.54 USD", "5,211.54 USD", "5,211.54 USD", "5,211.54 USD", "5,732.69 USD", "10 chỉ", "135,500,000 ₫",
        ])
        XCTAssertEqual(try display("Màu: vàng #an\n#an total"), ["", ""])
        // Longer phrases are gold even in a note that uses the word for a variable.
        XCTAssertEqual(try display("vàng = 5\nvàng * 2\n2 chỉ vàng"), ["5", "10", "27,100,000 ₫"])
    }

    /// After a label, gold needs an amount with a weight, or a weight to convert to.
    func testLabelledGold() throws {
        XCTAssertEqual(try display("""
            Của hồi môn: 2 chỉ vàng
            Của hồi môn: 2 chỉ vàng nhẫn #an
            Cưới: 1 lượng SJC sang USD
            Cưới: (1 + 1) chỉ vàng + 1 chỉ vàng
            Đổi: 50tr sang chỉ vàng
            Đổi: 50tr sang vàng
            Màu: vàng
            """), ["27,100,000 ₫", "26,100,000 ₫", "5,211.54 USD", "40,650,000 ₫", "3.69 chỉ", "", ""])
    }

    /// `sang` converts only beside gold and into something real; variables, `prev` and `line1` use `to`.
    func testSangBesideGold() throws {
        XCTAssertEqual(try display("""
            a = 2 chỉ vàng
            a sang USD
            a to USD
            line1 sang USD
            line1 to USD
            2 chỉ vàng sang tên con
            1 oz gold sang VND
            1 oz gold to VND
            """), ["27,100,000 ₫", "", "1,042.31 USD", "", "1,042.31 USD", "", "", "104,000,000 ₫"])
    }

    // MARK: Conversions

    func testConversionsBothWays() throws {
        XCTAssertEqual(try display("""
            1 lượng SJC sang USD
            2 chỉ vàng to USD
            2 chỉ vàng in usd
            1 lượng vàng mua vào sang USD
            50tr sang chỉ vàng
            50tr to chỉ vàng
            50 triệu sang lượng vàng
            50tr sang chỉ vàng nhẫn
            50tr sang chỉ vàng mua vào
            50tr sang vàng
            1000 USD sang chỉ vàng
            50000000 vnd to phân vàng
            50tr sang chỉ vàng
            prev to g
            """), [
            "5,211.54 USD", "1,042.31 USD", "1,042.31 USD", "5,057.69 USD", "3.69 chỉ", "3.69 chỉ",
            "0.369 lượng", "3.83 chỉ", "3.8 chỉ", "0.369 lượng", "1.92 chỉ", "36.9 phân", "3.69 chỉ", "13.84 g",
        ])
    }

    func testWorldGoldUsesTheCurrencyTable() throws {
        XCTAssertEqual(try display("1 oz gold\n2 ounces gold to USD\n1 XAU to USD\n4000 USD to XAU\n1 oz gold to VND"),
                       ["1 XAU", "8,000 USD", "4,000 USD", "1 XAU", "104,000,000 ₫"])
    }

    // MARK: Results like a stock's

    func testArithmeticTotalsAndReferences() throws {
        XCTAssertEqual(try display("""
            a = 2 chỉ vàng
            a * 2
            a + 10%
            prev
            line1 + 1tr vnd
            (1 + 1) chỉ vàng
            2 x 1 chỉ vàng
            vàng - vàng mua vào

            2 chỉ vàng #an
            1 chỉ vàng nhẫn #an
            Quà cưới 1 chỉ vàng #minh
            total
            #an total
            """), [
            "27,100,000 ₫", "54,200,000 ₫", "29,810,000 ₫", "29,810,000 ₫", "28,100,000 ₫", "27,100,000 ₫",
            "27,100,000 ₫", "4,000,000 ₫", "", "27,100,000 ₫", "13,050,000 ₫", "13,550,000 ₫", "53,700,000 ₫",
            "40,150,000 ₫",
        ])
    }

    func testResultsAreMarketDerived() throws {
        let results = try evaluate("2 chỉ vàng\na = vàng\na\n1 + 1\n50tr sang chỉ vàng\nprev\ntotal")
        XCTAssertEqual(results.map(\.isMarketDerived), [true, true, true, false, true, true, true])
    }

    func testLinesNameTheirGold() throws {
        let results = try evaluate("2 chỉ vàng nhẫn mua vào + 1 lượng SJC\nvàng\n50tr sang chỉ vàng\na = 5\n1 lượng SJC sang USD")
        XCTAssertEqual(results.map { $0.gold.map(\.measure) }, [
            [GoldMeasure(type: .ring, side: .buy, weight: .chi), GoldMeasure(type: .sjcBar, side: .sell, weight: .luong)],
            [GoldMeasure()],
            [GoldMeasure(type: .sjcBar, side: .sell, weight: .chi)],
            [],
            [GoldMeasure()],
        ])
        XCTAssertEqual(results[0].gold.map { $0.quote?.type }, [.ring, .sjcBar])
    }

    func testHoverShowsBothPricesTypeSourceAndTime() throws {
        let lookup = try XCTUnwrap(evaluate("2 chỉ vàng mua vào").first?.gold.first)
        XCTAssertEqual(lookup.explanation(locale: english, timeZone: TimeZone(identifier: "Asia/Ho_Chi_Minh")!), """
            Gold: SJC gold bars, Vàng miếng SJC 999.9
            Sell 135,500,000 ₫ · buy 131,500,000 ₫ per lượng
            Board updated Dec 21, 2026 at 2:54\u{202F}PM
            Uses the buying price (mua vào)
            PNJ, unofficial, may be delayed
            """)
        let ring = try XCTUnwrap(evaluate("2 chỉ vàng nhẫn", locale: vietnamese).first?.gold.first)
        let shown = ring.explanation(locale: vietnamese, timeZone: TimeZone(identifier: "Asia/Ho_Chi_Minh")!)
        XCTAssertTrue(shown.hasPrefix("Gold: 9999 gold rings, Nhẫn Trơn PNJ 999.9\nSell 130.500.000 ₫ · buy 126.000.000 ₫ per lượng"), shown)
        XCTAssertTrue(shown.contains("Uses the selling price (bán ra)"), shown)

        // The fallback says when the price changed, not when its board did.
        let changed = try XCTUnwrap(PNJGoldBoard.decode(Data(GoldFixtures.newerBoard.utf8), now: GoldFixtures.now).first)
        XCTAssertTrue(GoldLookup(measure: GoldMeasure(), quote: changed)
            .explanation(locale: english, timeZone: TimeZone(identifier: "Asia/Ho_Chi_Minh")!)
            .contains("per lượng\nPrice last changed Dec 21, 2026 at 7:52\u{202F}AM\nUses"))
    }

    func testWithoutAPriceTheLineBehavesLikeAStockWithoutOne() throws {
        let results = try evaluate("2 chỉ vàng\nvàng\n50tr sang chỉ vàng\n1 + 1\ntotal", gold: GoldSnapshot())
        XCTAssertEqual(results.map { result -> String in
            if case .error(let diagnostic) = result.kind { return diagnostic.message }
            if case .value = result.kind { return "value" }
            return ""
        }, ["No price for SJC gold bars", "No price for SJC gold bars", "No price for SJC gold bars", "value", "value"])
        XCTAssertEqual(results[0].gold.first?.explanation(locale: english), "No price for SJC gold bars yet.")
        // A stock without a price gives the same kind of line.
        let stock = try TallyEvaluator(parser: TallyParser(locale: english))
            .evaluate("$FPT", context: AcceptanceEnvironment.context(units: TallyUnits(), dates: CalendarDateEvaluator()))
        guard case .error = stock[0].kind, case .error = results[0].kind else { return XCTFail("Both are errors.") }
    }

    // MARK: Typing and ordinary text

    func testPartialTyping() throws {
        // Each prefix shows a gold result or reads as it did before gold, never a new kind of error.
        let lines = [
            "2 chỉ v", "2 chỉ và", "2 chỉ vàng", "2 chỉ vàng m", "2 chỉ vàng mua", "2 chỉ vàng mua v", "2 chỉ vàng mua vào",
            "2 chỉ vàng n", "2 chỉ vàng nhẫ", "1 lượng S", "1 lượng SJ", "1 lượng SJC s", "1 lượng SJC sang",
            "1 lượng SJC sang U", "50tr s", "50tr sang", "50tr sang c", "50tr sang chỉ", "50tr sang chỉ v",
        ]
        XCTAssertEqual(try display(lines.joined(separator: "\n")), [
            "", "", "27,100,000 ₫", "", "26,300,000 ₫", "", "26,300,000 ₫",
            "", "", "", "", "", "",
            "", "", "", "", "", "",
        ])
    }

    func testDocumentedLimitsShowNothingRatherThanAWrongAmount() throws {
        XCTAssertEqual(try display("2 chỉ rưỡi vàng\n1 lượng 2 chỉ vàng\n2 chỉ vàng 9999\n2 USD sang VND\n50tr sang chỉ vàng\nprev to lượng"),
                       ["", "", "", "", "3.69 chỉ", "error: Unknown unit lượng"])
    }

    func testMarketSymbols() {
        let parser = TallyParser(locale: english)
        XCTAssertEqual(parser.marketSymbols(in: "2 chỉ vàng nhẫn\nvàng").gold, [.ring, .sjcBar])
        XCTAssertEqual(parser.marketSymbols(in: "50tr sang chỉ vàng").gold, [.sjcBar])
        XCTAssertEqual(parser.marketSymbols(in: "1 LUONG SJC").gold, [.sjcBar])
        XCTAssertEqual(parser.marketSymbols(in: "Áo vàng 350K #an\nMua vàng mã: 200K\n3 cây bút 15K"), MarketSymbols())
        XCTAssertEqual(parser.marketSymbols(in: "vàng = 5\nvàng * 2").gold, [])
    }

    func testHighlighting() throws {
        let tokens = try XCTUnwrap(evaluate("2 chỉ vàng nhẫn mua vào sang USD").first?.tokens)
        XCTAssertEqual(tokens.map(\.kind), [.number, .unit, .currency, .currency, .keyword, .keyword, .keyword, .currency])
    }
}
