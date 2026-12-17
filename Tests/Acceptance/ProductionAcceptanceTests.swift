import TallyEngine
import XCTest

final class ProductionAcceptanceTests: XCTestCase {
    func testMVPDocuments() {
        AcceptanceRunner.assertAll(evaluator: makeEvaluator(), context: makeContext())
    }

    func testThousandLineEvaluationPerformance() throws {
        try AcceptancePerformance.measure(in: self, evaluator: makeEvaluator(), context: makeContext())
    }

    private func makeEvaluator() -> TallyEvaluator {
        TallyEvaluator(parser: TallyParser())
    }

    private func makeContext() -> EvaluationContext {
        AcceptanceEnvironment.context(units: TallyUnits(), dates: CalendarDateEvaluator())
    }
}
