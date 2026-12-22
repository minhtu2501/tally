import Foundation
import XCTest
@testable import TallyEngine

/// `1250000 bằng chữ` shows `một triệu hai trăm năm mươi nghìn đồng`; the line's value stays the number.
final class AmountInWordsTests: XCTestCase {
    static let vietnamese = Locale(identifier: "vi_VN")

    static func results(_ note: String, locale: Locale = vietnamese, stocks: StockSnapshot = StockSnapshot()) throws -> [LineResult] {
        let base = AcceptanceEnvironment.context(units: TallyUnits(), dates: CalendarDateEvaluator())
        let context = EvaluationContext(units: base.units, exchangeRates: base.exchangeRates, dates: base.dates,
                                        clock: base.clock, timeZones: base.timeZones, stocks: stocks)
        return try TallyEvaluator(parser: TallyParser(locale: locale)).evaluate(note, context: context)
    }

    /// What the last line of a note shows.
    private func shown(_ note: String, locale: Locale = vietnamese) throws -> String {
        try XCTUnwrap(Self.results(note, locale: locale).last).formatted(with: TallyFormatter(precision: 6), locale: locale)
    }

    private func check(_ note: String, _ expected: String, locale: Locale = vietnamese, file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertEqual(try shown(note, locale: locale), expected, note, file: file, line: line)
    }

    // MARK: Reading

    func testReadingRules() {
        let table: [(Int, String)] = [
            (0, "không"), (1, "một"), (4, "bốn"), (5, "năm"), (9, "chín"),
            (10, "mười"), (11, "mười một"), (14, "mười bốn"), (15, "mười lăm"), (19, "mười chín"),
            (20, "hai mươi"), (21, "hai mươi mốt"), (24, "hai mươi bốn"), (25, "hai mươi lăm"), (55, "năm mươi lăm"),
            (91, "chín mươi mốt"), (99, "chín mươi chín"),
            (100, "một trăm"), (101, "một trăm linh một"), (105, "một trăm linh năm"), (110, "một trăm mười"),
            (111, "một trăm mười một"), (115, "một trăm mười lăm"), (121, "một trăm hai mươi mốt"),
            (500, "năm trăm"), (505, "năm trăm linh năm"), (555, "năm trăm năm mươi lăm"), (999, "chín trăm chín mươi chín"),
            (1_000, "một nghìn"), (1_001, "một nghìn không trăm linh một"), (1_010, "một nghìn không trăm mười"),
            (1_015, "một nghìn không trăm mười lăm"), (1_021, "một nghìn không trăm hai mươi mốt"), (1_100, "một nghìn một trăm"),
            (10_000, "mười nghìn"), (21_000, "hai mươi mốt nghìn"), (105_000, "một trăm linh năm nghìn"),
            (999_999, "chín trăm chín mươi chín nghìn chín trăm chín mươi chín"),
            (1_000_000, "một triệu"), (1_000_005, "một triệu không trăm linh năm"), (1_005_000, "một triệu không trăm linh năm nghìn"),
            (1_005_005, "một triệu không trăm linh năm nghìn không trăm linh năm"), (1_250_000, "một triệu hai trăm năm mươi nghìn"),
            (15_015_015, "mười lăm triệu không trăm mười lăm nghìn không trăm mười lăm"),
            (1_000_000_000, "một tỷ"), (1_000_000_001, "một tỷ không trăm linh một"), (1_005_000_000, "một tỷ không trăm linh năm triệu"),
            (1_000_021_000, "một tỷ không trăm hai mươi mốt nghìn"),
            (123_456_789_012, "một trăm hai mươi ba tỷ bốn trăm năm mươi sáu triệu bảy trăm tám mươi chín nghìn không trăm mười hai"),
            (1_000_000_000_000, "một nghìn tỷ"), (1_500_000_000_000, "một nghìn năm trăm tỷ"),
            (1_005_000_000_000, "một nghìn không trăm linh năm tỷ"), (1_000_005_000_000, "một nghìn tỷ không trăm linh năm triệu"),
            (1_000_000_000_000_000, "một triệu tỷ"), (1_000_000_000_000_005, "một triệu tỷ không trăm linh năm"),
            (1_005_000_000_000_000, "một triệu không trăm linh năm nghìn tỷ"),
            (999_000_000_000_000_000, "chín trăm chín mươi chín triệu tỷ"),
        ]
        for (number, words) in table {
            XCTAssertEqual(AmountInWords.words(for: number).joined(separator: " "), words, "\(number)")
        }
    }

    // MARK: Where the phrase goes

    func testPhrasePositions() throws {
        let million = "một triệu hai trăm năm mươi nghìn đồng"
        for line in ["1250000 bằng chữ", "1.250.000 bằng chữ", "1250000 bang chu", "1250000 Bằng Chữ", "1250000  BẰNG   CHỮ  ",
                     "1250000 bằng chữ".decomposedStringWithCanonicalMapping, "1tr25 bằng chữ", "1 triệu 250 nghìn bằng chữ",
                     "1250000 vnd bằng chữ", "₫1.250.000 bằng chữ", "1.250.000₫ bằng chữ", "50 USD to VND bằng chữ",
                     "Tổng cộng: 1250000 bằng chữ", "Tổng (đợt 1): 1tr25 bằng chữ", "1tr25 (tiền cọc) bằng chữ",
                     "1250000 bằng chữ #an", "1250000 bằng chữ #an #lan // hợp đồng", "1250000 bằng chữ // hợp đồng", "1250000 bằng chữ # ghi chú",
                     "x = 1250000 bằng chữ", "cọc = 1tr25\ncọc bằng chữ", "1250000\nprev bằng chữ", "1250000\n5\nline1 bằng chữ",
                     "1tr\n250K\ntotal bằng chữ", "1tr\n250K\nTổng: sum bằng chữ", "1tr #an\n250K #an\n#an total bằng chữ",
                     "1tr #an\n250K #an\ntotal #an bằng chữ", "1tr #an\n250K #an\n#an total bằng chữ // tạm ứng",
                     "1tr #an\nTạm ứng: #an total + 250K bằng chữ", "2 * 500K + 250K bằng chữ", "50% of 2tr5 bằng chữ"] {
            try check(line, million)
        }
        try check("1tr2 bằng chữ", "một triệu hai trăm nghìn đồng")
        try check("2 triệu rưỡi bằng chữ", "hai triệu năm trăm nghìn đồng")
        try check("(300K + 80K) * 2 bằng chữ", "bảy trăm sáu mươi nghìn đồng")
        try check("100\n200\navg bằng chữ", "một trăm năm mươi đồng")
        try check("trả góp 24tr 0% 12 tháng bằng chữ", "hai triệu đồng")
        // English notes write their own separators.
        try check("1,250,000.4 bằng chữ", million, locale: Locale(identifier: "en_US"))
    }

    func testThePhraseIsColoredAsAKeyword() throws {
        let line = "1tr2 bằng chữ #an // x"
        let tokens = try XCTUnwrap(Self.results(line).first).tokens
        XCTAssertEqual(tokens.filter { $0.kind == .keyword }.map { (line as NSString).substring(with: NSRange(location: $0.range.location, length: $0.range.length)) },
                       ["bằng", "chữ"])
        XCTAssertEqual(tokens.suffix(2).map(\.kind), [.tag, .comment])
    }

    // MARK: Currencies, rounding, signs

    func testCurrencies() throws {
        try check("12,5 USD bằng chữ", "mười hai đô la Mỹ năm mươi xu")
        try check("1 USD bằng chữ", "một đô la Mỹ")
        try check("1,05 EUR bằng chữ", "một euro năm xu")
        try check("0,21 USD bằng chữ", "không đô la Mỹ hai mươi mốt xu")
        try check("1500,25 GBP bằng chữ", "một nghìn năm trăm GBP hai mươi lăm xu")
        try check("1500 JPY bằng chữ", "một nghìn năm trăm JPY")
        try check("1500,5 JPY bằng chữ", "một nghìn năm trăm linh một JPY")
        // Not divided into hundredths, so only whole amounts have words; the others show their value.
        try check("5 KWD bằng chữ", "năm KWD")
        try check("5,25 KWD bằng chữ", "5,25 KWD")
        try check("2 BTC bằng chữ", "hai BTC")
        try check("0,5 BTC bằng chữ", "0,5 BTC")
        XCTAssertNil(try Self.results("1,5 oz gold bằng chữ").first?.words)
    }

    func testRounding() throws {
        let cases: [(String, String, Decimal, Bool)] = [
            ("1250000,4 bằng chữ", "một triệu hai trăm năm mươi nghìn đồng", 1_250_000, true),
            ("1250000,5 vnd bằng chữ", "một triệu hai trăm năm mươi nghìn không trăm linh một đồng", 1_250_001, true),
            ("999,5 bằng chữ", "một nghìn đồng", 1_000, true),
            ("-2,5 bằng chữ", "âm ba đồng", -3, true),
            ("10 / 3 bằng chữ", "ba đồng", 3, true),
            ("1,994 USD bằng chữ", "một đô la Mỹ chín mươi chín xu", fixtureDecimal("1.99"), true),
            ("1,995 USD bằng chữ", "hai đô la Mỹ", 2, true),
            ("1,99 USD bằng chữ", "một đô la Mỹ chín mươi chín xu", fixtureDecimal("1.99"), false),
            ("1250000 bằng chữ", "một triệu hai trăm năm mươi nghìn đồng", 1_250_000, false),
        ]
        for (line, text, amount, isRounded) in cases {
            let words = try XCTUnwrap(Self.results(line).first?.words, line)
            XCTAssertEqual(words.text, text, line)
            XCTAssertEqual(words.amount.amount, amount, line)
            XCTAssertEqual(words.isRounded, isRounded, line)
        }
    }

    func testNegativeAndZero() throws {
        try check("-1tr2 bằng chữ", "âm một triệu hai trăm nghìn đồng")
        try check("5 - 20 bằng chữ", "âm mười lăm đồng")
        try check("-12,5 USD bằng chữ", "âm mười hai đô la Mỹ năm mươi xu")
        try check("0 bằng chữ", "không đồng")
        try check("0 vnd bằng chữ", "không đồng")
        try check("0 USD bằng chữ", "không đô la Mỹ")
        // Rounds to nothing, so nothing is negative.
        try check("-0,4 bằng chữ", "không đồng")
    }

    // MARK: Lines without words

    /// A value without words shows as it would without `bằng chữ`; hovering says why there are no words.
    func testValuesWithoutWordsShowTheirValue() throws {
        let kinds = "Only a number or an amount of money can be written in words."
        let large = "Only amounts below a billion billion (10¹⁸) can be written in words."
        for (line, reason) in [
            ("5 kg bằng chữ", kinds), ("50% bằng chữ", kinds), ("today bằng chữ", kinds), ("2026-12-21 bằng chữ", kinds),
            ("Ngày: 2026-12-21 bằng chữ", kinds),
            ("0,5 BTC bằng chữ", "Only whole amounts of BTC can be written in words."),
            ("5,25 KWD bằng chữ", "Only whole amounts of KWD can be written in words."),
            ("1000000000 tỷ bằng chữ", large), ("-1000000000 tỷ bằng chữ", large),
            ("999999999999999999,5 bằng chữ", large), ("10 ^ 100 bằng chữ", large),
        ] {
            let worded = try XCTUnwrap(Self.results(line).first)
            let plain = try XCTUnwrap(Self.results(line.replacingOccurrences(of: " bằng chữ", with: "")).first)
            XCTAssertEqual(worded.kind, plain.kind, line)
            if case .value = worded.kind {} else { XCTFail("No value: \(line)") }
            XCTAssertNil(worded.words, line)
            XCTAssertEqual(worded.wordsUnavailable, reason, line)
            XCTAssertNil(worded.emptyReason, line)
        }
        // Nothing to write: the line stays text, as on `main`.
        for line in ["abc bằng chữ", "5 trang bằng chữ", "1/0 bằng chữ", "total bằng chữ", "prev bằng chữ", "5 đồng bằng chữ", "Tên: abc bằng chữ"] {
            let result = try XCTUnwrap(Self.results(line).first)
            XCTAssertEqual(result.kind, .comment, line)
            XCTAssertNil(result.words, line)
            XCTAssertNil(result.wordsUnavailable, line)
            XCTAssertNil(result.emptyReason, line)
        }
        // A tag total with nothing to add up stays the heading it was.
        let heading = try XCTUnwrap(Self.results("#an total bằng chữ").first)
        XCTAssertEqual(heading.kind, .comment)
        XCTAssertEqual(heading.tokens.map(\.kind), [.comment])
        XCTAssertNil(heading.emptyReason)
        XCTAssertNil(heading.wordsUnavailable)
    }

    /// A tag total that adds up but has no words shows its result and why, like any other line.
    func testATagTotalWithoutWordsShowsItsResult() throws {
        for (note, shown, reason) in [
            ("5 kg #an\n#an total bằng chữ", "5 kg", "Only a number or an amount of money can be written in words."),
            ("5 kg #an\ntotal #an bằng chữ", "5 kg", "Only a number or an amount of money can be written in words."),
            ("1000000000 tỷ #an\n#an total bằng chữ", "1.000.000.000.000.000.000",
             "Only amounts below a billion billion (10¹⁸) can be written in words."),
        ] {
            let result = try XCTUnwrap(Self.results(note).last)
            XCTAssertEqual(result.formatted(with: TallyFormatter(precision: 6), locale: Self.vietnamese), shown, note)
            XCTAssertEqual(result.wordsUnavailable, reason, note)
            XCTAssertTrue(result.tokens.contains { $0.kind == .tag }, note)
        }
    }

    /// Tags may follow the phrase after a tag total, as after anything else.
    func testTagsAfterATagTotal() throws {
        for line in ["#an total bằng chữ #receipts", "total #an bằng chữ #receipts", "#an total bằng chữ #receipts #y // note",
                     "#an sum bang chu #receipts"] {
            try check("100 #an\n" + line, "một trăm đồng")
            let result = try XCTUnwrap(Self.results("100 #an\n" + line).last)
            XCTAssertEqual(result.kind, .value(.number(100)), line)
            XCTAssertTrue(result.isAggregate, line)
        }
    }

    func testTheLargestAmount() throws {
        let nines = "chín trăm chín mươi chín"
        try check("999999999999999999 bằng chữ", "\(nines) triệu \(nines) nghìn \(nines) tỷ \(nines) triệu \(nines) nghìn \(nines) đồng")
        // Exact past what a floating-point number holds.
        try check("100000000000000001 bằng chữ", "một trăm triệu tỷ không trăm linh một đồng")
    }

    // MARK: The value

    /// Every other line has the result it has without `bằng chữ`.
    func testTheValueStaysTheNumber() throws {
        let note = """
        cọc = 1250000,4 vnd PHRASE #an
        prev / 2
        line1 + 1 vnd
        Tạm ứng: 80K vnd PHRASE #an #lan
        cọc * 2
        total PHRASE
        prev + 1 vnd
        #an total PHRASE
        prev + 1 vnd
        avg
        chia đều #an #minh
        1 kg
        """
        let plain = try Self.results(note.replacingOccurrences(of: " PHRASE", with: ""))
        let worded = try Self.results(note.replacingOccurrences(of: "PHRASE", with: "bằng chữ"))
        XCTAssertEqual(worded.map(\.kind), plain.map(\.kind))
        XCTAssertEqual(worded.map(\.isAggregate), plain.map(\.isAggregate))
        XCTAssertEqual(worded.map { $0.words != nil }, [true, false, false, true, false, true, false, true, false, false, false, false])
        XCTAssertEqual(worded.map(\.settlement), plain.map(\.settlement))
        guard case .value(let first) = worded[0].kind else { return XCTFail("No value") }
        XCTAssertEqual(first, .money(fixtureDecimal("1250000.4"), currencyCode: "VND"))
    }

    /// Words are only shown: whether a line has them never changes what it counts for.
    func testALineWithoutWordsCountsAsWithout() throws {
        for note in ["5\nx = 3 kg bằng chữ #an\nprev + 1\n10 ^ 100 bằng chữ\ntotal\n#an total\nx",
                     "x = 1\nx = 1000000000000000000 bằng chữ\nx\nline2 + 1\nprev",
                     "7 USD #an\n3,125 KWD bằng chữ #lan\nchia đều #an #lan",
                     "7 KWD #an\n3,125 KWD bằng chữ #lan\nchia đều #an #lan\n5,5 USD bằng chữ\n0,5 BTC bằng chữ"] {
            let worded = try Self.results(note)
            let plain = try Self.results(note.replacingOccurrences(of: " bằng chữ", with: ""))
            XCTAssertEqual(worded.map(\.kind), plain.map(\.kind), note)
            XCTAssertEqual(worded.map(\.settlement), plain.map(\.settlement), note)
            XCTAssertEqual(worded.map(\.emptyReason), plain.map(\.emptyReason), note)
            XCTAssertEqual(worded.map(\.isAggregate), plain.map(\.isAggregate), note)
        }
        // Lan's payment counts, so the currencies are mixed, as on `main`.
        let mixed = try Self.results("7 USD #an\n3,125 KWD bằng chữ #lan\nchia đều #an #lan")
        guard case .error = mixed[2].kind else { return XCTFail("\(mixed[2].kind)") }
        XCTAssertEqual(mixed[1].wordsUnavailable, "Only whole amounts of KWD can be written in words.")
        // The variable is reassigned though the amount is too large for words.
        let large = try Self.results("x = 1\nx = 1000000000000000000 bằng chữ\nx")
        XCTAssertEqual(large[2].kind, .value(.number(fixtureDecimal("1000000000000000000"))))
    }

    /// The hover gives the amount the words say in full, and the line's value with enough digits to see the
    /// rounding, whatever the display precision. Shown through the app in `AmountInWordsDisplayTests`.
    func testExplanation() throws {
        func explanation(_ line: String, _ locale: Locale = AmountInWordsTests.vietnamese) throws -> String {
            try XCTUnwrap(Self.results(line, locale: locale).last?.words, line).explanation(locale: locale)
        }
        XCTAssertEqual(try explanation("1tr25 bằng chữ"), "1.250.000")
        XCTAssertEqual(try explanation("1tr25 vnd bằng chữ"), "1.250.000 ₫")
        XCTAssertEqual(try explanation("1250000,6 vnd bằng chữ"), "1.250.001 ₫\nRounded from 1.250.000,6 ₫.")
        XCTAssertEqual(try explanation("1,999 USD bằng chữ"), "2 USD\nRounded from 1,999 USD.")
        XCTAssertEqual(try explanation("12,5 USD bằng chữ"), "12,50 USD")
        XCTAssertEqual(try explanation("-2,5 bằng chữ"), "-3\nRounded from -2,5.")
        XCTAssertEqual(try explanation("10 / 3 bằng chữ"), "3\nRounded from 3,333333….")
        XCTAssertEqual(try explanation("1 USD / 3 bằng chữ"), "0,33 USD\nRounded from 0,33333333… USD.")
        XCTAssertEqual(try explanation("2,4999999999 bằng chữ"), "2\nRounded from 2,499999….")
        // Negative values are cut toward zero too, so they stay on their side of the half; the mirrors match.
        XCTAssertEqual(try explanation("-0,49999999 VND bằng chữ"), "0 ₫\nRounded from -0,499999… ₫.")
        XCTAssertEqual(try explanation("0,49999999 VND bằng chữ"), "0 ₫\nRounded from 0,499999… ₫.")
        XCTAssertEqual(try explanation("-1,494999999 USD bằng chữ"), "-1,49 USD\nRounded from -1,49499999… USD.")
        XCTAssertEqual(try explanation("1,494999999 USD bằng chữ"), "1,49 USD\nRounded from 1,49499999… USD.")
        XCTAssertEqual(try Self.results("-1,494999999 USD bằng chữ").first?.words?.text, "âm một đô la Mỹ bốn mươi chín xu")
        XCTAssertEqual(try explanation("-2,4999999999 bằng chữ"), "-2\nRounded from -2,499999….")
        let english = Locale(identifier: "en_US")
        XCTAssertEqual(try explanation("1.495 USD bằng chữ", english), "1.50 USD\nRounded from 1.495 USD.")
        XCTAssertEqual(try explanation("1.495 VND bằng chữ", english), "1 ₫\nRounded from 1.495 ₫.")
        XCTAssertEqual(try explanation("0.99 USD bằng chữ", english), "0.99 USD")
        XCTAssertEqual(try explanation("1234567.5 bằng chữ", english), "1,234,568\nRounded from 1,234,567.5.")
    }
}
