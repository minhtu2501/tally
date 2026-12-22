import Foundation
import TallyEngine
import XCTest

/// `TallyEvaluator.totals(of:)`, which adds up lines picked out of a note, and which lines are aggregates.
final class TotalsOfValuesTests: XCTestCase {
    private let english = Locale(identifier: "en_US")
    private let context = VietnameseNotesEnvironment.context

    /// The values of a note's lines add up exactly as a `total` and an `avg` line below them would.
    func testMatchesTotalAndAverageLines() throws {
        for lines in [
            ["100", "200", "50"],
            ["100 USD", "250 USD", "1.5 USD"],
            ["1 km", "500 m", "20 cm"],
            ["500 m", "1 km"],
            ["10%", "5%"],
            ["100 USD in VND", "2,000,000 VND"],
            ["1/3", "2/3", "1"],
            ["-5", "5"],
            ["2 h", "30 min"],
        ] {
            let results = try evaluate(lines.joined(separator: "\n") + "\ntotal\navg")
            let values = results.dropLast(2).compactMap(value)
            XCTAssertEqual(values.count, lines.count, "\(lines)")
            let totals = TallyEvaluator.totals(of: values, context: context)
            XCTAssertEqual(try totals.sum.get(), value(results[lines.count]), "\(lines)")
            XCTAssertEqual(try totals.average.get(), value(results[lines.count + 1]), "\(lines)")
        }
    }

    /// When a `total` or `avg` of the lines is an error, so is each of these, with the same message, and a
    /// reason taken from the two values the addition stopped at.
    func testFailsWhereTotalAndAverageFail() throws {
        let huge = "3" + String(repeating: "0", count: 165)
        let tiny = "0." + String(repeating: "0", count: 127) + "1"
        for (lines, reason) in [
            (["5 USD", "7 EUR"], TotalsFailure.Reason.differentCurrencies), (["5", "7 USD"], .differentKinds),
            (["1 kg", "1 m"], .incompatibleUnits), (["10%", "100"], .differentKinds), (["10%", "100 USD"], .differentKinds),
            ([huge, huge], .outOfRange),
            // The range is exceeded before the unit is reached, and the other way round.
            ([huge, huge, "1 m"], .outOfRange), (["1 m", "1 kg", huge, huge], .incompatibleUnits),
            (["5 USD", "7 USD", "1 EUR", "2"], .differentCurrencies),
        ] {
            let results = try evaluate(lines.joined(separator: "\n") + "\ntotal\navg")
            let totals = TallyEvaluator.totals(of: results.dropLast(2).compactMap(value), context: context)
            for (result, line) in [(totals.sum, results[lines.count]), (totals.average, results[lines.count + 1])] {
                guard case .failure(let failure) = result, case .error(let diagnostic) = line.kind else {
                    return XCTFail("\(lines): \(result) versus \(line.kind)")
                }
                XCTAssertEqual(failure.reason, reason, "\(lines)")
                XCTAssertEqual(failure.message, diagnostic.message, "\(lines)")
            }
        }
        // Only the average is out of range: the sum still stands.
        let results = try evaluate("\(tiny)\n0\ntotal\navg")
        let totals = TallyEvaluator.totals(of: results.dropLast(2).compactMap(value), context: context)
        XCTAssertEqual(try totals.sum.get(), value(results[2]))
        guard case .failure(let failure) = totals.average, case .error(let diagnostic) = results[3].kind else {
            return XCTFail("\(totals.average) versus \(results[3].kind)")
        }
        XCTAssertEqual(failure.reason, .outOfRange)
        XCTAssertEqual(failure.message, diagnostic.message)
    }

    func testOneValueAndNoValues() throws {
        let one = TallyEvaluator.totals(of: [.money(7, currencyCode: "USD")], context: context)
        XCTAssertEqual(try one.sum.get(), .money(7, currencyCode: "USD"))
        XCTAssertEqual(try one.average.get(), .money(7, currencyCode: "USD"))
        guard case .failure(let failure) = TallyEvaluator.totals(of: [], context: context).sum else { return XCTFail("No values have no total") }
        XCTAssertEqual(failure.reason, .noValues)
    }

    func testAggregateLinesAreMarked() throws {
        let note = "10 #an\n20\ntotal\nsum\navg\n#an total\nx = #an total * 2\nchia đều #an #minh\n5 #minh\nline1 * 2\nprev"
        let marked = try TallyEvaluator(parser: TallyParser(locale: english)).evaluate(note, context: context).map(\.isAggregate)
        XCTAssertEqual(marked, [false, false, true, true, true, true, true, true, false, false, false])
    }

    private func evaluate(_ note: String) throws -> [LineResult] {
        try TallyEvaluator(parser: TallyParser(locale: english)).evaluate(note, context: context)
    }

    private func value(_ result: LineResult) -> Value? {
        if case .value(let value) = result.kind { value } else { nil }
    }
}
