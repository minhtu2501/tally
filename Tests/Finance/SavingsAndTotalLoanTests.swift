import Foundation
import TallyEngine
import XCTest

final class SavingsAndTotalLoanTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let english = Locale(identifier: "en_US")
    private let formatter = TallyFormatter(precision: 6)

    // MARK: - Baseline regressions for ordinary notes, labels, tags, and variables

    func testOrdinarySentencesAndLabelsWithSavingsKeywordsKeepExistingBehavior() throws {
        let plainTextLines = [
            "tiết kiệm được 50K",
            "Gửi bạn bảng chi phí tháng này:",
            "gửi tiền về nhà cuối tuần",
            "gửi mẹ 2tr",
            "góp tiền ăn trưa",
            "góp vốn mở quán 200tr",
            "tiết kiệm chi tiêu tháng 12",
            "gửi tiết kiệm ngân hàng VCB",
            "lãi kép là kỳ quan thứ tám",
            "tổng lãi vay ngân hàng năm nay",
            "tổng trả vay mỗi năm khá cao",
        ]
        for line in plainTextLines {
            let result = try evaluateSingle(line, locale: vietnamese)
            XCTAssertEqual(result.kind, .comment, "Expected plain text (.comment) for: \(line)")
            XCTAssertFalse(result.tokens.contains { $0.kind == .invalid }, "Unexpected invalid token for: \(line)")
        }

        // Labelled calculations with these words must evaluate as ordinary amounts, not finance phrases.
        let labelledPlain = try evaluateSingle("Gửi mẹ: 200K", locale: vietnamese)
        XCTAssertEqual(try unwrapNumber(labelledPlain), 200_000)

        let labelledTwoMillion = try evaluateSingle("Gửi mẹ: 2tr", locale: vietnamese)
        XCTAssertEqual(try unwrapNumber(labelledTwoMillion), 2_000_000)

        let labelledFiveMillion = try evaluateSingle("tiết kiệm: 5tr", locale: vietnamese)
        XCTAssertEqual(try unwrapNumber(labelledFiveMillion), 5_000_000)

        let labelledFund = try evaluateSingle("góp quỹ: 200tr", locale: vietnamese)
        XCTAssertEqual(try unwrapNumber(labelledFund), 200_000_000)

        let labelledVND = try evaluateSingle("Gửi mẹ: 2000000 vnd", locale: vietnamese)
        XCTAssertEqual(try unwrapMoney(labelledVND, currency: "VND"), 2_000_000)

        let labelledSaving = try evaluateSingle("Tiết kiệm: 5M vnd", locale: vietnamese)
        XCTAssertEqual(try unwrapMoney(labelledSaving, currency: "VND"), 5_000_000)

        let labelledContribution = try evaluateSingle("Góp quỹ: 200K", locale: vietnamese)
        XCTAssertEqual(try unwrapNumber(labelledContribution), 200_000)

        let labelledTotal = try evaluateSingle("Tổng: 500K", locale: vietnamese)
        XCTAssertEqual(try unwrapNumber(labelledTotal), 500_000)

        let labelledTotalInterest = try evaluateSingle("Tổng lãi: 300K", locale: vietnamese)
        XCTAssertEqual(try unwrapNumber(labelledTotalInterest), 300_000)
    }

    func testTaggedNotesWithSavingsKeywordsKeepExistingBehavior() throws {
        let document = """
        góp quỹ lớp 200K #an
        gửi mẹ 500K #an
        tiết kiệm được 50K #tk
        tiết kiệm 500K #tk
        góp 200K #lop
        gửi 1M vnd #vi
        #an total
        #tk total
        """
        let results = try evaluateDocument(document, locale: vietnamese)
        XCTAssertEqual(try unwrapNumber(results[0]), 200_000)
        XCTAssertEqual(try unwrapNumber(results[1]), 500_000)
        XCTAssertEqual(try unwrapNumber(results[2]), 50_000)
        XCTAssertEqual(try unwrapNumber(results[3]), 500_000)
        XCTAssertEqual(try unwrapNumber(results[4]), 200_000)
        XCTAssertEqual(try unwrapMoney(results[5], currency: "VND"), 1_000_000)
        XCTAssertEqual(try unwrapNumber(results[6]), 700_000)
        XCTAssertEqual(try unwrapNumber(results[7]), 550_000)
    }

    func testVariablesNamedGuiGopTongStillWork() throws {
        let document = """
        gui = 200M vnd
        gui * 2
        gop = 5M vnd
        gop * 12
        tong = 100
        tong + 50
        """
        let results = try evaluateDocument(document, locale: vietnamese)
        XCTAssertEqual(try unwrapMoney(results[0], currency: "VND"), 200_000_000)
        XCTAssertEqual(try unwrapMoney(results[1], currency: "VND"), 400_000_000)
        XCTAssertEqual(try unwrapMoney(results[2], currency: "VND"), 5_000_000)
        XCTAssertEqual(try unwrapMoney(results[3], currency: "VND"), 60_000_000)
        XCTAssertEqual(try unwrapNumber(results[4]), 100)
        XCTAssertEqual(try unwrapNumber(results[5]), 150)
    }

    // MARK: - 1. Savings deposit, final balance

    func testSavingsDepositAnnualCompoundingAndAliases() throws {
        let gui = try evaluateSingle("gửi 200tr 6% 3 năm", locale: vietnamese)
        let amount = try unwrapMoney(gui, currency: "VND")
        XCTAssertEqual(amount, 238_203_200)
        XCTAssertEqual(formatter.format(.money(amount, currencyCode: "VND"), locale: vietnamese), "238.203.200 ₫")
        XCTAssertEqual(formatter.format(.money(amount, currencyCode: "VND"), locale: english), "238,203,200 ₫")

        let expected = LineResult.Kind.value(.money(238_203_200, currencyCode: "VND"))
        let variants = [
            "gửi tiết kiệm 200tr lãi 6% 3 năm",
            "tiết kiệm 200tr 6% 3 năm",
            "tiết kiệm 200tr lãi suất 6%/năm trong 3 năm",
            "gửi 200tr 3 năm 6%",
            "gửi tiết kiệm 200tr 3 năm lãi 6%",
            "tiết kiệm 200tr kỳ hạn 3 năm 6%",
            "gửi 200tr 6% 36 tháng",
            "gui 200tr 6% 3 nam",
            "gui tiet kiem 200tr lai 6% 3 nam",
            "tiet kiem 200tr 6% 3 nam",
            "GỬI TIẾT KIỆM 200TR LÃI 6% 3 NĂM",
            // NFD decomposed Vietnamese
            "gu\u{031B}\u{0309}i tie\u{0302}\u{0301}t kie\u{0323}\u{0302}m 200tr la\u{0303}i 6% 3 na\u{0306}m",
        ]
        for line in variants {
            let actual = try evaluateSingle(line, locale: vietnamese)
            XCTAssertEqual(actual.kind, expected, "Savings variant failed: \(line)")
        }
    }

    func testSavingsDepositNonWholeYearsUsesWholeYearsPlusSimpleRemainder() throws {
        // 18 months = 1 whole year compounded + 6 months simple: 100tr * 1.06 * 1.03 = 109,180,000
        let eighteenMonths = try evaluateSingle("gửi 100tr 6% 18 tháng", locale: vietnamese)
        XCTAssertEqual(try unwrapMoney(eighteenMonths, currency: "VND"), 109_180_000)
        XCTAssertEqual(
            formatter.format(.money(109_180_000, currencyCode: "VND"), locale: vietnamese),
            "109.180.000 ₫"
        )

        // 1.5 years equals 18 months
        let oneAndHalfYears = try evaluateSingle("gửi 100tr 6% 1,5 năm", locale: vietnamese)
        XCTAssertEqual(try unwrapMoney(oneAndHalfYears, currency: "VND"), 109_180_000)

        // Less than 1 year (6 months): 0 whole years + 6 months simple = 103,000,000
        let sixMonths = try evaluateSingle("gửi 100tr 6% 6 tháng", locale: vietnamese)
        XCTAssertEqual(try unwrapMoney(sixMonths, currency: "VND"), 103_000_000)
    }

    func testSavingsDepositWithCompoundingPeriodKyHan() throws {
        // 200tr * 1.03^6 = 238,810,459.3058
        let expectedSixMonth = fixtureDecimal("238810459.3058")
        let variants = [
            "gửi 200tr 6% 3 năm kỳ hạn 6 tháng",
            "gửi tiết kiệm 200tr lãi 6% trong 3 năm kỳ hạn 6 tháng",
            "tiết kiệm 200tr 6% 3 năm kỳ hạn 6 tháng",
            "gửi 200tr 3 năm 6% kỳ hạn 6 tháng",
            "gửi 200tr 3 năm lãi 6% kỳ hạn 6 tháng",
            "gửi 200tr 6% kỳ hạn 6 tháng trong 3 năm",
            "gửi 200tr kỳ hạn 6 tháng lãi 6% 3 năm",
            "gửi 200tr 3 năm kỳ hạn 6 tháng 6%",
            "gui 200tr 6% 3 nam ky han 6 thang",
            "gửi 200tr 6% 36 tháng kỳ hạn 6 tháng",
            "gửi 200tr 6% 3 năm kỳ hạn 0,5 năm",
        ]
        for line in variants {
            let actual = try evaluateSingle(line, locale: vietnamese)
            assertDecimalClose(
                try unwrapMoney(actual, currency: "VND"),
                expectedSixMonth,
                accuracy: fixtureDecimal("0.0000001")
            )
        }
        XCTAssertEqual(formatter.format(.money(expectedSixMonth, currencyCode: "VND"), locale: vietnamese), "238.810.459,31 ₫")

        // Quarterly compounding: 200tr * 1.015^12 = 239,123,634.29230705...
        let quarterly = try evaluateSingle("gửi 200tr 6% 3 năm kỳ hạn 3 tháng", locale: vietnamese)
        assertDecimalClose(
            try unwrapMoney(quarterly, currency: "VND"),
            fixtureDecimal("239123634.2923070503"),
            accuracy: fixtureDecimal("0.0000001")
        )

        // Monthly compounding: 200tr * 1.005^36 = 239,336,104.96468386...
        let monthly = try evaluateSingle("gửi 200tr 6% 3 năm kỳ hạn 1 tháng", locale: vietnamese)
        assertDecimalClose(
            try unwrapMoney(monthly, currency: "VND"),
            fixtureDecimal("239336104.964683866"),
            accuracy: fixtureDecimal("0.0000001")
        )

        // Annual kỳ hạn equals default annual compounding
        let yearly = try evaluateSingle("gửi 200tr 6% 3 năm kỳ hạn 1 năm", locale: vietnamese)
        XCTAssertEqual(try unwrapMoney(yearly, currency: "VND"), 238_203_200)
    }

    func testNonDivisibleCompoundingPeriodStaysPlainText() throws {
        let nonDivisibleLines = [
            "gửi 200tr 6% 10 tháng kỳ hạn 6 tháng",
            "gửi 200tr 6% 3 năm kỳ hạn 5 tháng",
            "gửi tiết kiệm 200tr 6% 18 tháng kỳ hạn 12 tháng",
            "tiết kiệm 200tr 6% 3 năm kỳ hạn 2 năm",
            "lãi kép 100tr 6% 10 tháng kỳ hạn 6 tháng",
            "lãi kép 100tr 6% 3 năm kỳ hạn 5 tháng",
            "gui 200tr 6% 10 thang ky han 6 thang",
        ]
        for line in nonDivisibleLines {
            let result = try evaluateSingle(line, locale: vietnamese)
            XCTAssertEqual(result.kind, .comment, "Expected plain text (.comment) for non-divisible period: \(line)")
            XCTAssertFalse(result.tokens.contains { $0.kind == .invalid }, "Unexpected invalid token for: \(line)")
        }
    }

    // MARK: - 2. Compound interest alone

    func testCompoundInterestAloneAndKyHan() throws {
        let basic = try evaluateSingle("lãi kép 100tr 6% 3 năm", locale: vietnamese)
        let amount = try unwrapMoney(basic, currency: "VND")
        XCTAssertEqual(amount, 19_101_600)
        XCTAssertEqual(formatter.format(.money(amount, currencyCode: "VND"), locale: vietnamese), "19.101.600 ₫")

        let variants = [
            "lãi kép 100tr lãi 6% 3 năm",
            "lãi kép 100tr lãi suất 6%/năm trong 3 năm",
            "lãi kép 100tr 3 năm 6%",
            "lãi kép 100tr 3 năm lãi 6%",
            "lãi kép 100tr 6% 36 tháng",
            "lai kep 100tr 6% 3 nam",
            "LÃI KÉP 100TR 6% 3 NĂM",
            "la\u{0303}i ke\u{0301}p 100tr 6% 3 na\u{0306}m",
        ]
        for line in variants {
            let actual = try evaluateSingle(line, locale: vietnamese)
            XCTAssertEqual(try unwrapMoney(actual, currency: "VND"), 19_101_600, "Compound interest variant failed: \(line)")
        }

        // 18 months: 100tr * (1.06 * 1.03 - 1) = 9,180,000
        let eighteenMonths = try evaluateSingle("lãi kép 100tr 6% 18 tháng", locale: vietnamese)
        XCTAssertEqual(try unwrapMoney(eighteenMonths, currency: "VND"), 9_180_000)

        // < 1 year matches simple interest
        let sixMonthsCompound = try unwrapMoney(try evaluateSingle("lãi kép 100tr 6% 6 tháng", locale: vietnamese), currency: "VND")
        let sixMonthsSimple = try unwrapMoney(try evaluateSingle("lãi đơn 100tr 6% 6 tháng", locale: vietnamese), currency: "VND")
        XCTAssertEqual(sixMonthsCompound, sixMonthsSimple)
        XCTAssertEqual(sixMonthsCompound, 3_000_000)

        // With kỳ hạn 6 tháng: 200tr * (1.03^6 - 1) = 38,810,459.3058
        let semiAnnual = try evaluateSingle("lãi kép 200tr 6% 3 năm kỳ hạn 6 tháng", locale: vietnamese)
        assertDecimalClose(
            try unwrapMoney(semiAnnual, currency: "VND"),
            fixtureDecimal("38810459.3058"),
            accuracy: fixtureDecimal("0.0000001")
        )
    }

    // MARK: - 3. Regular monthly saving

    func testRegularMonthlySavingAndAliases() throws {
        // 5tr/month at 8% annual compounded monthly for 10 years (120 months): 914,730,175.90854672...
        let expected = fixtureDecimal("914730175.9085467217")
        let variants = [
            "góp 5tr/tháng 8% 10 năm",
            "góp 5tr / tháng 8% 10 năm",
            "góp 5tr mỗi tháng lãi 8% 10 năm",
            "góp 5tr mỗi tháng 8% 10 năm",
            "tiết kiệm 5tr/tháng 8% 10 năm",
            "tiết kiệm 5tr mỗi tháng lãi 8% 10 năm",
            "gửi 5tr/tháng 8% 10 năm",
            "gửi 5tr mỗi tháng 8% 10 năm",
            "gửi tiết kiệm 5tr/tháng 8% 10 năm",
            "gửi tiết kiệm 5tr mỗi tháng lãi 8% 10 năm",
            "góp 5tr/tháng 10 năm 8%",
            "góp 5tr/tháng 10 năm lãi 8%",
            "góp 5tr/tháng lãi suất 8%/năm trong 120 tháng",
            "góp 5tr/tháng kỳ hạn 10 năm 8%",
            "gop 5tr/thang 8% 10 nam",
            "gop 5tr moi thang lai 8% 10 nam",
            "tiet kiem 5tr/thang 8% 10 nam",
            "gui 5tr/thang 8% 10 nam",
            "GÓP 5TR/THÁNG 8% 10 NĂM",
            "go\u{0301}p 5tr mo\u{0302}\u{0303}i tha\u{0301}ng la\u{0303}i 8% 10 na\u{0306}m",
        ]
        for line in variants {
            let actual = try evaluateSingle(line, locale: vietnamese)
            let amount = try unwrapMoney(actual, currency: "VND")
            assertDecimalClose(amount, expected, accuracy: fixtureDecimal("0.000001"))
        }
        XCTAssertEqual(formatter.format(.money(expected, currencyCode: "VND"), locale: vietnamese), "914.730.175,91 ₫")

        // 1-month deposit earns 0 interest (end-of-month deposit)
        let oneMonth = try evaluateSingle("góp 5tr/tháng 12% 1 tháng", locale: vietnamese)
        XCTAssertEqual(try unwrapMoney(oneMonth, currency: "VND"), 5_000_000)

        // 2-month deposit at 12% (1%/month): 5tr * 1.01 + 5tr = 10,050,000
        let twoMonths = try evaluateSingle("góp 5tr/tháng 12% 2 tháng", locale: vietnamese)
        XCTAssertEqual(try unwrapMoney(twoMonths, currency: "VND"), 10_050_000)
    }

    // MARK: - 4. Total cost of a loan

    func testTotalLoanInterestAndTotalRepaidMatchVayAtFullPrecision() throws {
        let monthly = try unwrapMoney(try evaluateSingle("vay 500tr lãi 9% 20 năm", locale: vietnamese), currency: "VND")
        let totalInterest = try unwrapMoney(try evaluateSingle("tổng lãi vay 500tr 9% 20 năm", locale: vietnamese), currency: "VND")
        let totalRepaid = try unwrapMoney(try evaluateSingle("tổng trả vay 500tr 9% 20 năm", locale: vietnamese), currency: "VND")

        // Exact full-precision match to monthly payment * months
        XCTAssertEqual(totalRepaid, monthly * 240)
        XCTAssertEqual(totalInterest, totalRepaid - 500_000_000)

        assertDecimalClose(totalRepaid, fixtureDecimal("1079671147.020207646"), accuracy: fixtureDecimal("0.0001"))
        assertDecimalClose(totalInterest, fixtureDecimal("579671147.020207646"), accuracy: fixtureDecimal("0.0001"))
        XCTAssertEqual(formatter.format(.money(totalRepaid, currencyCode: "VND"), locale: vietnamese), "1.079.671.147,02 ₫")
        XCTAssertEqual(formatter.format(.money(totalInterest, currencyCode: "VND"), locale: vietnamese), "579.671.147,02 ₫")

        let interestVariants = [
            "tổng lãi vay 500tr lãi 9% 20 năm",
            "tổng lãi vay 500tr 20 năm 9%",
            "tổng lãi vay 500tr 240 tháng lãi 9%/năm",
            "tổng lãi trả góp 500tr 9% 20 năm",
            "tổng lãi trả góp 500tr lãi 9% trong 20 năm",
            "tong lai vay 500tr 9% 20 nam",
            "tong lai tra gop 500tr 9% 20 nam",
            "TỔNG LÃI VAY 500TR 9% 20 NĂM",
            "to\u{0302}\u{0309}ng la\u{0303}i vay 500tr 9% 20 na\u{0306}m",
        ]
        for line in interestVariants {
            let actual = try evaluateSingle(line, locale: vietnamese)
            XCTAssertEqual(try unwrapMoney(actual, currency: "VND"), totalInterest, "Total interest variant failed: \(line)")
        }

        let repaidVariants = [
            "tổng trả vay 500tr lãi 9% 20 năm",
            "tổng trả vay 500tr 20 năm 9%",
            "tổng trả vay 500tr 240 tháng lãi suất 9%/năm",
            "tổng trả góp 500tr 9% 20 năm",
            "tổng trả trả góp 500tr 9% 20 năm",
            "tong tra vay 500tr 9% 20 nam",
            "tong tra gop 500tr 9% 20 nam",
            "tong tra tra gop 500tr 9% 20 nam",
            "TỔNG TRẢ VAY 500TR 9% 20 NĂM",
            "to\u{0302}\u{0309}ng tra\u{0309} go\u{0301}p 500tr 9% 20 na\u{0306}m",
        ]
        for line in repaidVariants {
            let actual = try evaluateSingle(line, locale: vietnamese)
            XCTAssertEqual(try unwrapMoney(actual, currency: "VND"), totalRepaid, "Total repaid variant failed: \(line)")
        }
    }

    // MARK: - Zero rate, foreign currency, unitless, locale decimals, numerical stability

    func testZeroRateAcrossAllNewOperations() throws {
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("gửi 200tr 0% 3 năm", locale: vietnamese), currency: "VND"), 200_000_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("gửi 200tr 0% 3 năm kỳ hạn 6 tháng", locale: vietnamese), currency: "VND"), 200_000_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("lãi kép 100tr 0% 3 năm", locale: vietnamese), currency: "VND"), 0)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("lãi kép 100tr 0% 3 năm kỳ hạn 6 tháng", locale: vietnamese), currency: "VND"), 0)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("góp 5tr/tháng 0% 10 năm", locale: vietnamese), currency: "VND"), 600_000_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("tổng trả góp 24tr 0% 12 tháng", locale: vietnamese), currency: "VND"), 24_000_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("tổng lãi trả góp 24tr 0% 12 tháng", locale: vietnamese), currency: "VND"), 0)
        // Repeating decimal P/n at 0% must still give exact principal / 0 interest
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("tổng trả vay 500tr 0% 20 năm", locale: vietnamese), currency: "VND"), 500_000_000)
        XCTAssertEqual(try unwrapMoney(try evaluateSingle("tổng lãi vay 500tr 0% 20 năm", locale: vietnamese), currency: "VND"), 0)
    }

    func testForeignCurrencyUnitlessAndLocaleSeparators() throws {
        // Explicit USD savings: 10000 * 1.045^5 = 12461.81937653125
        let usdSavings = try evaluateSingle("gửi 10000 USD 4.5% 5 years", locale: english)
        assertDecimalClose(
            try unwrapMoney(usdSavings, currency: "USD"),
            fixtureDecimal("12461.81937653125"),
            accuracy: fixtureDecimal("0.0000001")
        )
        let usdSavingsVi = try evaluateSingle("gửi 10.000 USD 4,5% 5 năm", locale: vietnamese)
        assertDecimalClose(
            try unwrapMoney(usdSavingsVi, currency: "USD"),
            fixtureDecimal("12461.81937653125"),
            accuracy: fixtureDecimal("0.0000001")
        )

        // Explicit USD regular monthly saving: 500 USD/month at 6.5% for 5 years = 35336.9837728888...
        let usdMonthly = try evaluateSingle("góp 500 USD/month 6.5% 5 years", locale: english)
        assertDecimalClose(
            try unwrapMoney(usdMonthly, currency: "USD"),
            fixtureDecimal("35336.9837728888"),
            accuracy: fixtureDecimal("0.000001")
        )

        // Explicit USD total loan cost: 10,000 USD at 6% for 3 years
        let usdTotalRepaid = try evaluateSingle("tổng trả vay 10000 USD 6% 3 years", locale: english)
        assertDecimalClose(
            try unwrapMoney(usdTotalRepaid, currency: "USD"),
            fixtureDecimal("10951.89748255984"),
            accuracy: fixtureDecimal("0.00001")
        )
        let usdTotalInterest = try evaluateSingle("tổng lãi vay 10000 USD 6% 3 years", locale: english)
        assertDecimalClose(
            try unwrapMoney(usdTotalInterest, currency: "USD"),
            fixtureDecimal("951.89748255984"),
            accuracy: fixtureDecimal("0.00001")
        )

        // Unitless principals stay unitless
        XCTAssertEqual(try unwrapNumber(try evaluateSingle("gửi 200M 6% 3 năm", locale: vietnamese)), 238_203_200)
        XCTAssertEqual(try unwrapNumber(try evaluateSingle("lãi kép 100M 6% 3 năm", locale: vietnamese)), 19_101_600)
        assertDecimalClose(
            try unwrapNumber(try evaluateSingle("góp 5M/tháng 8% 10 năm", locale: vietnamese)),
            fixtureDecimal("914730175.9085467217"),
            accuracy: fixtureDecimal("0.000001")
        )
        assertDecimalClose(
            try unwrapNumber(try evaluateSingle("tổng lãi vay 500M 9% 20 năm", locale: vietnamese)),
            fixtureDecimal("579671147.020207646"),
            accuracy: fixtureDecimal("0.0001")
        )
    }

    func testTinyRatesAndCrossoverContinuity() throws {
        // Compound interest tiny rate without cancellation
        let tinyCompound = try unwrapMoney(
            try evaluateSingle("lãi kép 100tr 0.000000000001% 20 năm", locale: english),
            currency: "VND"
        )
        assertDecimalClose(tinyCompound, fixtureDecimal("0.00002"), accuracy: fixtureDecimal("0.00000000001"))

        // Compound interest crossover continuity around n * ln(1 + r) ~= 0.01 (20 years, r ~= 0.05%)
        assertDecimalClose(
            try unwrapMoney(try evaluateSingle("lãi kép 100tr 0.049% 20 năm", locale: english), currency: "VND"),
            fixtureDecimal("984575.3399603095"),
            accuracy: fixtureDecimal("0.00001")
        )
        assertDecimalClose(
            try unwrapMoney(try evaluateSingle("lãi kép 100tr 0.05% 20 năm", locale: english), currency: "VND"),
            fixtureDecimal("1004764.2803297606"),
            accuracy: fixtureDecimal("0.00001")
        )
        assertDecimalClose(
            try unwrapMoney(try evaluateSingle("lãi kép 100tr 0.051% 20 năm", locale: english), currency: "VND"),
            fixtureDecimal("1024957.0550449598"),
            accuracy: fixtureDecimal("0.00001")
        )

        // Regular monthly saving tiny rates & crossover continuity
        assertDecimalClose(
            try unwrapMoney(try evaluateSingle("góp 5tr/tháng 0.0001% 20 năm", locale: english), currency: "VND"),
            fixtureDecimal("1200011950.07900317"),
            accuracy: fixtureDecimal("0.0001")
        )
        assertDecimalClose(
            try unwrapMoney(try evaluateSingle("góp 5tr/tháng 0.000000000001% 20 năm", locale: english), currency: "VND"),
            fixtureDecimal("1200000000.0001195"),
            accuracy: fixtureDecimal("0.0000001")
        )
        assertDecimalClose(
            try unwrapMoney(try evaluateSingle("góp 5tr/tháng 0.049% 20 năm", locale: english), currency: "VND"),
            fixtureDecimal("1205874514.54761208"),
            accuracy: fixtureDecimal("0.0001")
        )
        assertDecimalClose(
            try unwrapMoney(try evaluateSingle("góp 5tr/tháng 0.05% 20 năm", locale: english), currency: "VND"),
            fixtureDecimal("1205994799.5500218"),
            accuracy: fixtureDecimal("0.0001")
        )
        assertDecimalClose(
            try unwrapMoney(try evaluateSingle("góp 5tr/tháng 0.051% 20 năm", locale: english), currency: "VND"),
            fixtureDecimal("1206115100.47047152"),
            accuracy: fixtureDecimal("0.0001")
        )
    }

    // MARK: - Partial typing, misspelled keywords, and invalid inputs

    func testPartialTypingAndMisspelledKeywordsStayPlainText() throws {
        let plainTextLines = [
            // Partial typing (accented & unaccented)
            "gửi 200",
            "gửi 200tr",
            "gửi 200tr 6%",
            "gửi 200tr 6% 3",
            "gui 200",
            "gui 200tr",
            "gui 200tr 6%",
            "gui 200tr 6% 3",
            "gửi tiết kiệm 200tr",
            "gửi tiết kiệm 200tr 6%",
            "tiết kiệm 200tr",
            "tiết kiệm 200tr 6%",
            "tiet kiem 200tr 6%",
            "lãi kép 100tr",
            "lãi kép 100tr 6%",
            "lai kep 100tr 6%",
            "góp 5",
            "góp 5tr",
            "góp 5tr/tháng",
            "góp 5tr/tháng 8%",
            "góp 5tr/tháng 8% 10",
            "gop 5",
            "gop 5tr",
            "gop 5tr/thang",
            "gop 5tr/thang 8%",
            "gop 5tr/thang 8% 10",
            "góp 5tr mỗi tháng 8%",
            "tổng lãi vay 500tr",
            "tổng lãi vay 500tr 9%",
            "tổng trả vay 500tr",
            "tổng trả vay 500tr 9%",
            "tong lai vay 500tr 9%",
            "tong tra gop 500tr 9%",
            "gửi 200tr 6% 3 năm kỳ hạn",
            "gửi 200tr 6% 3 năm kỳ hạn 6",
            "gui 200tr 6% 3 nam ky han 6",
            // Misspelled keywords & unsupported forms
            "gửi 200tr 6% 3 namx",
            "gui 200tr 6% 3 namx",
            "tiêt kiệm 200tr 6% 3 năm",
            "gửi tiết kiemx 200tr 6% 3 năm",
            "lãi kepx 100tr 6% 3 năm",
            "góp 5tr 8% 10 năm",
            "gop 5tr 8% 10 nam",
            "góp 5tr/thangx 8% 10 năm",
            "góp 5tr/năm 8% 10 năm",
            "góp 5tr mỗi năm 8% 10 năm",
            "góp 5tr/tháng 8% 10 năm kỳ hạn 6 tháng",
            "tổng lai vayx 500tr 9% 20 năm",
            "tổng trả vayx 500tr 9% 20 năm",
            "tổng trả vay 500tr 9% 20 năm kỳ hạn 6 tháng",
            "gửi 200tr 6% 3 năm ở ngân hàng VCB",
            "gửi 200tr 6% 3 năm = 238tr",
            "// gửi 200tr 6% 3 năm",
        ]
        for line in plainTextLines {
            let result = try evaluateSingle(line, locale: vietnamese)
            XCTAssertEqual(result.kind, .comment, "Expected plain text (.comment) for: \(line)")
            XCTAssertFalse(result.tokens.contains { $0.kind == .invalid }, "Unexpected invalid token for: \(line)")
        }
    }

    func testInvalidInputsAndOverflowProduceDiagnostics() throws {
        let invalidLines = [
            "gửi 0tr 6% 3 năm",
            "gửi -200tr 6% 3 năm",
            "gửi 200tr -6% 3 năm",
            "gửi 200tr 6% 0 năm",
            "gửi 200tr 6% 1,5 tháng",
            "gửi 200tr 1%/tháng 3 năm",
            "gửi 200tr 6% 3 năm kỳ hạn 0 tháng",
            "gửi 200tr 6% 3 năm kỳ hạn -6 tháng",
            "gửi 200tr 6% 3 năm kỳ hạn 1,5 tháng",
            "gửi 200tr 6.5% 3 năm", // wrong decimal separator for vi_VN
            "lãi kép 100tr -6% 3 năm",
            "lãi kép 100tr 6% 0 năm",
            "lãi kép 100tr 6% 3 năm kỳ hạn 0 tháng",
            "góp 0tr/tháng 8% 10 năm",
            "góp -5tr/tháng 8% 10 năm",
            "góp 5tr/tháng -8% 10 năm",
            "góp 5tr/tháng 8% 0 năm",
            "góp 5tr/tháng 1%/tháng 10 năm",
            "tổng lãi vay 500tr -9% 20 năm",
            "tổng lãi vay 500tr 9% 0 năm",
            "tổng trả vay 0tr 9% 20 năm",
            "tổng trả vay 500tr 9% 1,5 tháng",
            // Overflow in compounding
            "gửi 200tr 1000% 1000 năm",
            "lãi kép 100tr 1000% 1000 năm",
            "góp 5tr/tháng 1000% 1000 năm",
        ]
        for line in invalidLines {
            let result = try evaluateSingle(line, locale: vietnamese)
            assertDiagnostic(result, message: "Expected diagnostic for: \(line)")
        }
    }

    // MARK: - Integration: precision, lineN, prev, variables, totals, tags, conversion, highlighting

    func testPrecisionThroughLineReferencesPrevVariablesTotalsTagsAndConversions() throws {
        let document = """
        Tiết kiệm: gửi 200tr 6% 3 năm kỳ hạn 6 tháng #tk
        line1 - 200M vnd
        lãi kép 200tr 6% 3 năm kỳ hạn 6 tháng
        góp 5tr/tháng 8% 10 năm #tk
        #tk total
        tổng trả vay 500tr 9% 20 năm
        prev - 500M vnd
        tổng lãi vay 500tr 9% 20 năm
        gửi 10000 USD 4.5% 5 năm in VND
        """
        let results = try evaluateDocument(document, locale: english)

        let savingsBalance = try unwrapMoney(results[0], currency: "VND")
        assertDecimalClose(savingsBalance, fixtureDecimal("238810459.3058"), accuracy: fixtureDecimal("0.0000001"))

        // line1 - 200M vnd must keep unrounded .3058 precision and match lãi kép
        let diff = try unwrapMoney(results[1], currency: "VND")
        let compound = try unwrapMoney(results[2], currency: "VND")
        assertDecimalClose(diff, compound, accuracy: fixtureDecimal("0.0000001"))
        assertDecimalClose(diff, fixtureDecimal("38810459.3058"), accuracy: fixtureDecimal("0.0000001"))

        // #tk total adds savingsBalance + regularMonthlySaving at full precision
        let monthlySaving = try unwrapMoney(results[3], currency: "VND")
        let tagTotal = try unwrapMoney(results[4], currency: "VND")
        assertDecimalClose(tagTotal, savingsBalance + monthlySaving, accuracy: fixtureDecimal("0.000001"))

        // prev - 500M vnd matches tổng lãi vay at full precision
        let totalRepaid = try unwrapMoney(results[5], currency: "VND")
        let prevMinusPrincipal = try unwrapMoney(results[6], currency: "VND")
        let totalInterest = try unwrapMoney(results[7], currency: "VND")
        XCTAssertEqual(prevMinusPrincipal, totalInterest)
        XCTAssertEqual(totalRepaid - 500_000_000, totalInterest)

        // Currency conversion keeps full precision
        let converted = try unwrapMoney(results[8], currency: "VND")
        let expectedVND = fixtureDecimal("12461.81937653125") * VietnameseNotesEnvironment.usdToVND
        assertDecimalClose(converted, expectedVND, accuracy: fixtureDecimal("0.01"))
    }

    func testSyntaxHighlightingForNewFinancePhrases() throws {
        let savings = try evaluateSingle("gửi tiết kiệm 200tr lãi 6% 3 năm kỳ hạn 6 tháng", locale: vietnamese)
        XCTAssertEqual(savings.tokens.map(\.kind), [
            .keyword,  // gửi
            .keyword,  // tiết
            .keyword,  // kiệm
            .number,   // 200
            .currency, // tr
            .keyword,  // lãi
            .number,   // 6
            .operator, // %
            .number,   // 3
            .unit,     // năm
            .keyword,  // kỳ
            .keyword,  // hạn
            .number,   // 6
            .unit,     // tháng
        ])

        let compound = try evaluateSingle("lãi kép 100tr 6% 3 năm", locale: vietnamese)
        XCTAssertEqual(compound.tokens.map(\.kind), [
            .keyword,  // lãi
            .keyword,  // kép
            .number,   // 100
            .currency, // tr
            .number,   // 6
            .operator, // %
            .number,   // 3
            .unit,     // năm
        ])

        let monthlySlash = try evaluateSingle("góp 5tr/tháng 8% 10 năm", locale: vietnamese)
        XCTAssertEqual(monthlySlash.tokens.map(\.kind), [
            .keyword,  // góp
            .number,   // 5
            .currency, // tr
            .operator, // /
            .unit,     // tháng
            .number,   // 8
            .operator, // %
            .number,   // 10
            .unit,     // năm
        ])

        let monthlyWord = try evaluateSingle("góp 5tr mỗi tháng lãi 8% 10 năm", locale: vietnamese)
        XCTAssertEqual(monthlyWord.tokens.map(\.kind), [
            .keyword,  // góp
            .number,   // 5
            .currency, // tr
            .keyword,  // mỗi
            .unit,     // tháng
            .keyword,  // lãi
            .number,   // 8
            .operator, // %
            .number,   // 10
            .unit,     // năm
        ])

        let totalLoan = try evaluateSingle("tổng lãi vay 500tr 9% 20 năm", locale: vietnamese)
        XCTAssertEqual(totalLoan.tokens.map(\.kind), [
            .keyword,  // tổng
            .keyword,  // lãi
            .keyword,  // vay
            .number,   // 500
            .currency, // tr
            .number,   // 9
            .operator, // %
            .number,   // 20
            .unit,     // năm
        ])
    }

    func testCompositionVariablesLineReferencesInCompoundingAndSectionTotals() throws {
        let document = """
        6
        5
        200M vnd
        gửi line3 6% 3 năm kỳ hạn line1 tháng
        gửi line3 6% 3 năm kỳ hạn line2 tháng
        góp (2 + 3)tr/tháng 8% 10 năm
        gửi 200tr 6% 3 năm + lãi kép 100tr 6% 3 năm

        gửi 200tr 6% 3 năm
        lãi kép 100tr 6% 3 năm
        total
        avg
        """
        let results = try evaluateDocument(document, locale: vietnamese)

        // Line 4: compounding period from line1 (6 months) divides 36 months
        assertDecimalClose(
            try unwrapMoney(results[3], currency: "VND"),
            fixtureDecimal("238810459.3058"),
            accuracy: fixtureDecimal("0.0000001")
        )
        XCTAssertEqual(results[3].references.map(\.target), [3, 1])

        // Line 5: compounding period from line2 (5 months) does not divide 36 months -> plain text
        XCTAssertEqual(results[4].kind, .comment)

        // Line 6: parenthesized deposit expression with /tháng
        assertDecimalClose(
            try unwrapMoney(results[5], currency: "VND"),
            fixtureDecimal("914730175.9085467217"),
            accuracy: fixtureDecimal("0.000001")
        )

        // Line 7: composition of two finance phrases
        XCTAssertEqual(try unwrapMoney(results[6], currency: "VND"), 238_203_200 + 19_101_600)

        // Lines 11-12: section total & avg
        XCTAssertEqual(try unwrapMoney(results[10], currency: "VND"), 238_203_200 + 19_101_600)
        XCTAssertEqual(try unwrapMoney(results[11], currency: "VND"), Decimal(238_203_200 + 19_101_600) / 2)

        // Non-divisible kỳ hạn with tag still stays plain text
        let taggedNonDivisible = try evaluateSingle("gửi 200tr 6% 10 tháng kỳ hạn 6 tháng #tk", locale: vietnamese)
        XCTAssertEqual(taggedNonDivisible.kind, .comment)

        // Period larger than term stays plain text
        let periodLargerThanTerm = try evaluateSingle("gửi 200tr 6% 6 tháng kỳ hạn 12 tháng", locale: vietnamese)
        XCTAssertEqual(periodLargerThanTerm.kind, .comment)

        // Period equal to term (1 period) works
        let periodEqualToTerm = try evaluateSingle("gửi 200tr 6% 6 tháng kỳ hạn 6 tháng", locale: vietnamese)
        XCTAssertEqual(try unwrapMoney(periodEqualToTerm, currency: "VND"), 206_000_000)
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

    private func unwrapMoney(_ result: LineResult, currency: String, file: StaticString = #filePath, line: UInt = #line) throws -> Decimal {
        guard case let .value(.money(amount, code)) = result.kind else {
            XCTFail("Expected money(\(currency)), received \(result.kind)", file: file, line: line)
            throw CancellationError()
        }
        XCTAssertEqual(code, currency, file: file, line: line)
        return amount
    }

    private func unwrapNumber(_ result: LineResult, file: StaticString = #filePath, line: UInt = #line) throws -> Decimal {
        guard case let .value(.number(amount)) = result.kind else {
            XCTFail("Expected number, received \(result.kind)", file: file, line: line)
            throw CancellationError()
        }
        return amount
    }

    private func assertDiagnostic(_ result: LineResult, message: String = "", file: StaticString = #filePath, line: UInt = #line) {
        if case .error = result.kind { return }
        XCTFail(message.isEmpty ? "Expected diagnostic, received \(result.kind)" : "\(message) (received \(result.kind))", file: file, line: line)
    }

    private func assertDecimalClose(
        _ actual: Decimal,
        _ expected: Decimal,
        accuracy: Decimal,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertFalse(actual.isNaN, "Value was NaN", file: file, line: line)
        XCTAssertLessThanOrEqual(abs(actual - expected), accuracy, "Actual \(actual) != expected \(expected) (±\(accuracy))", file: file, line: line)
    }
}
