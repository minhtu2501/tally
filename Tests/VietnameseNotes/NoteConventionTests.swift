import Foundation
import TallyEngine
import XCTest

/// Note-taking conventions:
/// 1. dong shows as `₫`, 2. `K` after a number means thousand, 3. `a + b = c` lines are note text.
final class NoteConventionTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let english = Locale(identifier: "en_US")

    // MARK: Fixtures that read the same in both locales (no grouping or decimal separators).

    static let sharedFixtures: [AcceptanceFixture] = [
        // `₫` is read like `vnd`, after or before the amount.
        .init("dong-sign-after", "50000₫", .money(50_000, currency: "VND")),
        .init("dong-sign-spaced", "50000 ₫", .money(50_000, currency: "VND")),
        .init("dong-sign-before", "₫50000", .money(50_000, currency: "VND")),
        .init("dong-sign-before-with-scale", "₫640K", .money(640_000, currency: "VND")),
        .init("dong-sign-target", "2 usd in ₫", .money(fixtureDecimal("52239.78"), currency: "VND")),
        .init("dong-codes-still-work", "5 vnd + 5 VND", .money(10, currency: "VND")),
        .init("dong-sign-is-not-a-variable", "₫ = 5", .comment), // not an assignment, so note text
        // uppercase `K` is thousand, glued or spaced, like `k` and `M`.
        .init("uppercase-k-glued", "640K", .number(640_000)),
        .init("uppercase-k-sum", "250K + 640K", .number(890_000)),
        .init("uppercase-k-spaced", "640 K", .number(640_000)),
        .init("lowercase-k-spaced", "640 k", .number(640_000)),
        .init("million-spaced", "2 M", .number(2_000_000)),
        .init("uppercase-k-money", "640K vnd", .money(640_000, currency: "VND")),
        .init("uppercase-k-spaced-money", "640 K vnd", .money(640_000, currency: "VND")),
        .init("uppercase-k-dong-sign", "640K₫", .money(640_000, currency: "VND")),
        .init("uppercase-k-times", "3 x 250K", .number(750_000)),
        .init("kilobytes-stay-a-unit", "2 KB to B", .quantity(2_000, destination: "B", dimension: .data)),
        .init("lowercase-m-stays-meters", "2 m to cm", .quantity(200, destination: "cm", dimension: .length)),
        // Kelvin: the word, the degree sign, or a conversion target.
        .init("kelvin-word", "640 kelvin", .quantity(640, destination: "K", dimension: .temperature)),
        .init("kelvin-degree-sign", "640 °K", .quantity(640, destination: "K", dimension: .temperature)),
        .init("kelvin-target", "0 °C to K", .quantity(fixtureDecimal("273.15"), destination: "K", dimension: .temperature)),
        .init("kelvin-to-celsius-word", "300 kelvin to °C", .quantity(
            fixtureDecimal("26.85"), destination: "°C", dimension: .temperature)),
        // `=` that is not an assignment makes the line note text.
        .init("equation-is-text", "3 + 4 = 7", .comment),
        .init("wrong-equation-is-text", "3 + 4 = 8", .comment),
        .init("equation-with-k-is-text", "250K + 640K = 890K", .comment),
        .init("equation-with-shorthand-is-text", "1tr850 + 2tr400 + 350K + 150K = 4tr750", .comment),
        .init("equation-number-first-is-text", "5 = 5", .comment),
        .init("equation-trailing-equals-is-text", "3 + 4 =", .comment),
        .init("equation-variables-is-text", "a = 2\nb = 3\na + b = 5", [.number(2), .number(3), .comment]),
        .init("equation-chain-is-text", "a = 2 = 2", .comment),
        .init("equation-keeps-prev", "8\n1 + 1 = 2\nprev * 2", [.number(8), .comment, .number(16)]),
        .init("equation-keeps-comment", "1 + 1 = 2 // check", .comment),
        .init("assignment-still-works", "total2 = 250K + 640K", .number(890_000)),
        .init("assignment-error-still-shows", "price = 3 +", .diagnostic),
        .init("assignment-failure-still-shows", "price = 1 / 0", .diagnostic),
    ]

    static let vietnameseFixtures: [AcceptanceFixture] = [
        .init("vi-dong-sign-grouped", "50.000₫", .money(50_000, currency: "VND")),
        .init("vi-dong-sign-before-grouped", "₫50.000", .money(50_000, currency: "VND")),
        .init("vi-k-with-decimal-comma", "1,5K", .number(1_500)),
        .init("vi-tien-dien", "Tiền điện: 1tr850 + 2tr400 + 350K + 150K = 4tr750", .comment),
        .init("vi-k-sum", "250K + 640K", .number(890_000)),
    ]

    static let englishFixtures: [AcceptanceFixture] = [
        .init("en-dong-sign-grouped", "50,000₫", .money(50_000, currency: "VND")),
        .init("en-k-with-decimal", "1.5K", .number(1_500)),
        .init("en-equation-is-text", "1,000 + 2,000 = 3,000", .comment),
    ]

    func testConventionsInVietnameseLocale() throws {
        try assertFixtures(Self.sharedFixtures + Self.vietnameseFixtures, locale: vietnamese)
    }

    func testConventionsInEnglishLocale() throws {
        try assertFixtures(Self.sharedFixtures + Self.englishFixtures, locale: english)
    }

    func testDongDisplaysWithSign() throws {
        XCTAssertEqual(try shown("cafe = 40 x 25500 vnd", locale: vietnamese), "1.020.000 ₫")
        XCTAssertEqual(try shown("cafe = 40 x 25500 vnd", locale: english), "1,020,000 ₫")
        XCTAssertEqual(try shown("640K vnd", locale: vietnamese), "640.000 ₫")
        XCTAssertEqual(try shown("₫50.000", locale: vietnamese), "50.000 ₫")
        XCTAssertEqual(try shown("1usd in vnd", locale: vietnamese), "26.119,89 ₫")
        // Other currencies keep their ISO code.
        XCTAssertEqual(try shown("12,5 usd", locale: vietnamese), "12,5 USD")
        XCTAssertEqual(try shown("3 euros", locale: english), "3 EUR")
    }

    func testEquationLinesHaveNoErrorOrTokens() throws {
        let evaluator = TallyEvaluator(parser: TallyParser(locale: vietnamese))
        let results = try evaluator.evaluate("3 + 4 = 8\n1 + 1 = 2 // check", context: VietnameseNotesEnvironment.context)
        XCTAssertEqual(results.map(\.kind), [.comment, .comment])
        XCTAssertEqual(results[0].tokens, [])
        XCTAssertEqual(results[1].tokens.map(\.kind), [.comment])
    }

    func testSpacedScaleIsHighlightedAsNumber() throws {
        let evaluator = TallyEvaluator(parser: TallyParser(locale: english))
        let results = try evaluator.evaluate("640 K vnd", context: VietnameseNotesEnvironment.context)
        XCTAssertEqual(results[0].tokens.map(\.kind), [.number, .number, .currency])
    }

    private func shown(_ document: String, locale: Locale) throws -> String? {
        let evaluator = TallyEvaluator(parser: TallyParser(locale: locale))
        let results = try evaluator.evaluate(document, context: VietnameseNotesEnvironment.context)
        guard case let .value(value) = results.last?.kind else { return nil }
        return TallyFormatter(precision: 6).format(value, locale: locale)
    }

    private func assertFixtures(_ fixtures: [AcceptanceFixture], locale: Locale) throws {
        let evaluator = TallyEvaluator(parser: TallyParser(locale: locale))
        let context = VietnameseNotesEnvironment.context
        for fixture in fixtures {
            let actual = try evaluator.evaluate(fixture.document, context: context)
            for failure in AcceptanceRunner.failures(in: fixture, actual: actual, context: context) {
                XCTFail("[\(locale.identifier)] \(failure)")
            }
        }
    }
}
