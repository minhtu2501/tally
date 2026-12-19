import Foundation
import TallyEngine
import XCTest

final class VietnameseAmountShorthandTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let english = Locale(identifier: "en_US")
    private let formatter = TallyFormatter(precision: 6)

    // MARK: - Baseline regressions (must pass before and after parser changes)

    func testBaselineNonMoneyVietnameseSentencesStayPlainText() throws {
        let plainTextLines = [
            "2 củ cà rốt 15K #an",
            "3 cành hoa 50K",
            "3 cành hoa 50K #an",
            "mua 2 củ khoai",
            "mua 2 củ khoai #an",
            "2 củ khoai + 3 củ cà rốt",
            "xem tr. 5",
            "2 tr em",
            "1 triệu người",
            "hơn 2 tỷ dân",
            "2 triệu rưỡi người",
            "1 tỷ 200 triệu người",
            "2 củ cà rốt",
            "3 cành đào ngày Tết",
            "gửi mẹ 2tr",
            "góp vốn mở quán 200tr",
            "Tiền điện: 1tr850 + 2tr400 + 350K + 150K = 4tr750",
            "9tr000 (tương đương 5% / tổng 180.000)",
        ]
        for line in plainTextLines {
            for locale in [vietnamese, english] {
                let result = try evaluateSingle(line, locale: locale)
                XCTAssertEqual(result.kind, .comment, "[\(locale.identifier)] Expected plain text for: \(line)")
                XCTAssertFalse(result.tokens.contains { $0.kind == .invalid }, "[\(locale.identifier)] Unexpected invalid token for: \(line)")
            }
        }

        // Abbreviation `tr.` alone or after a number never evaluates to a scaled amount.
        for abbreviation in ["tr.", "2 tr.", "2tr."] {
            let result = try evaluateSingle(abbreviation, locale: vietnamese)
            if case .value = result.kind {
                XCTFail("Abbreviation should not evaluate to a value: \(abbreviation) -> \(result.kind)")
            }
        }
    }

    func testBaselineLabelsTaggedLinesAndExistingScalesUnchanged() throws {
        XCTAssertEqual(try unwrapNumber(try evaluateSingle("Tạm ứng: 2500000", locale: vietnamese)), 2_500_000)
        XCTAssertEqual(try unwrapNumber(try evaluateSingle("Gửi mẹ: 200K", locale: vietnamese)), 200_000)
        XCTAssertEqual(try unwrapNumber(try evaluateSingle("2 củ cà rốt: 15K #an", locale: vietnamese)), 15_000)
        XCTAssertEqual(try unwrapNumber(try evaluateSingle("3 cành hoa: 50K", locale: vietnamese)), 50_000)
        XCTAssertEqual(try unwrapNumber(try evaluateSingle("Ăn tối 300K #an", locale: vietnamese)), 300_000)
        XCTAssertEqual(try unwrapNumber(try evaluateSingle("250K + 640K", locale: vietnamese)), 890_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("640 K vnd", locale: vietnamese), currency: "VND"), 640_000)
        XCTAssertEqual(try unwrapNumber(try evaluateSingle("2 M", locale: vietnamese)), 2_000_000)

        for ambiguous in ["Phòng 2 300K #an", "Cà phê 2 ly 80K #an", "2 người ăn 300K #an"] {
            XCTAssertEqual(try evaluateSingle(ambiguous, locale: vietnamese).kind, .comment, ambiguous)
        }
    }

    func testBaselineExistingFinancePhrasesUnchanged() throws {
        let monthly = try unwrapMoney(try evaluateSingle("vay 500tr lãi 9% 20 năm", locale: vietnamese), currency: "VND")
        XCTAssertEqual(formatter.format(.money(monthly, currencyCode: "VND"), locale: vietnamese), "4.498.629,78 ₫")

        // Rate-first and term-first without `lãi` must not confuse rate/term with trailing shorthand digits.
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("vay 500tr 9% 20 năm", locale: vietnamese), currency: "VND"), monthly)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("vay 500tr 20 năm 9%", locale: vietnamese), currency: "VND"), monthly)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("vay 500 triệu 20 năm 9%", locale: vietnamese), currency: "VND"), monthly)

        let billionLoan = try unwrapMoney(try evaluateSingle("vay 1,5 tỷ lãi 8,25% 15 năm", locale: vietnamese), currency: "VND")
        XCTAssertEqual(formatter.format(.money(billionLoan, currencyCode: "VND"), locale: vietnamese), "14.552.105,37 ₫")

        XCTAssertEqual(try unwrapMoney(try evaluateSingle("gửi 200tr 6% 3 năm", locale: vietnamese), currency: "VND"), 238_203_200)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("gửi 200tr 3 năm 6%", locale: vietnamese), currency: "VND"), 238_203_200)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("lãi đơn 100tr 6% 6 tháng", locale: vietnamese), currency: "VND"), 3_000_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("lãi kép 100tr 6% 3 năm", locale: vietnamese), currency: "VND"), 19_101_600)

        let monthlySaving = try unwrapMoney(try evaluateSingle("góp 5tr/tháng 8% 10 năm", locale: vietnamese), currency: "VND")
        XCTAssertEqual(formatter.format(.money(monthlySaving, currencyCode: "VND"), locale: vietnamese), "914.730.175,91 ₫")

        let totalInterest = try unwrapMoney(try evaluateSingle("tổng lãi vay 500tr 9% 20 năm", locale: vietnamese), currency: "VND")
        XCTAssertEqual(formatter.format(.money(totalInterest, currencyCode: "VND"), locale: vietnamese), "579.671.147,02 ₫")
    }

    func testBaselineUserVariablesWithScaleNamesWin() throws {
        let document = """
        tr = 10
        tr + 5
        triệu = 20
        triệu * 2
        tỷ = 3
        tỷ + 4
        tỉ = 6
        tỉ / 2
        nghìn = 7
        nghìn + 1
        ngàn = 8
        ngàn - 3
        củ = 9
        củ * 3
        cành = 4
        cành + 6
        rưỡi = 5
        rưỡi * 2
        tr2 = 12
        tr2 + 8
        """
        let results = try evaluateDocument(document, locale: vietnamese)
        let expected: [Decimal] = [10, 15, 20, 40, 3, 7, 6, 3, 7, 8, 8, 5, 9, 27, 4, 10, 5, 10, 12, 20]
        XCTAssertEqual(results.count, expected.count)
        for (idx, value) in expected.enumerated() {
            XCTAssertEqual(try unwrapNumber(results[idx]), value, "Line \(idx + 1)")
        }
    }

    // MARK: - 1. Scale units: glued, spaced, accented, unaccented, case, NFD, locale decimals

    func testUnitsAsScalesAcrossSpellingCaseUnicodeAndLocales() throws {
        let sharedCases: [(String, Decimal)] = [
            // Million
            ("2tr", 2_000_000),
            ("2 tr", 2_000_000),
            ("2TR", 2_000_000),
            ("2Tr", 2_000_000),
            ("2 triệu", 2_000_000),
            ("2triệu", 2_000_000),
            ("2 trieu", 2_000_000),
            ("2trieu", 2_000_000),
            ("2 TRIỆU", 2_000_000),
            ("2 TRIEU", 2_000_000),
            ("2 trie\u{0323}\u{0302}u", 2_000_000), // NFD
            // Billion
            ("3 tỷ", 3_000_000_000),
            ("3tỷ", 3_000_000_000),
            ("3 tỉ", 3_000_000_000),
            ("3tỉ", 3_000_000_000),
            ("3 ty", 3_000_000_000),
            ("3ty", 3_000_000_000),
            ("3 ti", 3_000_000_000),
            ("3ti", 3_000_000_000),
            ("3 TỶ", 3_000_000_000),
            ("3 TỈ", 3_000_000_000),
            ("3 ty\u{0309}", 3_000_000_000), // NFD
            ("3 ti\u{0309}", 3_000_000_000), // NFD
            // Thousand
            ("50 nghìn", 50_000),
            ("50nghìn", 50_000),
            ("50 nghin", 50_000),
            ("50nghin", 50_000),
            ("50 ngàn", 50_000),
            ("50ngàn", 50_000),
            ("50 ngan", 50_000),
            ("50ngan", 50_000),
            ("50 NGHÌN", 50_000),
            ("50 NGÀN", 50_000),
            ("50 nghi\u{0300}n", 50_000), // NFD
            ("50 nga\u{0300}n", 50_000), // NFD
            // Slang: củ (million), cành (thousand)
            ("18 củ", 18_000_000),
            ("18củ", 18_000_000),
            ("18 cu", 18_000_000),
            ("18cu", 18_000_000),
            ("18 CỦ", 18_000_000),
            ("18 cu\u{0309}", 18_000_000), // NFD
            ("500 cành", 500_000),
            ("500cành", 500_000),
            ("500 canh", 500_000),
            ("500canh", 500_000),
            ("500 CÀNH", 500_000),
            ("500 ca\u{0300}nh", 500_000), // NFD
        ]
        for (line, expected) in sharedCases {
            for locale in [vietnamese, english] {
                XCTAssertEqual(try unwrapNumber(try evaluateSingle(line, locale: locale)), expected, "[\(locale.identifier)] \(line)")
            }
        }

        // Locale decimal and grouping separators
        let viLocaleCases: [(String, Decimal)] = [
            ("1,5tr", 1_500_000),
            ("1,5 triệu", 1_500_000),
            ("2,25 tỷ", 2_250_000_000),
            ("0,5 củ", 500_000),
            ("1,5 cành", 1_500),
            ("1.000tr", 1_000_000_000),
        ]
        for (line, expected) in viLocaleCases {
            XCTAssertEqual(try unwrapNumber(try evaluateSingle(line, locale: vietnamese)), expected, line)
        }

        let enLocaleCases: [(String, Decimal)] = [
            ("1.5tr", 1_500_000),
            ("1.5 triệu", 1_500_000),
            ("2.25 tỷ", 2_250_000_000),
            ("0.5 củ", 500_000),
            (".5tr", 500_000),
            ("1,000tr", 1_000_000_000),
        ]
        for (line, expected) in enLocaleCases {
            XCTAssertEqual(try unwrapNumber(try evaluateSingle(line, locale: english)), expected, line)
        }
    }

    // MARK: - 2. Trailing-digit shorthand & additive spoken forms

    func testTrailingDigitShorthandGluedAndSpaced() throws {
        let cases: [(String, Decimal)] = [
            ("1tr2", 1_200_000),
            ("1tr25", 1_250_000),
            ("1tr250", 1_250_000),
            ("1tr05", 1_050_000),
            ("1tr050", 1_050_000),
            ("9tr000", 9_000_000),
            ("0tr5", 500_000),
            ("1TR25", 1_250_000),
            ("1tr 2", 1_200_000),
            ("1 tr 2", 1_200_000),
            ("1 tr 25", 1_250_000),
            ("1 tr 250", 1_250_000),
            ("1 triệu 2", 1_200_000),
            ("1triệu2", 1_200_000),
            ("1 trieu 25", 1_250_000),
            ("1 tỷ 2", 1_200_000_000),
            ("1tỷ2", 1_200_000_000),
            ("2 tỷ 35", 2_350_000_000),
            ("2 tỷ 05", 2_050_000_000),
            ("2 tỉ 35", 2_350_000_000),
            ("1 ty 2", 1_200_000_000),
            ("1 ti 2", 1_200_000_000),
            ("1 củ 2", 1_200_000),
            ("1củ25", 1_250_000),
            ("1 cu 2", 1_200_000),
            ("1 cành 5", 1_500),
            ("1cành25", 1_250),
            ("1 nghìn 5", 1_500),
            ("1 ngàn 250", 1_250),
            ("-1tr2", -1_200_000),
        ]
        for (line, expected) in cases {
            for locale in [vietnamese, english] {
                XCTAssertEqual(try unwrapNumber(try evaluateSingle(line, locale: locale)), expected, "[\(locale.identifier)] \(line)")
            }
        }

        // Malformed combinations must not produce nonsense values
        for rejected in ["1,5tr2", "1,5 triệu rưỡi", "1tr2 rưỡi", "1tr2a", "1 cành 1234"] {
            let result = try evaluateSingle(rejected, locale: vietnamese)
            if case .value = result.kind {
                XCTFail("Expected non-value for malformed shorthand \(rejected), got \(result.kind)")
            }
        }
    }

    func testAdditiveSpokenForms() throws {
        let cases: [(String, Decimal)] = [
            ("1 tỷ 200 triệu", 1_200_000_000),
            ("1 tỷ 50 triệu", 1_050_000_000),
            ("1 tỷ 5 triệu", 1_005_000_000),
            ("1 tỷ 200tr", 1_200_000_000),
            ("1 ty 200 trieu", 1_200_000_000),
            ("1 tỷ 200 triệu 500 nghìn", 1_200_500_000),
            ("1 tỷ 200 triệu 500K", 1_200_500_000),
            ("1 tỷ 500K", 1_000_500_000),
            ("2tr 500K", 2_500_000),
            ("2tr 500k", 2_500_000),
            ("2tr 500 K", 2_500_000),
            ("2 triệu 500 nghìn", 2_500_000),
            ("2 triệu 500 ngàn", 2_500_000),
            ("2 củ 500 cành", 2_500_000),
            ("1 tỷ 2 triệu rưỡi", 1_002_500_000),
            ("-1 tỷ 200 triệu", -1_200_000_000),
        ]
        for (line, expected) in cases {
            XCTAssertEqual(try unwrapNumber(try evaluateSingle(line, locale: vietnamese)), expected, line)
        }

        // Out-of-range sub-component is rejected
        let badAdditive = try evaluateSingle("1 tỷ 2000 triệu", locale: vietnamese)
        if case .value = badAdditive.kind {
            XCTFail("Expected non-value for 1 tỷ 2000 triệu, got \(badAdditive.kind)")
        }
    }

    // MARK: - 3. `rưỡi` and slang

    func testRuoiAndSlangForms() throws {
        let cases: [(String, Decimal)] = [
            ("2 triệu rưỡi", 2_500_000),
            ("2tr rưỡi", 2_500_000),
            ("2 tr rưỡi", 2_500_000),
            ("2 trieu ruoi", 2_500_000),
            ("2 TRIỆU RƯỠI", 2_500_000),
            ("2 trie\u{0323}\u{0302}u ru\u{031B}o\u{031B}\u{0303}i", 2_500_000), // NFD
            ("1 tỷ rưỡi", 1_500_000_000),
            ("1 tỉ rưỡi", 1_500_000_000),
            ("1 ty ruoi", 1_500_000_000),
            ("4 củ rưỡi", 4_500_000),
            ("4 cu ruoi", 4_500_000),
            ("2 nghìn rưỡi", 2_500),
            ("2 ngàn rưỡi", 2_500),
            ("2 cành rưỡi", 2_500),
            ("-2 triệu rưỡi", -2_500_000),
        ]
        for (line, expected) in cases {
            for locale in [vietnamese, english] {
                XCTAssertEqual(try unwrapNumber(try evaluateSingle(line, locale: locale)), expected, "[\(locale.identifier)] \(line)")
            }
        }
    }

    // MARK: - 4. AI-trial sentences, arithmetic, brackets, percentages, currencies

    func testDirectExpressionsFromAITrialAndArithmetic() throws {
        let cases: [(String, Decimal)] = [
            ("1tr2 / 5 - 10%", 216_000),
            ("2tr - 20% + 8%", 1_728_000),
            ("18 củ + 2 củ - 4 củ rưỡi", 15_500_000),
            ("500 cành + 350 cành", 850_000),
            ("1 tỷ 2 * 30%", 360_000_000),
            ("2 triệu rưỡi + 300K", 2_800_000),
            ("1tr2 + 300K", 1_500_000),
            ("2tr * 3", 6_000_000),
            ("2tr x 3", 6_000_000),
            ("3x2tr", 6_000_000),
            ("(1tr2 + 300K) / 5", 300_000),
            ("2 * (1 tỷ 2 - 200tr)", 2_000_000_000),
            ("(2 triệu rưỡi) / 5", 500_000),
            ("15% of 1 tỷ 2", 180_000_000),
            ("20% of 2 triệu rưỡi", 500_000),
            ("2tr plus 500 nghìn", 2_500_000),
            ("2tr minus 500 cành", 1_500_000),
            ("1tr2 % 500K", 200_000),
            ("2tr(nhà) + 1tr2(xe)", 3_200_000),
        ]
        for (line, expected) in cases {
            XCTAssertEqual(try unwrapNumber(try evaluateSingle(line, locale: vietnamese)), expected, line)
        }

        // Percent ratio
        let ratio = try evaluateSingle("500 nghìn as a % of 2 triệu", locale: vietnamese)
        XCTAssertEqual(ratio.kind, .value(.percentage(fixtureDecimal("0.25"))))
    }

    func testExplicitCurrenciesAndConversions() throws {
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("2tr vnd", locale: vietnamese), currency: "VND"), 2_000_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("2tr VND", locale: vietnamese), currency: "VND"), 2_000_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("2tr₫", locale: vietnamese), currency: "VND"), 2_000_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("₫2tr", locale: vietnamese), currency: "VND"), 2_000_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("₫1tr2", locale: vietnamese), currency: "VND"), 1_200_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("₫2 triệu rưỡi", locale: vietnamese), currency: "VND"), 2_500_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("1tr2 USD", locale: english), currency: "USD"), 1_200_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("1 tỷ 2 vnd", locale: vietnamese), currency: "VND"), 1_200_000_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("1 tỷ 200 triệu vnd", locale: vietnamese), currency: "VND"), 1_200_000_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("2tr vnd + 1tr2 vnd", locale: vietnamese), currency: "VND"), 3_200_000)

        // Conversions
        let usdToVnd = try unwrapMoney(try evaluateSingle("1tr2 USD to VND", locale: english), currency: "VND")
        XCTAssertEqual(usdToVnd, Decimal(1_200_000) * VietnameseNotesEnvironment.usdToVND)

        let eurToVnd = try unwrapMoney(try evaluateSingle("2 triệu euro in vnd", locale: vietnamese), currency: "VND")
        XCTAssertEqual(eurToVnd, Decimal(2_000_000) * VietnameseNotesEnvironment.eurToVND)

        // Leading ₫ conversion with explicit currency destination
        let dongConvert = try evaluateSingle("₫2tr to USD", locale: vietnamese)
        if case .error(let diagnostic) = dongConvert.kind {
            // VietnameseNotesEnvironment only maps USD/EUR -> VND, so it parses as a VND->USD conversion
            XCTAssertEqual(diagnostic.message, "No exchange rate from VND to USD")
        } else {
            XCTFail("Expected missing-rate diagnostic for VND->USD, got \(dongConvert.kind)")
        }
    }

    // MARK: - 5. Finance phrases with new shorthand (VND default preserved)

    func testFinancePhrasesWithNewShorthand() throws {
        // `vay 1 tỷ 2 lãi 9% 20 năm` == `vay 1200tr lãi 9% 20 năm`
        let loan1200 = try unwrapMoney(try evaluateSingle("vay 1200tr lãi 9% 20 năm", locale: vietnamese), currency: "VND")
        for variant in [
            "vay 1 tỷ 2 lãi 9% 20 năm",
            "vay 1 tỷ 2 9% 20 năm",
            "vay 1 tỷ 2 20 năm 9%",
            "vay 1tỷ2 lãi 9% 20 năm",
            "vay 1 tỷ 200 triệu lãi 9% 20 năm",
            "vay 1 tỷ 200 triệu 9% 20 năm",
            "vay ₫1 tỷ 2 lãi 9% 20 năm",
        ] {
            XCTAssertEqual(try unwrapMoney(try evaluateSingle(variant, locale: vietnamese), currency: "VND"), loan1200, variant)
        }

        // `gửi 2 triệu rưỡi 6% 1 năm` = 2,500,000 * 1.06 = 2,650,000 VND
        for variant in [
            "gửi 2 triệu rưỡi 6% 1 năm",
            "gửi 2 triệu rưỡi lãi 6% 1 năm",
            "gửi 2tr rưỡi 6% 1 năm",
            "gui 2 trieu ruoi 6% 1 nam",
            "gửi 2tr 500K 6% 1 năm",
            "gửi 2tr5 6% 1 năm",
        ] {
            XCTAssertEqual(try unwrapMoney(try evaluateSingle(variant, locale: vietnamese), currency: "VND"), 2_650_000, variant)
        }

        // Other finance operations with shorthand & slang
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("trả góp 1tr2 0% 12 tháng", locale: vietnamese), currency: "VND"), 100_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("lãi đơn 2 triệu rưỡi 6% 6 tháng", locale: vietnamese), currency: "VND"), 75_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("lãi đơn 500 cành 12% 1 năm", locale: vietnamese), currency: "VND"), 60_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("lãi đơn 500 nghìn 12% 1 năm", locale: vietnamese), currency: "VND"), 60_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("lãi kép 1 tỷ 2 6% 3 năm", locale: vietnamese), currency: "VND"), 229_219_200)

        let fivePerMonth = try unwrapMoney(try evaluateSingle("góp 5tr/tháng 8% 10 năm", locale: vietnamese), currency: "VND")
        let halfPerMonth = try unwrapMoney(try evaluateSingle("góp 2 triệu rưỡi/tháng 8% 10 năm", locale: vietnamese), currency: "VND")
        XCTAssertLessThanOrEqual(abs(halfPerMonth * 2 - fivePerMonth), fixtureDecimal("0.000001"))

        let onePointFive = try unwrapMoney(try evaluateSingle("góp 1,5tr/tháng 8% 10 năm", locale: vietnamese), currency: "VND")
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("góp 1tr5 mỗi tháng 8% 10 năm", locale: vietnamese), currency: "VND"), onePointFive)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("góp 1tr 5/tháng 8% 10 năm", locale: vietnamese), currency: "VND"), onePointFive)

        let totalRepaid = try unwrapMoney(try evaluateSingle("tổng trả vay 1 tỷ 200 triệu 9% 20 năm", locale: vietnamese), currency: "VND")
        XCTAssertEqual(totalRepaid, loan1200 * 240)
        let totalInterest = try unwrapMoney(try evaluateSingle("tổng lãi vay 1 tỷ 2 9% 20 năm", locale: vietnamese), currency: "VND")
        XCTAssertEqual(totalInterest, totalRepaid - 1_200_000_000)

        // Slang principal in loan
        let eighteenMil = try unwrapMoney(try evaluateSingle("vay 18tr lãi 9% 2 năm", locale: vietnamese), currency: "VND")
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("vay 18 củ lãi 9% 2 năm", locale: vietnamese), currency: "VND"), eighteenMil)

        // Explicit currency still overrides VND default
        let usdLoan = try unwrapMoney(try evaluateSingle("vay 1.2M USD lãi 6% 3 năm", locale: english), currency: "USD")
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("vay 1tr2 USD lãi 6% 3 năm", locale: english), currency: "USD"), usdLoan)

        // Term-first `vay 1 tỷ 20 năm 9%` must NOT consume `20` as trailing digits of `1 tỷ`
        let oneBillionLoan = try unwrapMoney(try evaluateSingle("vay 1 tỷ lãi 9% 20 năm", locale: vietnamese), currency: "VND")
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("vay 1 tỷ 20 năm 9%", locale: vietnamese), currency: "VND"), oneBillionLoan)

        // Partial typing with new shorthand stays plain text
        for partial in ["vay 1 tỷ 2", "gửi 2 triệu rưỡi", "gửi 2 triệu rưỡi 6%", "góp 1tr5/tháng", "trả góp 1tr2"] {
            XCTAssertEqual(try evaluateSingle(partial, locale: vietnamese).kind, .comment, partial)
        }
    }

    // MARK: - 6. Tags, tag totals, lineN, prev, variables, full precision, highlighting

    func testTagsTagTotalsLineReferencesPrevVariablesAndFullPrecision() throws {
        let document = """
        Ăn tối 500 cành #an
        Khách sạn 2 triệu rưỡi #an
        Tiền nhà 1tr2 + 300K #nha
        #an total
        #an total + 1tr2
        1tr2 / 7
        line6 * 7
        luong = 18 củ + 2 củ - 4 củ rưỡi
        luong - 500 cành
        prev + 500 nghìn
        """
        let results = try evaluateDocument(document, locale: vietnamese)
        XCTAssertEqual(try unwrapNumber(results[0]), 500_000)
        XCTAssertEqual(try unwrapNumber(results[1]), 2_500_000)
        XCTAssertEqual(try unwrapNumber(results[2]), 1_500_000)
        XCTAssertEqual(try unwrapNumber(results[3]), 3_000_000)
        XCTAssertEqual(try unwrapNumber(results[4]), 4_200_000)
        // Full precision flows through line6 * 7 back to 1,200,000
        XCTAssertEqual(formatter.format(.number(try unwrapNumber(results[5])), locale: vietnamese), "171.428,57")
        XCTAssertLessThanOrEqual(abs(try unwrapNumber(results[6]) - 1_200_000), fixtureDecimal("0.000001"))
        XCTAssertEqual(results[6].references.map(\.target), [6])
        XCTAssertEqual(try unwrapNumber(results[7]), 15_500_000)
        XCTAssertEqual(try unwrapNumber(results[8]), 15_000_000)
        XCTAssertEqual(try unwrapNumber(results[9]), 15_500_000)
    }

    func testSyntaxHighlightingTokens() throws {
        // Ordinary scales highlight as `.number`, matching `640 K vnd`.
        XCTAssertEqual(try evaluateSingle("1tr2 + 300K", locale: vietnamese).tokens.map(\.kind), [
            .number, .number, .operator, .number,
        ])
        XCTAssertEqual(try evaluateSingle("2 triệu rưỡi vnd", locale: vietnamese).tokens.map(\.kind), [
            .number, .number, .number, .currency,
        ])
        XCTAssertEqual(try evaluateSingle("1 tỷ 200 triệu", locale: vietnamese).tokens.map(\.kind), [
            .number, .number, .number, .number,
        ])
        XCTAssertEqual(try evaluateSingle("18 củ + 500 cành", locale: vietnamese).tokens.map(\.kind), [
            .number, .number, .operator, .number, .number,
        ])
        XCTAssertEqual(try evaluateSingle("Ăn tối 1tr2 #an", locale: vietnamese).tokens.map(\.kind), [
            .comment, .comment, .number, .number, .tag,
        ])

        // Finance phrases highlight VND-defaulting Vietnamese scale words as `.currency`, and `.number` when explicit currency follows.
        XCTAssertEqual(try evaluateSingle("vay 1 tỷ 2 lãi 9% 20 năm", locale: vietnamese).tokens.map(\.kind), [
            .keyword, .number, .currency, .number, .keyword, .number, .operator, .number, .unit,
        ])
        XCTAssertEqual(try evaluateSingle("gửi 2 triệu rưỡi 6% 1 năm", locale: vietnamese).tokens.map(\.kind), [
            .keyword, .number, .currency, .number, .number, .operator, .number, .unit,
        ])
        XCTAssertEqual(try evaluateSingle("vay 1tr2 USD lãi 6% 3 năm", locale: english).tokens.map(\.kind), [
            .keyword, .number, .number, .currency, .keyword, .number, .operator, .number, .unit,
        ])
    }

    // MARK: - Helpers

    private func evaluateSingle(_ line: String, locale: Locale) throws -> LineResult {
        let results = try evaluateDocument(line, locale: locale)
        XCTAssertEqual(results.count, 1)
        return results[0]
    }

    private func evaluateDocument(_ document: String, locale: Locale) throws -> [LineResult] {
        let evaluator = TallyEvaluator(parser: TallyParser(locale: locale))
        return try evaluator.evaluate(document, context: VietnameseNotesEnvironment.context)
    }

    private func unwrapNumber(_ result: LineResult, file: StaticString = #filePath, line: UInt = #line) throws -> Decimal {
        guard case let .value(.number(amount)) = result.kind else {
            XCTFail("Expected number, received \(result.kind)", file: file, line: line)
            throw CancellationError()
        }
        return amount
    }

    private func unwrapMoney(_ result: LineResult, currency: String, file: StaticString = #filePath, line: UInt = #line) throws -> Decimal {
        guard case let .value(.money(amount, code)) = result.kind else {
            XCTFail("Expected money(\(currency)), received \(result.kind)", file: file, line: line)
            throw CancellationError()
        }
        XCTAssertEqual(code, currency, file: file, line: line)
        return amount
    }
}
