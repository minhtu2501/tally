import Foundation
import TallyEngine
import XCTest

enum AcceptancePerformance {
    static let workload: AcceptanceFixture = {
        var lines: [String] = []
        var expected: [ExpectedLine] = []
        for seed in 1...100 {
            lines += [
                "// Section \(seed)", "seed = \(seed)", "seed * 2", "prev + seed",
                "50% of 2", "1 / 0", "-1", "sum", "total", "",
            ]
            expected += [
                .comment, .number(Decimal(seed)), .number(Decimal(2 * seed)), .number(Decimal(3 * seed)),
                .number(1), .diagnostic, .number(-1), .number(Decimal(6 * seed)), .number(Decimal(6 * seed)),
                .blank,
            ]
        }
        return AcceptanceFixture("performance-1000-lines", lines.joined(separator: "\n"), expected)
    }()

    /// Call from a dedicated XCTest method to record wall-clock samples for a full evaluation pass.
    /// Fixture construction and result validation stay outside the timed region.
    static func measure(
        in testCase: XCTestCase,
        evaluator: any Evaluator,
        context: EvaluationContext,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let workload = Self.workload
        let initial = try evaluator.evaluate(workload.document, context: context)
        let failures = AcceptanceRunner.failures(in: workload, actual: initial, context: context)
        guard failures.isEmpty else {
            return XCTFail(failures.joined(separator: "\n"), file: file, line: line)
        }

        let options = XCTMeasureOptions()
        options.invocationOptions = [.manuallyStart, .manuallyStop]
        testCase.measure(metrics: [XCTClockMetric()], options: options) {
            testCase.startMeasuring()
            let result = Result { try evaluator.evaluate(workload.document, context: context) }
            testCase.stopMeasuring()

            switch result {
            case .success(let actual):
                let failures = AcceptanceRunner.failures(in: workload, actual: actual, context: context)
                if !failures.isEmpty {
                    XCTFail(failures.joined(separator: "\n"), file: file, line: line)
                }
            case .failure(let error):
                XCTFail("\(workload.id): evaluation threw \(error)", file: file, line: line)
            }
        }
    }
}
