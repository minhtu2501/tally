import TallyEngine
import XCTest

final class AcceptanceFixtureTests: XCTestCase {
    func testAcceptanceCasesHaveUniqueInputsAndStableNames() {
        let fixtures = AcceptanceFixtures.all
        XCTAssertGreaterThanOrEqual(fixtures.count, 150)
        XCTAssertEqual(Set(fixtures.map(\.id)).count, fixtures.count)
        XCTAssertEqual(Set(fixtures.map(\.document)).count, fixtures.count)

        for fixture in fixtures {
            XCTAssertFalse(fixture.id.isEmpty)
            XCTAssertEqual(
                fixture.expected.count, SourceLine.split(fixture.document).count,
                fixture.id
            )
        }
    }

    func testPerformanceWorkloadHasOneThousandLinesAndChangesAcrossSections() {
        let workload = AcceptancePerformance.workload
        let lines = SourceLine.split(workload.document)
        XCTAssertEqual(lines.count, 1_000)
        XCTAssertEqual(workload.expected.count, 1_000)
        XCTAssertEqual(lines.first?.text, "// Section 1")
        XCTAssertEqual(lines.last?.text, "")
        XCTAssertEqual(workload.expected[7], .number(6))
        XCTAssertEqual(workload.expected[997], .number(600))
    }
}
