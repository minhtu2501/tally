import Foundation
import TallyEngine
import XCTest

/// Prints the sample's table with the production parser and formatter for the Vietnamese region.
/// Run with TALLY_PRINT_VI_REPORT=1.
final class VietnameseNotesReportTests: XCTestCase {
    func testPrintSampleTable() throws {
        guard ProcessInfo.processInfo.environment["TALLY_PRINT_VI_REPORT"] == "1" else {
            throw XCTSkip("Set TALLY_PRINT_VI_REPORT=1 to print the sample table.")
        }
        let locale = Locale(identifier: "vi_VN")
        let evaluator = TallyEvaluator(parser: TallyParser(locale: locale))
        let results = try evaluator.evaluate(VietnameseNotesSample.document, context: VietnameseNotesEnvironment.context)
        let formatter = TallyFormatter(precision: 6)
        print("VI-REPORT-BEGIN\n" + VietnameseNotesSample.markdownTable(results: results, formatter: formatter, locale: locale) + "\nVI-REPORT-END")
    }
}
