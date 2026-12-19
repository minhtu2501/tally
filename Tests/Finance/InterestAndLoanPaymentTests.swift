import Foundation
import TallyEngine
import XCTest

final class InterestAndLoanPaymentTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let english = Locale(identifier: "en_US")
    private let formatter = TallyFormatter(precision: 6)

    // MARK: - Required examples & independently calculated amounts

    func testRequiredLoanPaymentExample() throws {
        let result = try evaluateSingle("vay 500tr lãi 9% 20 năm", locale: vietnamese)
        let amount = try unwrapMoney(result, currency: "VND")
        // Independent 60-digit calculation: 4498629.779250865191859232559894489715...
        assertDecimalClose(amount, fixtureDecimal("4498629.77925086519"), accuracy: fixtureDecimal("0.0000001"))
        XCTAssertEqual(formatter.format(.money(amount, currencyCode: "VND"), locale: vietnamese), "4.498.629,78 ₫")
        XCTAssertEqual(formatter.format(.money(amount, currencyCode: "VND"), locale: english), "4,498,629.78 ₫")
    }

    func testTraGopLoanPhraseMatchesVay() throws {
        let vayAmount = try unwrapMoney(try evaluateSingle("vay 500tr lãi 9% 20 năm", locale: vietnamese), currency: "VND")
        let traGopAmount = try unwrapMoney(try evaluateSingle("trả góp 500tr lãi 9% 20 năm", locale: vietnamese), currency: "VND")
        XCTAssertEqual(traGopAmount, vayAmount)
    }

    func testRequiredSimpleInterestExample() throws {
        let result = try evaluateSingle("lãi đơn 100tr 6% 6 tháng", locale: vietnamese)
        let amount = try unwrapMoney(result, currency: "VND")
        XCTAssertEqual(amount, 3_000_000)
        XCTAssertEqual(formatter.format(.money(amount, currencyCode: "VND"), locale: vietnamese), "3.000.000 ₫")
        XCTAssertEqual(formatter.format(.money(amount, currencyCode: "VND"), locale: english), "3,000,000 ₫")
    }

    func testIndependentlyCalculatedAmounts() throws {
        // 10,000 USD at 6% annual for 3 years (36 months) -> 304.21937451555118... USD
        let usdLoan = try evaluateSingle("vay 10000 USD lãi 6% 3 năm", locale: english)
        assertDecimalClose(
            try unwrapMoney(usdLoan, currency: "USD"),
            fixtureDecimal("304.21937451555118"),
            accuracy: fixtureDecimal("0.0000001")
        )

        // 1.5 billion VND at 8.25% annual for 15 years (180 months) -> 14552105.3668967282... VND
        let billionLoan = try evaluateSingle("vay 1,5 tỷ lãi 8,25% 15 năm", locale: vietnamese)
        assertDecimalClose(
            try unwrapMoney(billionLoan, currency: "VND"),
            fixtureDecimal("14552105.3668967282"),
            accuracy: fixtureDecimal("0.0000001")
        )

        // 1-month loan at 12% annual (1% monthly) -> exact 101,000,000 VND
        let oneMonth = try evaluateSingle("vay 100tr lãi 12% 1 tháng", locale: vietnamese)
        assertDecimalClose(
            try unwrapMoney(oneMonth, currency: "VND"),
            101_000_000,
            accuracy: fixtureDecimal("0.0000001")
        )

        // Simple interest with decimal comma: 100M * 6.5% * 18 / 12 = 9,750,000 VND
        let simpleVi = try evaluateSingle("lãi đơn 100tr 6,5% 18 tháng", locale: vietnamese)
        XCTAssertEqual(try unwrapMoney(simpleVi, currency: "VND"), 9_750_000)

        // Simple interest in USD: 10,000 * 4.5% * 12 / 12 = 450 USD
        let simpleUSD = try evaluateSingle("lãi đơn 10000 USD 4.5% 1 năm", locale: english)
        XCTAssertEqual(try unwrapMoney(simpleUSD, currency: "USD"), 450)
    }

    // MARK: - Annual/month equivalence & syntax variations

    func testAnnualAndMonthEquivalence() throws {
        let loanYears = try unwrapMoney(try evaluateSingle("vay 500tr lãi 9% 20 năm", locale: vietnamese), currency: "VND")
        let loanMonths = try unwrapMoney(try evaluateSingle("vay 500tr lãi 9% 240 tháng", locale: vietnamese), currency: "VND")
        XCTAssertEqual(loanYears, loanMonths)

        let simpleHalfYear = try unwrapMoney(try evaluateSingle("lãi đơn 100tr 6% 0,5 năm", locale: vietnamese), currency: "VND")
        let simpleSixMonths = try unwrapMoney(try evaluateSingle("lãi đơn 100tr 6% 6 tháng", locale: vietnamese), currency: "VND")
        XCTAssertEqual(simpleHalfYear, simpleSixMonths)
        XCTAssertEqual(simpleHalfYear, 3_000_000)

        let simpleOneYear = try unwrapMoney(try evaluateSingle("lãi đơn 100tr 6% 1 năm", locale: vietnamese), currency: "VND")
        let simpleTwelveMonths = try unwrapMoney(try evaluateSingle("lãi đơn 100tr 6% 12 tháng", locale: vietnamese), currency: "VND")
        XCTAssertEqual(simpleOneYear, simpleTwelveMonths)
        XCTAssertEqual(simpleOneYear, 6_000_000)

        let loanHalfYearEn = try unwrapMoney(try evaluateSingle("vay 100tr lãi 6% 0.5 years", locale: english), currency: "VND")
        let loanSixMonthsEn = try unwrapMoney(try evaluateSingle("vay 100tr lãi 6% 6 months", locale: english), currency: "VND")
        XCTAssertEqual(loanHalfYearEn, loanSixMonthsEn)
    }

    func testNaturalVietnameseSyntaxVariationsAndUnicodeNormalization() throws {
        let expectedAmount = try unwrapMoney(try evaluateSingle("vay 500tr lãi 9% 20 năm", locale: vietnamese), currency: "VND")
        let expected = LineResult.Kind.value(.money(expectedAmount, currencyCode: "VND"))
        let variants = [
            "vay 500tr 9% 20 năm",
            "vay 500tr lãi suất 9% trong 20 năm",
            "vay 500tr lãi 9%/năm kỳ hạn 20 năm",
            "vay 500tr 20 năm lãi 9%",
            "trả góp 500tr 20 năm 9%",
            "VAY 500TR LÃI 9% 20 NĂM",
            "vay 500 tr lãi 9% 20 năm",
            "vay 500 triệu lãi 9% 20 năm",
            "vay 500M vnd lãi 9% 20 năm",
            "vay 500.000.000₫ lãi 9% 20 năm",
            "vay ₫500.000.000 lãi 9% 20 năm",
            // NFD decomposed Vietnamese characters
            "tra\u{0309} go\u{0301}p 500tr la\u{0303}i 9% 20 na\u{0306}m",
        ]
        for line in variants {
            let actual = try evaluateSingle(line, locale: vietnamese)
            XCTAssertEqual(actual.kind, expected, "Variant failed: \(line)")
        }

        let expectedSimpleAmount = try unwrapMoney(try evaluateSingle("lãi đơn 100tr 6% 6 tháng", locale: vietnamese), currency: "VND")
        let expectedSimple = LineResult.Kind.value(.money(expectedSimpleAmount, currencyCode: "VND"))
        let simpleVariants = [
            "lãi đơn 100tr lãi 6% trong 6 tháng",
            "lãi đơn 100tr 6%/năm 6 tháng",
            "lãi đơn 100tr 6 tháng 6%",
            "LÃI ĐƠN 100TR 6% 6 THÁNG",
            "la\u{0303}i đo\u{031B}n 100tr 6% 6 tha\u{0301}ng",
        ]
        for line in simpleVariants {
            let actual = try evaluateSingle(line, locale: vietnamese)
            XCTAssertEqual(actual.kind, expectedSimple, "Simple interest variant failed: \(line)")
        }
    }

    // MARK: - Zero rate, decimal rates, tiny rates

    func testZeroRateLoanAndSimpleInterest() throws {
        let exact = try evaluateSingle("vay 120tr lãi 0% 1 năm", locale: vietnamese)
        XCTAssertEqual(try unwrapMoney(exact, currency: "VND"), 10_000_000)

        let installment = try evaluateSingle("trả góp 24tr 0% 12 tháng", locale: vietnamese)
        XCTAssertEqual(try unwrapMoney(installment, currency: "VND"), 2_000_000)

        let repeating = try evaluateSingle("vay 500tr lãi 0% 20 năm", locale: vietnamese)
        let repeatingAmount = try unwrapMoney(repeating, currency: "VND")
        assertDecimalClose(repeatingAmount, Decimal(500_000_000) / 240, accuracy: fixtureDecimal("0.0000001"))
        XCTAssertEqual(formatter.format(.money(repeatingAmount, currencyCode: "VND"), locale: vietnamese), "2.083.333,33 ₫")

        let zeroSimple = try evaluateSingle("lãi đơn 100tr 0% 6 tháng", locale: vietnamese)
        XCTAssertEqual(try unwrapMoney(zeroSimple, currency: "VND"), 0)
    }

    func testDecimalRatesInVietnameseAndEnglishLocales() throws {
        let vi = try evaluateSingle("vay 500tr lãi 9,5% 20 năm", locale: vietnamese)
        let en = try evaluateSingle("vay 500tr lãi 9.5% 20 năm", locale: english)
        let expected = fixtureDecimal("4660655.93916759008")
        assertDecimalClose(try unwrapMoney(vi, currency: "VND"), expected, accuracy: fixtureDecimal("0.0000001"))
        assertDecimalClose(try unwrapMoney(en, currency: "VND"), expected, accuracy: fixtureDecimal("0.0000001"))
    }

    func testTinyRateNumericalStability() throws {
        let zeroPayment = Decimal(100_000_000) / 240

        // 0.0001% annual over 240 months -> 416670.85070833309...
        let tiny1 = try unwrapMoney(try evaluateSingle("vay 100tr lãi 0.0001% 20 năm", locale: english), currency: "VND")
        assertDecimalClose(tiny1, fixtureDecimal("416670.85070833309"), accuracy: fixtureDecimal("0.0000001"))

        // 1e-12% annual (where naive Double 1 - (1+i)^(-n) suffers severe cancellation)
        let tiny2 = try unwrapMoney(try evaluateSingle("vay 100tr lãi 0.000000000001% 20 năm", locale: english), currency: "VND")
        assertDecimalClose(tiny2, fixtureDecimal("416666.666666708507"), accuracy: fixtureDecimal("0.000000001"))
        XCTAssertGreaterThan(tiny2, zeroPayment)

        // 1e-25% annual: stays finite and smoothly approaches P/n without division by zero
        let tiny3 = try unwrapMoney(try evaluateSingle("vay 100tr lãi 0.0000000000000000000000001% 20 năm", locale: english), currency: "VND")
        XCTAssertFalse(tiny3.isNaN)
        assertDecimalClose(tiny3, zeroPayment, accuracy: fixtureDecimal("0.0000001"))
    }

    // MARK: - Currency preservation & conversions

    func testCurrencyPreservationAndPlainNumbers() throws {
        let eur = try evaluateSingle("vay 10000 EUR lãi 6% 3 năm", locale: english)
        assertDecimalClose(try unwrapMoney(eur, currency: "EUR"), fixtureDecimal("304.21937451555"), accuracy: fixtureDecimal("0.0000001"))

        let usdMillion = try evaluateSingle("vay 10 triệu USD lãi 6% 3 năm", locale: english)
        assertDecimalClose(try unwrapMoney(usdMillion, currency: "USD"), fixtureDecimal("304219.37451555"), accuracy: fixtureDecimal("0.001"))

        let unitless = try evaluateSingle("vay 500M lãi 9% 20 năm", locale: english)
        guard case let .value(.number(unitlessAmount)) = unitless.kind else {
            return XCTFail("Expected unitless number, received \(unitless.kind)")
        }
        assertDecimalClose(unitlessAmount, fixtureDecimal("4498629.779250865"), accuracy: fixtureDecimal("0.0000001"))

        // Explicit currency conversion after finance calculation
        let converted = try evaluateSingle("vay 10000 USD lãi 6% 3 năm in VND", locale: english)
        let expectedVND = fixtureDecimal("304.21937451555118") * VietnameseNotesEnvironment.usdToVND
        assertDecimalClose(try unwrapMoney(converted, currency: "VND"), expectedVND, accuracy: fixtureDecimal("0.01"))
    }

    // MARK: - Large and invalid inputs

    func testLargeValidInputsAndOverflowGuards() throws {
        // Large valid principal
        let huge = try evaluateSingle("vay 100000 tỷ lãi 12% 30 năm", locale: vietnamese)
        let hugeAmount = try unwrapMoney(huge, currency: "VND")
        XCTAssertGreaterThan(hugeAmount, 0)
        XCTAssertFalse(hugeAmount.isNaN)

        // High rate + long term where naive (1+i)^n overflows Double/Decimal,
        // yet payment converges smoothly to P * i = 500M * 10 / 12
        let highRate = try evaluateSingle("vay 500tr lãi 1000% 100 năm", locale: vietnamese)
        let highRateAmount = try unwrapMoney(highRate, currency: "VND")
        assertDecimalClose(highRateAmount, Decimal(500_000_000) * 10 / 12, accuracy: fixtureDecimal("0.000001"))

        // Arithmetic overflow in simple interest must produce a diagnostic
        let overflowSimple = try evaluateDocument(
            "p = 10^150\nlãi đơn p 10000000000000000000% 100 năm",
            locale: english
        )
        assertDiagnostic(overflowSimple[1])
    }

    func testInvalidFinanceInputsProduceDiagnostics() throws {
        let invalidViLines = [
            "vay 500tr lãi 9% 0 năm",
            "vay 500tr lãi 9% 0 tháng",
            "vay 500tr lãi 9% -5 năm",
            "vay 500tr lãi 9% -12 tháng",
            "vay 500tr lãi 9% 1,5 tháng",
            "vay 500tr lãi 9% 1,7 năm",
            "vay 500tr lãi 9% 999999999 năm",
            "vay 500tr lãi -9% 20 năm",
            "vay 500tr lãi 1%/tháng 20 năm",
            "vay -500tr lãi 9% 20 năm",
            "vay 0tr lãi 9% 20 năm",
            "lãi đơn 100tr 6% 0 tháng",
            "lãi đơn 100tr 6% -6 tháng",
            "lãi đơn 100tr 6% 1,5 tháng",
            "lãi đơn 100tr -6% 6 tháng",
            "lãi đơn -100tr 6% 6 tháng",
            "lãi đơn 0tr 6% 6 tháng",
        ]
        for line in invalidViLines {
            let result = try evaluateSingle(line, locale: vietnamese)
            assertDiagnostic(result, message: "Expected diagnostic for: \(line)")
        }
    }

    // MARK: - Regressions: ordinary notes, partial typing, equations, comments, assignments

    func testPartialTypingAndOrdinaryNotesStayPlainText() throws {
        let plainTextLines = [
            // Partial typing
            "vay 500",
            "vay 500tr",
            "vay 500tr lãi",
            "vay 500tr lãi 9%",
            "vay 500tr lãi 9% 20",
            "vay 500tr 9%",
            "vay 500tr 9% 20",
            "trả góp",
            "trả góp 500tr",
            "trả góp 500tr 9%",
            "lãi đơn",
            "lãi đơn 100tr",
            "lãi đơn 100tr 6%",
            "lãi đơn 100tr 6% 6",
            // Ordinary Vietnamese notes
            "vay tiền mua nhà",
            "vay bạn 500tr trả cuối năm",
            "trả góp iPhone 0% qua thẻ",
            "lãi đơn giản 6% 1 năm",
            "vay 500tr lãi rẻ 20 năm",
            "vay 500tr lãi 9% 20 năm ở ngân hàng ACB",
            "Tạm ứng: 50.000đ",
            "50.000đ",
            "Tiền điện: 1tr850 + 2tr400 + 350K + 150K = 4tr750",
            // Equation lines
            "vay 500tr lãi 9% 20 năm = 4,5tr",
            // Comments
            "// vay 500tr lãi 9% 20 năm",
        ]
        for line in plainTextLines {
            let result = try evaluateSingle(line, locale: vietnamese)
            XCTAssertEqual(result.kind, .comment, "Expected plain text (.comment) for: \(line)")
            XCTAssertFalse(result.tokens.contains { $0.kind == .invalid }, "Unexpected invalid token for: \(line)")
        }

        let header = try evaluateSingle("# vay 500tr lãi 9% 20 năm", locale: vietnamese)
        XCTAssertEqual(header.kind, .header)
    }

    func testVariableNamedVayAndExistingSyntaxStillWork() throws {
        let results = try evaluateDocument(
            """
            vay = 500M vnd
            vay * 2
            160M x 5,5% / 12
            1usd in vnd
            """,
            locale: vietnamese
        )
        XCTAssertEqual(try unwrapMoney(results[0], currency: "VND"), 500_000_000)
        XCTAssertEqual(try unwrapMoney(results[1], currency: "VND"), 1_000_000_000)
        guard case let .value(.number(percentCalc)) = results[2].kind else {
            return XCTFail("Expected number on line 3, got \(results[2].kind)")
        }
        XCTAssertEqual(percentCalc, Decimal(8_800_000) / 12)
        XCTAssertEqual(try unwrapMoney(results[3], currency: "VND"), VietnameseNotesEnvironment.usdToVND)
    }

    // MARK: - Integration with lineN, prev, variables, labels, tags, totals

    func testIntegrationWithLineReferencesVariablesLabelsTagsAndTotals() throws {
        let document = """
        Vay mua nhà: vay 500tr lãi 9% 20 năm #nha
        line1 * 240
        Tiền lãi: lãi đơn 100tr 6% 6 tháng #nha
        #nha total
        von = 500M vnd
        gop = vay von lãi 9% 20 năm
        prev * 12

        vay 120tr lãi 0% 1 năm
        lãi đơn 100tr 6% 6 tháng
        total
        """
        let results = try evaluateDocument(document, locale: vietnamese)

        // Line 1: monthly payment
        let monthly = try unwrapMoney(results[0], currency: "VND")
        assertDecimalClose(monthly, fixtureDecimal("4498629.779250865"), accuracy: fixtureDecimal("0.0000001"))

        // Line 2: line1 * 240 uses unrounded precision (1,079,671,147.02, NOT .20)
        let totalPaid = try unwrapMoney(results[1], currency: "VND")
        XCTAssertEqual(formatter.format(.money(totalPaid, currencyCode: "VND"), locale: vietnamese), "1.079.671.147,02 ₫")

        // Line 3: simple interest
        let interest = try unwrapMoney(results[2], currency: "VND")
        XCTAssertEqual(interest, 3_000_000)

        // Line 4: #nha total adds line 1 + line 3
        let tagTotal = try unwrapMoney(results[3], currency: "VND")
        assertDecimalClose(tagTotal, monthly + 3_000_000, accuracy: fixtureDecimal("0.0000001"))

        // Line 6: assignment using variable principal
        let gop = try unwrapMoney(results[5], currency: "VND")
        XCTAssertEqual(gop, monthly)

        // Line 7: prev * 12
        let yearly = try unwrapMoney(results[6], currency: "VND")
        assertDecimalClose(yearly, monthly * 12, accuracy: fixtureDecimal("0.000001"))

        // Line 11: section total (10M + 3M = 13M)
        let sectionTotal = try unwrapMoney(results[10], currency: "VND")
        XCTAssertEqual(sectionTotal, 13_000_000)
    }

    func testPrincipalFromLineReference() throws {
        let results = try evaluateDocument(
            """
            500M vnd
            vay line1 lãi 9% 20 năm
            """,
            locale: vietnamese
        )
        let monthly = try unwrapMoney(results[1], currency: "VND")
        assertDecimalClose(monthly, fixtureDecimal("4498629.779250865"), accuracy: fixtureDecimal("0.0000001"))
        XCTAssertEqual(results[1].references.map(\.target), [1])
    }

    func testFinanceSyntaxHighlightingTokens() throws {
        let result = try evaluateSingle("vay 500tr lãi 9% 20 năm", locale: vietnamese)
        XCTAssertEqual(result.tokens.map(\.kind), [
            .keyword,  // vay
            .number,   // 500
            .currency, // tr
            .keyword,  // lãi
            .number,   // 9
            .operator, // %
            .number,   // 20
            .unit,     // năm
        ])
    }

    func testCrossoverContinuityAndExtremeOverflowDiagnostics() throws {
        // Continuity across small-rate series / standard power crossover (n * ln(1 + i) ~= 0.01)
        assertDecimalClose(
            try unwrapMoney(try evaluateSingle("vay 100tr lãi 0.049% 20 năm", locale: english), currency: "VND"),
            fixtureDecimal("418720.1748686872"),
            accuracy: fixtureDecimal("0.00000001")
        )
        assertDecimalClose(
            try unwrapMoney(try evaluateSingle("vay 100tr lãi 0.05% 20 năm", locale: english), currency: "VND"),
            fixtureDecimal("418762.1526393748"),
            accuracy: fixtureDecimal("0.00000001")
        )
        assertDecimalClose(
            try unwrapMoney(try evaluateSingle("vay 100tr lãi 0.051% 20 năm", locale: english), currency: "VND"),
            fixtureDecimal("418804.1331875905"),
            accuracy: fixtureDecimal("0.00000001")
        )

        // Continuity across standard power / asymptotic crossover (n * ln(1 + i) ~= 200)
        assertDecimalClose(
            try unwrapMoney(try evaluateSingle("vay 500tr lãi 200% 100 năm", locale: english), currency: "VND"),
            Decimal(500_000_000) * 2 / 12,
            accuracy: fixtureDecimal("0.000001")
        )
        assertDecimalClose(
            try unwrapMoney(try evaluateSingle("vay 500tr lãi 250% 100 năm", locale: english), currency: "VND"),
            Decimal(500_000_000) * fixtureDecimal("2.5") / 12,
            accuracy: fixtureDecimal("0.000001")
        )

        // Out-of-range numeric literals inside complete finance phrases must report diagnostics, not silently become text
        let hugeDigits = String(repeating: "9", count: 200)
        assertDiagnostic(try evaluateSingle("vay \(hugeDigits)tr lãi 9% 20 năm", locale: vietnamese))
        assertDiagnostic(try evaluateSingle("vay 500tr lãi \(hugeDigits)% 20 năm", locale: vietnamese))
        assertDiagnostic(try evaluateSingle("vay 500tr lãi 9% \(hugeDigits) năm", locale: vietnamese))

        // Loan payment multiplication overflow (principal * monthlyRate > Decimal max)
        let loanOverflow = try evaluateDocument(
            "p = 10^160\nvay p lãi 10000000000% 20 năm",
            locale: english
        )
        assertDiagnostic(loanOverflow[1])

        // Wrong decimal separator for locale reports diagnostic on complete finance phrase
        assertDiagnostic(try evaluateSingle("vay 500tr lãi 9.5% 20 năm", locale: vietnamese))
        assertDiagnostic(try evaluateSingle("vay 500tr lãi 9,5% 20 năm", locale: english))
    }

    func testFinanceCompositionAndLineReferencesInAllSlots() throws {
        let document = """
        9%
        20
        vay 500tr lãi line1 line2 năm
        (vay 500tr lãi 9% 20 năm) * 240
        vay 500tr lãi 9% 20 năm * 12
        vay (600 - 100)tr lãi 9% 20 năm
        vay 500tr lãi 9% 20 năm + lãi đơn 100tr 6% 6 tháng
        """
        let results = try evaluateDocument(document, locale: vietnamese)
        let monthly = try unwrapMoney(results[2], currency: "VND")
        assertDecimalClose(monthly, fixtureDecimal("4498629.779250865"), accuracy: fixtureDecimal("0.0000001"))
        XCTAssertEqual(results[2].references.map(\.target), [1, 2])

        let totalPaid = try unwrapMoney(results[3], currency: "VND")
        assertDecimalClose(totalPaid, monthly * 240, accuracy: fixtureDecimal("0.0001"))

        let yearly = try unwrapMoney(results[4], currency: "VND")
        assertDecimalClose(yearly, monthly * 12, accuracy: fixtureDecimal("0.0001"))

        let parenPrincipal = try unwrapMoney(results[5], currency: "VND")
        XCTAssertEqual(parenPrincipal, monthly)

        let combined = try unwrapMoney(results[6], currency: "VND")
        assertDecimalClose(combined, monthly + 3_000_000, accuracy: fixtureDecimal("0.0000001"))
    }

    func testFinancePerformanceOnMixedDocument() throws {
        var lines: [String] = []
        for idx in 1...100 {
            let principal = 100 + idx
            lines += [
                "Vay \(idx): vay \(principal)tr lãi 9% 20 năm #loan",
                "lãi đơn \(principal)tr 6% 6 tháng #interest",
                "trả góp \(principal)tr 0% 12 tháng",
                "vay \(principal)tr lãi 9%",
                "Ghi chú tháng \(idx): 150tr",
            ]
        }
        let document = lines.joined(separator: "\n")
        let evaluator = TallyEvaluator(parser: TallyParser(locale: vietnamese))
        let start = CFAbsoluteTimeGetCurrent()
        let results = try evaluator.evaluate(document, context: VietnameseNotesEnvironment.context)
        let elapsed = CFAbsoluteTimeGetCurrent() - start
        XCTAssertEqual(results.count, 500)
        // Verify each 5-line block evaluated cleanly (3 values, 2 plain text)
        for block in 0..<100 {
            let base = block * 5
            if case .value(.money(_, "VND")) = results[base].kind {} else { XCTFail("Block \(block) line 0") }
            if case .value(.money(_, "VND")) = results[base + 1].kind {} else { XCTFail("Block \(block) line 1") }
            if case .value(.money(_, "VND")) = results[base + 2].kind {} else { XCTFail("Block \(block) line 2") }
            XCTAssertEqual(results[base + 3].kind, .comment)
            XCTAssertEqual(results[base + 4].kind, .value(.number(150_000_000)))
        }
        // 500 mixed finance lines should finish well under 0.5 seconds
        XCTAssertLessThan(elapsed, 0.5)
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
