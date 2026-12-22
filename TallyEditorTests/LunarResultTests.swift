import AppKit
import TallyEngine
import XCTest

/// Lunar phrases in the results column, its hover, copy and export.
@MainActor
final class LunarResultTests: XCTestCase {
    private let english = Locale(identifier: "en_US")
    private static let vietnam = TimeZone(identifier: "Asia/Ho_Chi_Minh")!

    /// 10:00 on 21/12/2026 in Vietnam, 47 days before Tết.
    private static let now: Date = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = vietnam
        return calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 10))!
    }()

    private struct Clock: EvaluationClock {
        let now: Date
    }

    private func services() -> TallyEditor.Services {
        TallyEditor.Services(
            evaluator: TallyEvaluator(parser: TallyParser(locale: english)),
            context: EvaluationContext(units: TallyUnits(), exchangeRates: NoRates(), dates: CalendarDateEvaluator(),
                                       clock: Clock(now: Self.now), timeZones: SystemTimeZoneProvider(defaultTimeZone: Self.vietnam)),
            formatter: TallyFormatter(precision: 6)
        )
    }

    private let note = "2026-12-21 âm lịch\nTết 2027 sang dương\nprev + 1 day\ncòn bao nhiêu ngày đến Tết 2027\ncòn bao nhiêu ngày đến 1/1/2100"

    func testResultsColumnShowsTheLunarDateAndTheHoverTheSolarOne() throws {
        let services = services()
        let results = try services.evaluator.evaluate(note, context: services.context)
        let shown = try EditorPresentation(results: results, formatter: services.formatter, locale: english).results
        XCTAssertEqual(shown.prefix(3).map(\.text), ["13/11 năm Bính Ngọ", "Thứ Bảy, 6/2/2027",
                                           services.formatter.format(results[2].value!, locale: english)])
        XCTAssertEqual(shown[0].detail, "Dương lịch: Thứ Hai, 21/12/2026")
        XCTAssertEqual(shown[1].detail, "Âm lịch: 1/1 năm Đinh Mùi")
        XCTAssertNil(shown[2].detail)
        // A day count shows days, and adds its days to the sum of a selection.
        XCTAssertEqual(shown[3].text, "47 ngày")
        XCTAssertEqual(shown[3].detail, "47 ngày đến Thứ Bảy, 6/2/2027\nÂm lịch: 1/1 năm Đinh Mùi")
        guard case .quantity(let days, let unit) = shown[3].value else { return XCTFail("\(String(describing: shown[3].value))") }
        XCTAssertEqual(days, 47)
        XCTAssertEqual(unit.symbol, "d")
        // Grouped as the note's numbers are, on hover too.
        XCTAssertEqual(shown[4].text, "26,674 ngày")
        XCTAssertEqual(shown[4].detail, "26,674 ngày đến Thứ Sáu, 1/1/2100\nÂm lịch: 21/11 năm Kỷ Mùi")
        // A date adds nothing to the sum of a selection.
        XCTAssertNil(shown[0].value)
    }

    func testExportsShowWhatTheResultsColumnShows() throws {
        let snapshot = NoteExportSnapshot(noteID: UUID(), title: "Âm lịch", text: note, locale: english)
        let rendered = try NoteExporter.export(snapshot: snapshot, services: services(), format: .plainText)
        XCTAssertTrue(rendered.hasPrefix("2026-12-21 âm lịch  →  13/11 năm Bính Ngọ\nTết 2027 sang dương  →  Thứ Bảy, 6/2/2027\n"), rendered)
        XCTAssertTrue(rendered.contains("còn bao nhiêu ngày đến Tết 2027  →  47 ngày\n"), rendered)
        let markdown = try NoteExporter.export(snapshot: snapshot, services: services(), format: .markdown)
        XCTAssertTrue(markdown.contains("Thứ Bảy, 6/2/2027"), markdown)
    }
}

private extension LineResult {
    var value: Value? {
        if case .value(let value) = kind { return value }
        return nil
    }
}

private struct NoRates: ExchangeRateProviding {
    func rate(from source: String, to destination: String) -> ExchangeRate? { nil }
}
