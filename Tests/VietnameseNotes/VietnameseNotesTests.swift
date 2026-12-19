import Foundation
import TallyEngine
import XCTest

/// The sample note evaluated with the Vietnamese region (`.` groups, `,` decimal).
final class VietnameseNotesTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let english = Locale(identifier: "en_US")

    private static let sampleExpectations: [ExpectedLine] = [
        .money(VietnameseNotesEnvironment.usdToVND, currency: "VND"), // 1usd in vnd
        .comment, // M jpy in vnd
        .money(VietnameseNotesEnvironment.eurToVND, currency: "VND"), // 1euro in vnd
        .blank,
        .money(1_020_000, currency: "VND"), // cafe = 40 x 25500 vnd
        .money(12_240_000, currency: "VND"), // cafe x 12
        .blank,
        .number("31.1"), // chi = 3,2(sieuthi) + ...
        .blank,
        .number(152), // 45 x 4 + 60 − (12,5x2) − 8 − 15 − 8,9 − chi
        .blank,
        .number(Decimal(8_800_000) / 12), // 160M x 5,5% / 12
        .blank,
        .comment, // // 123456789000 - Bank
        .number(45_120_750),
        .blank,
        .comment, // Mình gửi bạn ...
        .blank,
        .comment, // 1. Các khoản ...
        .number(150_000_000), // Tạm ứng: 150tr
        .comment, // Tiền điện: ... = 4tr750
        .number(1_200_000), // Anh Nam ứng (...): 1tr200
        .number(3_650_000), // Bàn ghế + kệ sách: 3tr650
        .number(161_350_000), // → Tổng đã thanh toán: 161tr350 (ngàn đồng)
        .blank,
        .comment, // 2. Khoản giữ lại bảo hành:
        .comment, // 9tr000 (...)
    ]

    static let fixtures: [AcceptanceFixture] = [
        .init("vi-sample-document", VietnameseNotesSample.document, sampleExpectations),
        .init("vi-usd-to-vnd", "1usd in vnd", .money(VietnameseNotesEnvironment.usdToVND, currency: "VND")),
        .init("vi-bare-scale-is-text", "M jpy in vnd", .comment),
        .init("vi-euro-to-vnd", "1euro in vnd", .money(VietnameseNotesEnvironment.eurToVND, currency: "VND")),
        .init("vi-x-assignment", "cafe = 40 x 25500 vnd\ncafe x 12", [
            .money(1_020_000, currency: "VND"), .money(12_240_000, currency: "VND"),
        ]),
        .init("vi-decimal-comma-labels", "chi = 3,2(sieuthi) + 5(xangxe) + 12(tiendien) + 8,4(tiennuoc) + 2,5(internet)",
              .number("31.1")),
        .init("vi-unicode-minus", "chi = 31,1\n45 x 4 + 60 − (12,5x2) − 8 − 15 − 8,9 − chi", [
            .number("31.1"), .number(152),
        ]),
        .init("vi-scale-percent", "160M x 5,5% / 12", .number(Decimal(8_800_000) / 12)),
        .init("vi-comment", "// 123456789000 - Bank", .comment),
        .init("vi-plain-number", "45120750", .number(45_120_750)),
        .init("vi-decimal-comma", "4,8", .number("4.8")),
        .init("vi-grouping-period", "280.000", .number(280_000)),
        .init("vi-grouping-and-decimal", "1.234.567,25", .number("1234567.25")),
        .init("vi-period-needs-three-digits", "1.5", .diagnostic),
        .init("vi-percent-with-decimal-comma", "12,5% of 80", .number(10)),
        .init("vi-money-with-grouping", "25.000 VND to USD", .diagnostic), // no VND→USD rate in this snapshot
        .init("vi-k-scale", "640k + 250k", .number(890_000)),
        .init("vi-uppercase-k-is-thousand", "640K", .number(640_000)),
    ]

    static let englishFixtures: [AcceptanceFixture] = [
        .init("en-decimal-comma-is-an-error", "4,8", .diagnostic),
        .init("en-grouping-comma", "1,234.5", .number("1234.5")),
        .init("en-period-is-decimal", "280.000", .number(280)),
        .init("en-x-multiplies", "12.5x2", .number("25")),
        .init("en-prose", "Mình gửi bạn chi tiết", .comment),
    ]

    func testSampleAndVietnameseFixtures() throws {
        try assertFixtures(Self.fixtures, locale: vietnamese)
    }

    func testEnglishLocaleKeepsCommaGrouping() throws {
        try assertFixtures(Self.englishFixtures, locale: english)
        // The default parser is locale-independent and reads English-style numbers.
        let results = try TallyEvaluator(parser: TallyParser()).evaluate("1,234.5", context: VietnameseNotesEnvironment.context)
        XCTAssertEqual(results.first?.kind, .value(.number(fixtureDecimal("1234.5"))))
    }

    func testSampleDisplaysWithVietnameseSeparators() throws {
        let evaluator = TallyEvaluator(parser: TallyParser(locale: vietnamese))
        let results = try evaluator.evaluate(VietnameseNotesSample.document, context: VietnameseNotesEnvironment.context)
        let formatter = TallyFormatter(precision: 6)
        let shown = Dictionary(uniqueKeysWithValues: results.compactMap { result -> (Int, String)? in
            guard case let .value(value) = result.kind else { return nil }
            return (result.line.number + 1, formatter.format(value, locale: vietnamese))
        })
        XCTAssertEqual(shown, [
            1: "26.119,89 ₫",
            3: "27.893,08 ₫",
            5: "1.020.000 ₫",
            6: "12.240.000 ₫",
            8: "31,1",
            10: "152",
            12: "733.333,33",
            15: "45.120.750",
            20: "150.000.000",
            22: "1.200.000",
            23: "3.650.000",
            24: "161.350.000",
        ])
    }

    func testNoteTextHasNoErrorHighlight() throws {
        let evaluator = TallyEvaluator(parser: TallyParser(locale: vietnamese))
        let results = try evaluator.evaluate(VietnameseNotesSample.document, context: VietnameseNotesEnvironment.context)
        for result in results {
            if case .error = result.kind { XCTFail("Line \(result.line.number + 1) shows an error") }
            XCTAssertFalse(result.tokens.contains { $0.kind == .invalid }, "Line \(result.line.number + 1)")
        }
        // Labels and inline labels are dimmed like comments; the values keep their colors.
        let chi = results[7].tokens
        XCTAssertEqual(chi.filter { $0.kind == .comment }.count, 15)
        XCTAssertTrue(chi.contains { $0.kind == .number })
        // `x` between numbers is highlighted as an operator.
        XCTAssertTrue(results[4].tokens.contains { $0.kind == .operator && $0.range == SourceRange(location: 10, length: 1) })
    }

    private func assertFixtures(_ fixtures: [AcceptanceFixture], locale: Locale) throws {
        let evaluator = TallyEvaluator(parser: TallyParser(locale: locale))
        let context = VietnameseNotesEnvironment.context
        for fixture in fixtures {
            let actual = try evaluator.evaluate(fixture.document, context: context)
            for failure in AcceptanceRunner.failures(in: fixture, actual: actual, context: context) {
                XCTFail(failure)
            }
        }
    }
}

final class TallyFormatterPrecisionTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let english = Locale(identifier: "en_US")

    func testMoneyShowsAtMostCents() {
        let formatter = TallyFormatter(precision: 6)
        XCTAssertEqual(formatter.format(.money(fixtureDecimal("26119.894512"), currencyCode: "VND"), locale: vietnamese),
                       "26.119,89 ₫")
        XCTAssertEqual(formatter.format(.money(fixtureDecimal("12.5"), currencyCode: "USD"), locale: english), "12.5 USD")
    }

    func testNumbersTrimLongDecimals() {
        let formatter = TallyFormatter(precision: 6)
        XCTAssertEqual(formatter.format(.number(Decimal(8_800_000) / 12), locale: vietnamese), "733.333,33")
        XCTAssertEqual(formatter.format(.number(Decimal(8_800_000) / 12), locale: english), "733,333.33")
        XCTAssertEqual(formatter.format(.number(Decimal(10) / 3), locale: english), "3.33")
        XCTAssertEqual(formatter.format(.number(Decimal(1) / 3), locale: english), "0.333")
        XCTAssertEqual(formatter.format(.number(fixtureDecimal("0.000123456")), locale: english), "0.000123")
        XCTAssertEqual(formatter.format(.number(fixtureDecimal("31.1")), locale: vietnamese), "31,1")
        XCTAssertEqual(formatter.format(.percentage(fixtureDecimal("0.055")), locale: english), "5.5%")
    }

    func testUserPrecisionStillCaps() {
        let formatter = TallyFormatter(precision: 0)
        XCTAssertEqual(formatter.format(.number(fixtureDecimal("2.5")), locale: english), "3")
        XCTAssertEqual(formatter.format(.money(fixtureDecimal("2.5"), currencyCode: "USD"), locale: english), "3 USD")
    }
}
