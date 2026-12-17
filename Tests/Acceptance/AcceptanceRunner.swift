import Foundation
import TallyEngine
import XCTest

enum AcceptanceRunner {
    /// Call from a discovered XCTest once the production evaluator is available.
    /// Reuse the evaluator across documents so leaking variable or previous-value state is visible.
    static func assertAll(
        evaluator: any Evaluator,
        context: EvaluationContext,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for fixture in AcceptanceFixtures.all {
            do {
                let actual = try evaluator.evaluate(fixture.document, context: context)
                for failure in failures(in: fixture, actual: actual, context: context) {
                    XCTFail(failure, file: file, line: line)
                }
            } catch {
                XCTFail("\(fixture.id): evaluation threw \(error)", file: file, line: line)
            }
        }
    }

    static func failures(
        in fixture: AcceptanceFixture,
        actual: [LineResult],
        context: EvaluationContext
    ) -> [String] {
        let lines = SourceLine.split(fixture.document)
        guard fixture.expected.count == lines.count else {
            return ["\(fixture.id): fixture has \(fixture.expected.count) expectations for \(lines.count) input lines"]
        }
        guard actual.count == lines.count else {
            return ["\(fixture.id): expected \(lines.count) line results, received \(actual.count)"]
        }

        var failures: [String] = []
        for (source, result) in zip(lines, actual) {
            let label = "\(fixture.id), line \(source.number + 1) (\(String(reflecting: source.text)))"
            if result.line != source {
                failures.append("\(label): expected source \(source), received \(result.line)")
            }

            let expected = fixture.expected[source.number]
            if !matches(result.kind, expected: expected, units: context.units) {
                failures.append("\(label): expected \(expected), received \(result.kind)")
            }
        }
        return failures
    }

    private static func matches(
        _ actual: LineResult.Kind,
        expected: ExpectedLine,
        units: any UnitProviding
    ) -> Bool {
        switch (expected, actual) {
        case (.blank, .blank), (.comment, .comment), (.header, .header), (.diagnostic, .error):
            return true
        case let (.diagnosticAt(range), .error(diagnostic)):
            return diagnostic.range == range
        case let (.number(expected), .value(.number(actual))),
             let (.percentage(expected), .value(.percentage(actual))):
            return expected == actual
        case let (.quantity(amount, destination, dimension, accuracy), .value(.quantity(actual, unit))):
            return unit == units.unit(for: destination) && unit.dimension == dimension
                && !actual.isNaN && abs(actual - amount) <= accuracy
        case let (.money(amount, currency), .value(.money(actual, code))):
            return amount == actual && currency == code
        case let (.date(unixSeconds, zone), .value(.date(actual))):
            return actual.instant == Date(timeIntervalSince1970: TimeInterval(unixSeconds))
                && actual.timeZone.identifier == zone
        default:
            return false
        }
    }
}
