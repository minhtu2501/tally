import Foundation
import XCTest
@testable import TallyEngine

/// `lương gross 30tr 1 phụ thuộc` and `lương net 25tr`: take-home pay under the rules in force for December 2026.
final class SalaryTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let english = Locale(identifier: "en_US")
    private let formatter = TallyFormatter(precision: 6)
    /// The rules for December 2026, which the tests' clock in January 2025 also uses: the first set.
    private let december = SalaryLaw.rules[0]
    private let january = SalaryLaw.rules[1]

    private func results(_ note: String, locale: Locale? = nil) throws -> [LineResult] {
        try AmountInWordsTests.results(note, locale: locale ?? vietnamese)
    }

    private func value(_ note: String, locale: Locale? = nil, file: StaticString = #filePath, line: UInt = #line) throws -> Decimal {
        let result = try XCTUnwrap(results(note, locale: locale).last, file: file, line: line)
        let amount: Decimal
        switch result.kind {
        case .value(.money(let money, "VND")): amount = money
        case .value(.number(let number)): amount = number
        default:
            XCTFail("\(note): \(result.kind)", file: file, line: line)
            return 0
        }
        return amount
    }

    private func shown(_ note: String, locale: Locale? = nil) throws -> String {
        try XCTUnwrap(results(note, locale: locale).last).formatted(with: formatter, locale: locale ?? vietnamese)
    }

    private func error(_ note: String) throws -> String? {
        guard case .error(let diagnostic) = try XCTUnwrap(results(note).last).kind else { return nil }
        return diagnostic.message
    }

    // MARK: - Published examples

    /// vnen.vn, "Cách tính thuế TNCN từ tiền lương 2026" (27/09/2026), examples 1 to 5: region I, insurance on the
    /// whole salary up to the caps of 50,6 and 106,2 million.
    func testPublishedExamples() throws {
        XCTAssertEqual(try value("lương gross 15tr"), 13_425_000)
        XCTAssertEqual(try value("lương gross 25tr"), 22_031_250)
        XCTAssertEqual(try value("lương gross 30tr 1 phụ thuộc"), 26_592_500)
        XCTAssertEqual(try value("lương gross 50tr 2 người phụ thuộc"), 43_565_000)
        XCTAssertEqual(try value("lương gross 120tr 1 phụ thuộc"), 95_901_700)
        XCTAssertEqual(try shown("lương gross 30tr 1 phụ thuộc"), "26.592.500 ₫")
        XCTAssertEqual(try shown("lương gross 30tr 1 phụ thuộc", locale: english), "26,592,500 ₫")
    }

    // MARK: - Independent calculation

    /// Gross, dependants, region and the net from `salary_check.py`, an independent calculation in exact fractions
    /// written from the legal texts: every bracket boundary (a dong either side), at and above every cap in every
    /// region, 0 to 4 dependants.
    func testAgainstTheIndependentCalculation() throws {
        for (gross, dependants, region, expected) in Self.independent {
            let phrase = "lương gross \(gross) \(dependants) phụ thuộc vùng \(region)"
            let net = try value(phrase, locale: english)
            XCTAssertEqual(net, fixtureDecimal(expected), phrase)
            let breakdown = SalaryBreakdown(direction: .grossToNet, amount: Decimal(gross), dependants: dependants, region: region, law: december)
            XCTAssertEqual(breakdown.net, fixtureDecimal(expected), phrase)
        }
    }

    /// Gross to net and back lands within one dong, and net to gross to net too.
    func testRoundTrips() throws {
        for (gross, dependants, region, _) in Self.independent {
            let net = SalaryBreakdown(direction: .grossToNet, amount: Decimal(gross), dependants: dependants, region: region, law: december).net
            let back = SalaryBreakdown(direction: .netToGross, amount: net, dependants: dependants, region: region, law: december)
            XCTAssertLessThanOrEqual(abs(back.gross - Decimal(gross)), 1, "\(gross) \(dependants) \(region)")
            let again = SalaryBreakdown(direction: .grossToNet, amount: back.gross, dependants: dependants, region: region, law: december)
            XCTAssertLessThanOrEqual(abs(again.net - net), 1, "\(gross) \(dependants) \(region)")
        }
        // Through the editor's own lines.
        let note = "lương gross 87654321 3 phụ thuộc vùng 2\nlương net line1 3 phụ thuộc vùng 2"
        XCTAssertLessThanOrEqual(abs(try value(note, locale: english) - 87_654_321), 1)
    }

    func testNetToGross() throws {
        // 25 million net, single: taxable income is exactly 10 million.
        let gross = try value("lương net 25tr")
        XCTAssertLessThan(abs(gross - fixtureDecimal("28491620.1117318435754189944134078212")), fixtureDecimal("0.000001"))
        XCTAssertEqual(try shown("lương net 25tr"), "28.491.620,11 ₫")
        XCTAssertEqual(try value("lương thực nhận 25tr"), gross)
        XCTAssertEqual(try value("Luong Thuc Nhan 25 trieu"), gross)
        XCTAssertEqual(try value("lương net 0"), 0)
        XCTAssertEqual(try value("lương gross 0"), 0)
        // Above every cap the gross rises 1/0.65 per dong of net.
        let high = try value("lương net 200tr 4 phụ thuộc vùng 3")
        let net = SalaryBreakdown(direction: .grossToNet, amount: high, dependants: 4, region: 3, law: december).net
        XCTAssertLessThan(abs(net - 200_000_000), fixtureDecimal("0.000001"))
    }

    // MARK: - Phrases

    func testWaysToWriteThePhrase() throws {
        let expected: Decimal = 26_592_500
        for line in ["lương gross 30tr 1 phụ thuộc", "Lương Gross 30tr 1 Phụ Thuộc", "LƯƠNG GROSS 30TR 1 PHỤ THUỘC",
                     "luong gross 30tr 1 phu thuoc", "lương gross 30 triệu 1 người phụ thuộc", "lương gross 30000000 1 phụ thuộc",
                     "lương gross 30.000.000 1 phụ thuộc", "lương gross 30tr vnd 1 phụ thuộc", "lương gross ₫30tr 1 phụ thuộc",
                     "lương gross 30tr 1 phụ thuộc vùng 1", "lương gross 30tr 1 phụ thuộc vùng I", "lương gross (25tr + 5tr) 1 phụ thuộc",
                     "Tháng 12: lương gross 30tr 1 phụ thuộc", "lương gross 30tr 1 phụ thuộc #an", "lương gross 30tr 1 phụ thuộc // ước tính"] {
            XCTAssertEqual(try value(line), expected, line)
        }
        XCTAssertEqual(try value("lương gross 30tr"), 26_215_000)
        XCTAssertEqual(try value("lương gross 30tr 0 phụ thuộc"), 26_215_000)
        XCTAssertEqual(try value("lương gross 30tr 2 người phụ thuộc"), 26_850_000)
        // A region only matters above the unemployment insurance cap of the region.
        XCTAssertEqual(try value("lương gross 120tr vùng 1"), try value("lương gross 120tr vùng I"))
        XCTAssertEqual(try value("lương gross 120tr vùng 4"), 94_267_100)
        XCTAssertEqual(try value("lương gross 120tr vung iv"), 94_267_100)
        XCTAssertEqual(try value("lương gross 120tr"), try value("lương gross 120tr vùng 1"))
    }

    func testVariablesReferencesAndCalculations() throws {
        XCTAssertEqual(try value("luong = 30tr\nlương gross luong 1 phụ thuộc"), 26_592_500)
        XCTAssertEqual(try value("a = 30tr\nlương gross a"), 26_215_000)
        XCTAssertEqual(try value("a = 30tr\nlương gross a 1 phụ thuộc vùng 2"), 26_592_500)
        XCTAssertEqual(try value("30tr\nlương gross prev 2 người phụ thuộc"), 26_850_000)
        XCTAssertEqual(try value("30tr\nlương gross prev"), 26_215_000)
        XCTAssertEqual(try value("30tr\nlương gross line1"), 26_215_000)
        XCTAssertEqual(try value("net = lương gross 30tr\nnet * 12"), 314_580_000)
        XCTAssertEqual(try value("lương gross 30tr * 12"), 314_580_000)
        XCTAssertEqual(try value("lương gross 30tr\nprev - 1tr vnd"), 25_215_000)
        XCTAssertEqual(try value("lương gross 30tr\nline1 + 1000000 vnd"), 27_215_000)
        // Without a Vietnamese scale or a currency the amount and the result are numbers, as in finance phrases.
        XCTAssertEqual(try results("lương gross 30000000").last?.kind, .value(.number(26_215_000)))
        XCTAssertEqual(try value("lương gross 30000000\nprev - 1tr"), 25_215_000)
        XCTAssertEqual(try results("lương gross 30tr").last?.kind, .value(.money(26_215_000, currencyCode: "VND")))
        XCTAssertEqual(try value("lương gross 30tr\nlương gross 30tr\ntotal"), 52_430_000)
        XCTAssertEqual(try value("lương gross 30tr #an\n#an total"), 26_215_000)
        // The breakdown is there only when the phrase is the whole calculation.
        XCTAssertNotNil(try results("lương gross 30tr").last?.salary)
        XCTAssertNotNil(try results("x = lương gross 30tr").last?.salary)
        XCTAssertNil(try results("lương gross 30tr * 12").last?.salary)
        XCTAssertNil(try results("lương gross 30 USD").last?.salary)
        // `bằng chữ` reads the net.
        let words = try XCTUnwrap(results("lương gross 30tr bằng chữ").last)
        XCTAssertEqual(words.words?.text, "hai mươi sáu triệu hai trăm mười lăm nghìn đồng")
        XCTAssertNotNil(words.salary)
    }

    func testMistakes() throws {
        XCTAssertEqual(try error("lương gross 30tr 1,5 phụ thuộc"), "The number of dependants must be a whole number from 0 to 99")
        XCTAssertEqual(try error("lương gross 30tr vùng 5"), "The region must be vùng 1, 2, 3 or 4")
        XCTAssertEqual(try error("lương gross 30 USD"), "A salary is an amount in dong")
        // A whole phrase with a mistake shows it wherever the right phrase would show a value: with a tag, after a
        // label, before `bằng chữ`, inside brackets and as a loan's amount; in both locales.
        let mistakes = [
            "lương gross 30tr vùng 5 #an": "The region must be vùng 1, 2, 3 or 4",
            "Lương tháng 12: lương gross 30tr vùng 5": "The region must be vùng 1, 2, 3 or 4",
            "lương gross 30000000 vùng 5 bằng chữ": "The region must be vùng 1, 2, 3 or 4",
            "lương gross 30tr vùng 5 // ghi chú": "The region must be vùng 1, 2, 3 or 4",
            "lương gross (lương gross 30tr vùng 5)": "The region must be vùng 1, 2, 3 or 4",
            "lương gross ((lương gross 30tr vùng 5) + 1)": "The region must be vùng 1, 2, 3 or 4",
            "vay (lương gross 30tr vùng 5) 10%/năm 1 năm": "The region must be vùng 1, 2, 3 or 4",
            "lương gross 30tr 1,5 phụ thuộc #an": "The number of dependants must be a whole number from 0 to 99",
            "lương gross 30tr USD": "A salary is an amount in dong",
            "lương gross 30tr USD #an": "A salary is an amount in dong",
            "Lương: lương gross 30tr USD": "A salary is an amount in dong",
            "lương gross 30 USD bằng chữ": "A salary is an amount in dong",
            "lương gross (-1) #an": "A salary can't be negative",
            "lương gross (5%) bằng chữ": "A salary is an amount in dong",
            "lương gross (1 / 0)": "Division by zero",
            "lương gross (1 / 0) #an": "Division by zero",
            "Lương: lương gross (1 / 0)": "Division by zero",
            "lương gross (1 / 0) bằng chữ": "Division by zero",
            "lương net prev": "No previous value",
            "lương net prev #an": "No previous value",
            "Lương: lương net prev": "No previous value",
            "lương net prev bằng chữ": "No previous value",
        ]
        for (line, message) in mistakes {
            for locale in [vietnamese, english] {
                let line = locale == english ? line.replacingOccurrences(of: "1,5", with: "1.5") : line
                guard case .error(let diagnostic) = try XCTUnwrap(results(line, locale: locale).last).kind else {
                    XCTFail("\(locale.identifier) \(line): no error")
                    continue
                }
                XCTAssertEqual(diagnostic.message, message, "\(locale.identifier) \(line)")
            }
        }
        // Where the right phrase would leave the line text, so does the wrong one: no error, no calculation.
        for line in ["(lương gross 30tr vùng 5", "(lương gross 30tr vùng 5) đề xuất", "10 + (lương gross 30tr vùng 5) = 0",
                     "vay (lương gross 30tr vùng 5 +) 10%/năm 1 năm", "lương gross (lương gross 30tr vùng 5",
                     "lương gross (lương gross 30tr vùng 5) ghi chú"] {
            for locale in [vietnamese, english] {
                XCTAssertEqual(try results(line, locale: locale).last?.kind, .comment, "\(locale.identifier) \(line)")
            }
        }
        // A failing amount never drops out of a tag total unseen; the total counts the other lines.
        for locale in [vietnamese, english] {
            let lines = try results("lương gross (1 / 0) #an\n20tr vnd #an\n#an total", locale: locale)
            XCTAssertEqual(lines[0].kind, .error(Diagnostic(message: "Division by zero", range: SourceRange(location: 12, length: 7))),
                           locale.identifier)
            XCTAssertEqual(lines[2].kind, .value(.money(20_000_000, currencyCode: "VND")), locale.identifier)
        }
        // Unchanged: a word that holds nothing is a note, and an error outside the phrase is the calculation's, which
        // a tag makes text as it does for `30tr vnd - 1tr #an`.
        for locale in [vietnamese, english] {
            XCTAssertEqual(try results("lương gross abc #an", locale: locale).last?.kind, .comment, locale.identifier)
            XCTAssertEqual(try results("lương gross 30tr - 1tr #an", locale: locale).last?.kind,
                           try results("30tr vnd - 1tr #an", locale: locale).last?.kind, locale.identifier)
        }
        // So it never drops out of a settle-up unseen.
        let split = try results("lương gross 30tr vùng 5 #an\nlương gross 20tr #bình\nchia đều #an #bình")
        XCTAssertEqual(split[0].kind, .error(Diagnostic(message: "The region must be vùng 1, 2, 3 or 4", range: SourceRange(location: 22, length: 1))))
        // A sign or a word is not part of the phrase: these lines are notes, as on `main`.
        for line in ["lương gross -1tr", "lương gross 30tr vùng -1", "lương gross 30tr vùng V", "lương gross 30tr -1 phụ thuộc",
                     "lương gross 30tr vùng 2 1 phụ thuộc"] {
            XCTAssertEqual(try results(line).last?.kind, .comment, line)
        }
        XCTAssertEqual(try error("lương net (0 - 1)"), "A salary can't be negative")
        XCTAssertEqual(try error("lương gross (5%)"), "A salary is an amount in dong")
        // As on `main`, where these are notes.
        XCTAssertEqual(try results("lương gross 5%").last?.kind, .comment)
        XCTAssertEqual(try results("lương gross 30tr 1 phụ thuộc vùng").last?.kind, .comment)
        XCTAssertEqual(try error("x = -5tr\nlương gross x"), "A salary can't be negative")
        // A word that holds nothing makes the line a note, as in finance phrases.
        XCTAssertEqual(try results("lương gross abc").last?.kind, .comment)
    }

    // MARK: - Hover

    func testBreakdownOnHover() throws {
        let breakdown = try XCTUnwrap(results("lương gross 30tr 1 phụ thuộc").last?.salary)
        XCTAssertEqual(breakdown.explanation(formatter: formatter, locale: vietnamese), """
        Net salary from a gross of 30.000.000 ₫, 1 dependant, region I.
        Gross: 30.000.000 ₫
        Social insurance 8%: −2.400.000 ₫
        Health insurance 1,5%: −450.000 ₫
        Unemployment insurance 1%: −300.000 ₫
        Family deductions (15.500.000 ₫ + 1 × 6.200.000 ₫): −21.700.000 ₫
        Taxable income: 5.150.000 ₫
        Personal income tax: −257.500 ₫ (5% × 5.150.000 ₫ = 257.500 ₫)
        Net: 26.592.500 ₫
        Rules in force from 1/7/2026 to 31/12/2026, for a resident employee with a labour contract of three months or more.
        Basis: PIT law 109/2025/QH15 art. 9–10; social insurance law 41/2024/QH15 art. 31(1)(đ) and 33(1)(a); \
        health insurance decree 188/2025/NĐ-CP art. 6(1)(a) and health insurance law art. 14(5); \
        unemployment insurance decree 374/2025/NĐ-CP art. 4 and employment law 74/2025/QH15 art. 34(2); \
        base salary decree 161/2026/NĐ-CP; regional minimum wages decree 293/2025/NĐ-CP.
        Estimate: monthly salary, insurance on the full gross up to the caps, no allowances or tax-exempt income, \
        region I unless given.
        """)

        let capped = try XCTUnwrap(results("lương gross 120tr 1 phụ thuộc vùng 2").last?.salary)
        XCTAssertEqual(capped.explanation(formatter: formatter, locale: english), """
        Net salary from a gross of 120,000,000 ₫, 1 dependant, region II.
        Gross: 120,000,000 ₫
        Social insurance 8% of the cap 50,600,000 ₫ (20 × base salary 2,530,000 ₫): −4,048,000 ₫
        Health insurance 1.5% of the cap 50,600,000 ₫ (20 × base salary 2,530,000 ₫): −759,000 ₫
        Unemployment insurance 1% of the cap 94,600,000 ₫ (20 × region II minimum wage 4,730,000 ₫): −946,000 ₫
        Family deductions (15,500,000 ₫ + 1 × 6,200,000 ₫): −21,700,000 ₫
        Taxable income: 92,547,000 ₫
        Personal income tax: −18,264,100 ₫ (5% × 10,000,000 ₫ = 500,000 ₫; 10% × 20,000,000 ₫ = 2,000,000 ₫; \
        20% × 30,000,000 ₫ = 6,000,000 ₫; 30% × 32,547,000 ₫ = 9,764,100 ₫)
        Net: 95,982,900 ₫
        Rules in force from 1/7/2026 to 31/12/2026, for a resident employee with a labour contract of three months or more.
        Basis: PIT law 109/2025/QH15 art. 9–10; social insurance law 41/2024/QH15 art. 31(1)(đ) and 33(1)(a); \
        health insurance decree 188/2025/NĐ-CP art. 6(1)(a) and health insurance law art. 14(5); \
        unemployment insurance decree 374/2025/NĐ-CP art. 4 and employment law 74/2025/QH15 art. 34(2); \
        base salary decree 161/2026/NĐ-CP; regional minimum wages decree 293/2025/NĐ-CP.
        Estimate: monthly salary, insurance on the full gross up to the caps, no allowances or tax-exempt income, \
        region I unless given.
        """)

        let back = try XCTUnwrap(results("lương net 25tr").last?.salary)
        let text = back.explanation(formatter: formatter, locale: vietnamese)
        XCTAssertTrue(text.hasPrefix("Gross salary for a net of 25.000.000 ₫, 0 dependants, region I.\nGross: 28.491.620,11 ₫"), text)
        XCTAssertTrue(text.contains("Taxable income: 10.000.000 ₫"), text)
        XCTAssertTrue(text.contains("\nNet: 25.000.000 ₫\n"), text)
    }

    /// The figures of `docs/vietnamese-notes.md`, so a change to the law shows up in one place.
    func testTheLawInForce() {
        for law in SalaryLaw.rules {
            XCTAssertEqual(law.taxpayerDeduction, 15_500_000)
            XCTAssertEqual(law.dependantDeduction, 6_200_000)
            XCTAssertEqual(law.brackets.map(\.lower), [0, 10_000_000, 30_000_000, 60_000_000, 100_000_000])
            XCTAssertEqual(law.brackets.map(\.rate), [fixtureDecimal("0.05"), fixtureDecimal("0.1"), fixtureDecimal("0.2"),
                                                      fixtureDecimal("0.3"), fixtureDecimal("0.35")])
            XCTAssertEqual([law.socialRate, law.healthRate, law.unemploymentRate],
                           [fixtureDecimal("0.08"), fixtureDecimal("0.015"), fixtureDecimal("0.01")])
            XCTAssertEqual(law.socialCap, 50_600_000)
        }
        XCTAssertEqual(SalaryLaw.rules.map(\.inForceFrom), [[2026, 7, 1], [2027, 1, 1]])
        // Decree 293/2025/NĐ-CP, then decree 399/2026/NĐ-CP art. 3(1).
        XCTAssertEqual((1...4).map(december.unemploymentCap), [106_200_000, 94_600_000, 82_800_000, 74_000_000])
        XCTAssertEqual((1...4).map(january.unemploymentCap), [114_000_000, 101_600_000, 89_000_000, 80_800_000])
        XCTAssertEqual(january.regionalMinimumWages, [5_700_000, 5_080_000, 4_450_000, 4_040_000])
    }

    // MARK: - Rules by date

    private func value(_ note: String, on date: Date, file: StaticString = #filePath, line: UInt = #line) throws -> Decimal {
        let result = try XCTUnwrap(LunarPhraseTests.results(note, now: date).last, file: file, line: line)
        guard case .value(.money(let amount, "VND")) = result.kind else {
            XCTFail("\(note): \(result.kind)", file: file, line: line)
            return 0
        }
        return amount
    }

    /// The clock's day in Vietnam picks the rules: 120 million in region I loses more to unemployment insurance
    /// from January 2027, when the cap rises from 106,2 to 114 million.
    func testTheRulesOfTheDay() throws {
        let vietnam = LunarPhraseTests.vietnam
        func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = vietnam
            return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
        }
        XCTAssertEqual(try value("lương gross 120tr vùng 1", on: at(2026, 12, 31, 10)), 94_041_700)
        XCTAssertEqual(try value("lương gross 120tr vùng 1", on: at(2026, 12, 31, 23, 59)), 94_041_700)
        // 00:30 on 1 January in Vietnam is still 31 December in UTC.
        XCTAssertEqual(try value("lương gross 120tr vùng 1", on: at(2027, 1, 1, 0, 30)), 93_987_100)
        XCTAssertEqual(try value("lương gross 120tr vùng 1", on: at(2027, 3, 1, 10)), 93_987_100)
        // Before 1 July 2026 the first set, the earliest there is.
        XCTAssertEqual(try value("lương gross 120tr vùng 1", on: at(2026, 6, 30, 10)), 94_041_700)
        // Below both caps nothing changes.
        XCTAssertEqual(try value("lương gross 30tr", on: at(2027, 1, 1, 10)), 26_215_000)
        // Net to gross follows the same rules.
        let gross = try value("lương net 93987100 vnd vùng 1", on: at(2027, 1, 1, 10))
        XCTAssertLessThan(abs(gross - 120_000_000), fixtureDecimal("0.000001"))

        let hover = try XCTUnwrap(LunarPhraseTests.results("lương gross 120tr vùng 1", now: at(2027, 1, 1, 10)).last?.salary)
        let text = hover.explanation(formatter: formatter, locale: vietnamese)
        XCTAssertTrue(text.contains("Unemployment insurance 1% of the cap 114.000.000 ₫ (20 × region I minimum wage 5.700.000 ₫): −1.140.000 ₫\n"), text)
        XCTAssertTrue(text.contains("\nNet: 93.987.100 ₫\n"), text)
        XCTAssertTrue(text.contains("\nRules in force from 1/1/2027, for a resident employee with a labour contract of three months or more.\n"), text)
        XCTAssertTrue(text.contains("regional minimum wages decree 399/2026/NĐ-CP."), text)
    }

    /// `salary_check.py` with the minimum wages of decree 399/2026/NĐ-CP: around every new cap, every region.
    func testJanuary2027AgainstTheIndependentCalculation() throws {
        for (gross, dependants, region, expected) in Self.independent2027 {
            let breakdown = SalaryBreakdown(direction: .grossToNet, amount: Decimal(gross), dependants: dependants,
                                            region: region, law: january)
            XCTAssertEqual(breakdown.net, fixtureDecimal(expected), "\(gross) \(dependants) \(region)")
            let back = SalaryBreakdown(direction: .netToGross, amount: breakdown.net, dependants: dependants,
                                       region: region, law: january)
            XCTAssertLessThan(abs(back.gross - Decimal(gross)), fixtureDecimal("0.000001"), "\(gross) \(dependants) \(region)")
        }
    }

    // MARK: - Hover notes

    /// Below the region's minimum wage the result stays, with a line on why insurance may differ.
    func testBelowTheMinimumWage() throws {
        let low = try XCTUnwrap(results("lương gross 5tr vùng 1").last)
        XCTAssertEqual(low.kind, .value(.money(4_475_000, currencyCode: "VND")))
        let text = try XCTUnwrap(low.salary).explanation(formatter: formatter, locale: vietnamese)
        XCTAssertTrue(text.contains("\nBelow the region I minimum wage of 5.310.000 ₫ for full-month work, so insurance may differ.\n"), text)
        // A net phrase whose gross is below it.
        let net = try XCTUnwrap(results("lương net 2tr vùng 1").last?.salary).explanation(formatter: formatter, locale: vietnamese)
        XCTAssertTrue(net.contains("Below the region I minimum wage"), net)
        // At the minimum, and in a region whose minimum is lower, no such line.
        for line in ["lương gross 5310000 vùng 1", "lương gross 5tr vùng 2", "lương gross 30tr"] {
            let text = try XCTUnwrap(results(line).last?.salary).explanation(formatter: formatter, locale: vietnamese)
            XCTAssertFalse(text.contains("minimum wage of"), line)
        }
    }

    /// Each line of the breakdown is rounded on its own; the net says so when they don't add up to it.
    func testRoundedLines() throws {
        let odd = try XCTUnwrap(results("lương gross 30000001 vnd").last?.salary).explanation(formatter: formatter, locale: english)
        XCTAssertTrue(odd.contains("\nNet: 26,215,000.81 ₫ (rounded)\n"), odd)
        let even = try XCTUnwrap(results("lương gross 30tr").last?.salary).explanation(formatter: formatter, locale: english)
        XCTAssertTrue(even.contains("\nNet: 26,215,000 ₫\n"), even)
    }

    // MARK: - Nesting

    /// Counts the gold prices a note reads: each time an amount of gold is worked out.
    private final class CountingGold: GoldPriceProviding, @unchecked Sendable {
        private let lock = NSLock()
        private var reads = 0
        var count: Int { lock.withLock { reads } }

        func quote(for type: GoldType) -> GoldQuote? {
            lock.withLock { reads += 1 }
            return GoldFixtures.snapshot().quote(for: type)
        }
    }

    /// A salary of a salary works each amount out once, however deep: the gold at the bottom of 20 phrases is
    /// read as often as under one. No clock measures it.
    func testNestedPhrasesWorkEachAmountOutOnce() throws {
        func reads(depth: Int) throws -> (count: Int, value: LineResult.Kind?) {
            let gold = CountingGold()
            let base = AcceptanceEnvironment.context(units: TallyUnits(), dates: CalendarDateEvaluator())
            let context = EvaluationContext(units: base.units, exchangeRates: base.exchangeRates, dates: base.dates,
                                            clock: base.clock, timeZones: base.timeZones, gold: gold)
            var line = "1 lượng vàng SJC"
            for _ in 0..<depth { line = "lương gross (\(line))" }
            let results = try TallyEvaluator(parser: TallyParser(locale: vietnamese)).evaluate(line, context: context)
            return (gold.count, results.last?.kind)
        }
        let one = try reads(depth: 1)
        guard case .value = one.value else { return XCTFail("\(String(describing: one.value))") }
        let deep = try reads(depth: 20)
        guard case .value = deep.value else { return XCTFail("\(String(describing: deep.value))") }
        // As many reads as under one phrase; the old evaluation read it three times more for each level.
        XCTAssertEqual(deep.count, one.count)
        XCTAssertLessThanOrEqual(one.count, 2)
    }

    static let independent: [(Int, Int, Int, String)] = [
        (17318435, 0, 1, "15499999.325"),  // taxable 0M, 0 dep
        (17318437, 0, 1, "15500001.05925"),  // taxable 0M, 0 dep
        (28491620, 0, 1, "24999999.905"),  // taxable 10M, 0 dep
        (28491622, 0, 1, "25000001.521"),  // taxable 10M, 0 dep
        (50815151, 0, 1, "42999999.541"),  // taxable 30M, 0 dep
        (50815153, 0, 1, "43000001.176"),  // taxable 30M, 0 dep
        (81118181, 0, 1, "66999999.352"),  // taxable 60M, 0 dep
        (81118183, 0, 1, "67000000.819"),  // taxable 60M, 0 dep
        (121368999, 0, 1, "94999999.3"),  // taxable 100M, 0 dep
        (121369001, 0, 1, "95000000.65"),  // taxable 100M, 0 dep
        (24245810, 1, 1, "21699999.95"),  // taxable 0M, 1 dep
        (24245812, 1, 1, "21700001.653"),  // taxable 0M, 1 dep
        (35418994, 1, 1, "31199999.6485"),  // taxable 10M, 1 dep
        (35418996, 1, 1, "31200001.278"),  // taxable 10M, 1 dep
        (57077777, 1, 1, "49199999.307"),  // taxable 30M, 1 dep
        (57077779, 1, 1, "49200000.968"),  // taxable 30M, 1 dep
        (87380808, 1, 1, "73199999.936"),  // taxable 60M, 1 dep
        (87380810, 1, 1, "73200001.33"),  // taxable 60M, 1 dep
        (127569000, 1, 1, "101200000"),  // taxable 100M, 1 dep
        (127569002, 1, 1, "101200001.3"),  // taxable 100M, 1 dep
        (31173184, 2, 1, "27899999.68"),  // taxable 0M, 2 dep
        (31173186, 2, 1, "27900001.3965"),  // taxable 0M, 2 dep
        (42346368, 2, 1, "37399999.392"),  // taxable 10M, 2 dep
        (42346370, 2, 1, "37400001.035"),  // taxable 10M, 2 dep
        (63340404, 2, 1, "55399999.964"),  // taxable 30M, 2 dep
        (63340406, 2, 1, "55400001.552"),  // taxable 30M, 2 dep
        (93643434, 2, 1, "79399999.728"),  // taxable 60M, 2 dep
        (93643436, 2, 1, "79400001.148"),  // taxable 60M, 2 dep
        (133769000, 2, 1, "107400000"),  // taxable 100M, 2 dep
        (133769002, 2, 1, "107400001.3"),  // taxable 100M, 2 dep
        (38100558, 3, 1, "34099999.41"),  // taxable 0M, 3 dep
        (38100560, 3, 1, "34100001.14"),  // taxable 0M, 3 dep
        (49273743, 3, 1, "43599999.98575"),  // taxable 10M, 3 dep
        (49273745, 3, 1, "43600001.5975"),  // taxable 10M, 3 dep
        (69603030, 3, 1, "61599999.73"),  // taxable 30M, 3 dep
        (69603032, 3, 1, "61600001.344"),  // taxable 30M, 3 dep
        (99906060, 3, 1, "85599999.52"),  // taxable 60M, 3 dep
        (99906062, 3, 1, "85600000.966"),  // taxable 60M, 3 dep
        (139968999, 3, 1, "113599999.3"),  // taxable 100M, 3 dep
        (139969001, 3, 1, "113600000.65"),  // taxable 100M, 3 dep
        (45027932, 4, 1, "40299999.14"),  // taxable 0M, 4 dep
        (45027934, 4, 1, "40300000.8835"),  // taxable 0M, 4 dep
        (55663636, 4, 1, "49799999.658"),  // taxable 10M, 4 dep
        (55663638, 4, 1, "49800001.458"),  // taxable 10M, 4 dep
        (75865656, 4, 1, "67799999.496"),  // taxable 30M, 4 dep
        (75865658, 4, 1, "67800001.136"),  // taxable 30M, 4 dep
        (106168686, 4, 1, "91799999.312"),  // taxable 60M, 4 dep
        (106168688, 4, 1, "91800000.784"),  // taxable 60M, 4 dep
        (146169000, 4, 1, "119800000"),  // taxable 100M, 4 dep
        (146169002, 4, 1, "119800001.3"),  // taxable 100M, 4 dep
        (50599999, 0, 1, "42808299.1945"),  // cap region 1
        (50600000, 0, 1, "42808300"),  // cap region 1
        (50600001, 0, 1, "42808300.891"),  // cap region 1
        (106199999, 0, 1, "84381699.307"),  // cap region 1
        (106200000, 0, 1, "84381700"),  // cap region 1
        (106200001, 0, 1, "84381700.7"),  // cap region 1
        (156200000, 0, 1, "117640150"),  // cap region 1
        (50599999, 0, 2, "42808299.1945"),  // cap region 2
        (50600000, 0, 2, "42808300"),  // cap region 2
        (50600001, 0, 2, "42808300.891"),  // cap region 2
        (94599999, 0, 2, "76342899.307"),  // cap region 2
        (94600000, 0, 2, "76342900"),  // cap region 2
        (94600001, 0, 2, "76342900.7"),  // cap region 2
        (144600000, 0, 2, "110175550"),  // cap region 2
        (50599999, 0, 3, "42808299.1945"),  // cap region 3
        (50600000, 0, 3, "42808300"),  // cap region 3
        (50600001, 0, 3, "42808300.891"),  // cap region 3
        (82799999, 0, 3, "68165499.307"),  // cap region 3
        (82800000, 0, 3, "68165500"),  // cap region 3
        (82800001, 0, 3, "68165500.7"),  // cap region 3
        (132800000, 0, 3, "102582250"),  // cap region 3
        (50599999, 0, 4, "42808299.1945"),  // cap region 4
        (50600000, 0, 4, "42808300"),  // cap region 4
        (50600001, 0, 4, "42808300.891"),  // cap region 4
        (73999999, 0, 4, "61362399.208"),  // cap region 4
        (74000000, 0, 4, "61362400"),  // cap region 4
        (74000001, 0, 4, "61362400.8"),  // cap region 4
        (124000000, 0, 4, "96919450"),  // cap region 4
        (5000000, 0, 1, "4475000"),  // 0 dep region 1
        (5000000, 0, 2, "4475000"),  // 0 dep region 2
        (5000000, 0, 3, "4475000"),  // 0 dep region 3
        (5000000, 0, 4, "4475000"),  // 0 dep region 4
        (15000000, 0, 1, "13425000"),  // 0 dep region 1
        (15000000, 0, 2, "13425000"),  // 0 dep region 2
        (15000000, 0, 3, "13425000"),  // 0 dep region 3
        (15000000, 0, 4, "13425000"),  // 0 dep region 4
        (30000000, 0, 1, "26215000"),  // 0 dep region 1
        (30000000, 0, 2, "26215000"),  // 0 dep region 2
        (30000000, 0, 3, "26215000"),  // 0 dep region 3
        (30000000, 0, 4, "26215000"),  // 0 dep region 4
        (45000000, 0, 1, "38297500"),  // 0 dep region 1
        (45000000, 0, 2, "38297500"),  // 0 dep region 2
        (45000000, 0, 3, "38297500"),  // 0 dep region 3
        (45000000, 0, 4, "38297500"),  // 0 dep region 4
        (70000000, 0, 1, "58194400"),  // 0 dep region 1
        (70000000, 0, 2, "58194400"),  // 0 dep region 2
        (70000000, 0, 3, "58194400"),  // 0 dep region 3
        (70000000, 0, 4, "58194400"),  // 0 dep region 4
        (150000000, 0, 1, "113610150"),  // 0 dep region 1
        (150000000, 0, 2, "113685550"),  // 0 dep region 2
        (150000000, 0, 3, "113762250"),  // 0 dep region 3
        (150000000, 0, 4, "113819450"),  // 0 dep region 4
        (5000000, 1, 1, "4475000"),  // 1 dep region 1
        (5000000, 1, 2, "4475000"),  // 1 dep region 2
        (5000000, 1, 3, "4475000"),  // 1 dep region 3
        (5000000, 1, 4, "4475000"),  // 1 dep region 4
        (15000000, 1, 1, "13425000"),  // 1 dep region 1
        (15000000, 1, 2, "13425000"),  // 1 dep region 2
        (15000000, 1, 3, "13425000"),  // 1 dep region 3
        (15000000, 1, 4, "13425000"),  // 1 dep region 4
        (30000000, 1, 1, "26592500"),  // 1 dep region 1
        (30000000, 1, 2, "26592500"),  // 1 dep region 2
        (30000000, 1, 3, "26592500"),  // 1 dep region 3
        (30000000, 1, 4, "26592500"),  // 1 dep region 4
        (45000000, 1, 1, "38917500"),  // 1 dep region 1
        (45000000, 1, 2, "38917500"),  // 1 dep region 2
        (45000000, 1, 3, "38917500"),  // 1 dep region 3
        (45000000, 1, 4, "38917500"),  // 1 dep region 4
        (70000000, 1, 1, "59434400"),  // 1 dep region 1
        (70000000, 1, 2, "59434400"),  // 1 dep region 2
        (70000000, 1, 3, "59434400"),  // 1 dep region 3
        (70000000, 1, 4, "59434400"),  // 1 dep region 4
        (150000000, 1, 1, "115780150"),  // 1 dep region 1
        (150000000, 1, 2, "115855550"),  // 1 dep region 2
        (150000000, 1, 3, "115932250"),  // 1 dep region 3
        (150000000, 1, 4, "115989450"),  // 1 dep region 4
        (5000000, 2, 1, "4475000"),  // 2 dep region 1
        (5000000, 2, 2, "4475000"),  // 2 dep region 2
        (5000000, 2, 3, "4475000"),  // 2 dep region 3
        (5000000, 2, 4, "4475000"),  // 2 dep region 4
        (15000000, 2, 1, "13425000"),  // 2 dep region 1
        (15000000, 2, 2, "13425000"),  // 2 dep region 2
        (15000000, 2, 3, "13425000"),  // 2 dep region 3
        (15000000, 2, 4, "13425000"),  // 2 dep region 4
        (30000000, 2, 1, "26850000"),  // 2 dep region 1
        (30000000, 2, 2, "26850000"),  // 2 dep region 2
        (30000000, 2, 3, "26850000"),  // 2 dep region 3
        (30000000, 2, 4, "26850000"),  // 2 dep region 4
        (45000000, 2, 1, "39537500"),  // 2 dep region 1
        (45000000, 2, 2, "39537500"),  // 2 dep region 2
        (45000000, 2, 3, "39537500"),  // 2 dep region 3
        (45000000, 2, 4, "39537500"),  // 2 dep region 4
        (70000000, 2, 1, "60674400"),  // 2 dep region 1
        (70000000, 2, 2, "60674400"),  // 2 dep region 2
        (70000000, 2, 3, "60674400"),  // 2 dep region 3
        (70000000, 2, 4, "60674400"),  // 2 dep region 4
        (150000000, 2, 1, "117950150"),  // 2 dep region 1
        (150000000, 2, 2, "118025550"),  // 2 dep region 2
        (150000000, 2, 3, "118102250"),  // 2 dep region 3
        (150000000, 2, 4, "118159450"),  // 2 dep region 4
        (5000000, 3, 1, "4475000"),  // 3 dep region 1
        (5000000, 3, 2, "4475000"),  // 3 dep region 2
        (5000000, 3, 3, "4475000"),  // 3 dep region 3
        (5000000, 3, 4, "4475000"),  // 3 dep region 4
        (15000000, 3, 1, "13425000"),  // 3 dep region 1
        (15000000, 3, 2, "13425000"),  // 3 dep region 2
        (15000000, 3, 3, "13425000"),  // 3 dep region 3
        (15000000, 3, 4, "13425000"),  // 3 dep region 4
        (30000000, 3, 1, "26850000"),  // 3 dep region 1
        (30000000, 3, 2, "26850000"),  // 3 dep region 2
        (30000000, 3, 3, "26850000"),  // 3 dep region 3
        (30000000, 3, 4, "26850000"),  // 3 dep region 4
        (45000000, 3, 1, "39966250"),  // 3 dep region 1
        (45000000, 3, 2, "39966250"),  // 3 dep region 2
        (45000000, 3, 3, "39966250"),  // 3 dep region 3
        (45000000, 3, 4, "39966250"),  // 3 dep region 4
        (70000000, 3, 1, "61914400"),  // 3 dep region 1
        (70000000, 3, 2, "61914400"),  // 3 dep region 2
        (70000000, 3, 3, "61914400"),  // 3 dep region 3
        (70000000, 3, 4, "61914400"),  // 3 dep region 4
        (150000000, 3, 1, "120120150"),  // 3 dep region 1
        (150000000, 3, 2, "120195550"),  // 3 dep region 2
        (150000000, 3, 3, "120272250"),  // 3 dep region 3
        (150000000, 3, 4, "120329450"),  // 3 dep region 4
        (5000000, 4, 1, "4475000"),  // 4 dep region 1
        (5000000, 4, 2, "4475000"),  // 4 dep region 2
        (5000000, 4, 3, "4475000"),  // 4 dep region 3
        (5000000, 4, 4, "4475000"),  // 4 dep region 4
        (15000000, 4, 1, "13425000"),  // 4 dep region 1
        (15000000, 4, 2, "13425000"),  // 4 dep region 2
        (15000000, 4, 3, "13425000"),  // 4 dep region 3
        (15000000, 4, 4, "13425000"),  // 4 dep region 4
        (30000000, 4, 1, "26850000"),  // 4 dep region 1
        (30000000, 4, 2, "26850000"),  // 4 dep region 2
        (30000000, 4, 3, "26850000"),  // 4 dep region 3
        (30000000, 4, 4, "26850000"),  // 4 dep region 4
        (45000000, 4, 1, "40275000"),  // 4 dep region 1
        (45000000, 4, 2, "40275000"),  // 4 dep region 2
        (45000000, 4, 3, "40275000"),  // 4 dep region 3
        (45000000, 4, 4, "40275000"),  // 4 dep region 4
        (70000000, 4, 1, "62573700"),  // 4 dep region 1
        (70000000, 4, 2, "62573700"),  // 4 dep region 2
        (70000000, 4, 3, "62573700"),  // 4 dep region 3
        (70000000, 4, 4, "62573700"),  // 4 dep region 4
        (150000000, 4, 1, "122290150"),  // 4 dep region 1
        (150000000, 4, 2, "122365550"),  // 4 dep region 2
        (150000000, 4, 3, "122442250"),  // 4 dep region 3
        (150000000, 4, 4, "122499450"),  // 4 dep region 4
    ]
    /// Gross, dependants, region and the net under the rules from 1 January 2027, from `salary_check.py` with the
    /// minimum wages of decree 399/2026/NĐ-CP.
    static let independent2027: [(Int, Int, Int, String)] = [
        (113999999, 0, 1, "89787099.307"),
        (114000000, 0, 1, "89787100"),
        (114000001, 0, 1, "89787100.7"),
        (164000000, 0, 1, "122659450"),
        (30000000, 0, 1, "26215000"),
        (113999999, 2, 1, "93507099.307"),
        (114000000, 2, 1, "93507100"),
        (114000001, 2, 1, "93507100.7"),
        (164000000, 2, 1, "126999450"),
        (30000000, 2, 1, "26850000"),
        (101599999, 0, 2, "81193899.307"),
        (101600000, 0, 2, "81193900"),
        (101600001, 0, 2, "81193900.7"),
        (151600000, 0, 2, "114680050"),
        (30000000, 0, 2, "26215000"),
        (101599999, 2, 2, "84913899.307"),
        (101600000, 2, 2, "84913900"),
        (101600001, 2, 2, "84913900.7"),
        (151600000, 2, 2, "119020050"),
        (30000000, 2, 2, "26850000"),
        (88999999, 0, 3, "72462099.307"),
        (89000000, 0, 3, "72462100"),
        (89000001, 0, 3, "72462100.7"),
        (139000000, 0, 3, "106571950"),
        (30000000, 0, 3, "26215000"),
        (88999999, 2, 3, "75722399.208"),
        (89000000, 2, 3, "75722400"),
        (89000001, 2, 3, "75722400.8"),
        (139000000, 2, 3, "110911950"),
        (30000000, 2, 3, "26850000"),
        (80799999, 0, 4, "66747999.208"),
        (80800000, 0, 4, "66748000"),
        (80800001, 0, 4, "66748000.8"),
        (130800000, 0, 4, "101295250"),
        (30000000, 0, 4, "26215000"),
        (80799999, 2, 4, "69227999.208"),
        (80800000, 2, 4, "69228000"),
        (80800001, 2, 4, "69228000.8"),
        (130800000, 2, 4, "105499500"),
        (30000000, 2, 4, "26850000"),
    ]
}
