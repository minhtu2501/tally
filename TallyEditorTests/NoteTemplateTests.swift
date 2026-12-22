import AppKit
import TallyEngine
import XCTest

/// Every template, evaluated and formatted as the editor shows it: fixed clock and rates,
/// PNJ's recorded gold board, and again with no gold price stored.
@MainActor
final class NoteTemplateResultTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let english = Locale(identifier: "en_US")

    /// What each line shows in `vi_VN`, by line number. Every other line shows nothing.
    private static let expectedVietnamese: [String: [Int: String]] = [
        "trip-split": [
            3: "900.000", 4: "2.400.000", 5: "650.000", 6: "180.000", 7: "450.000", 8: "520.000",
            9: "5.100.000", 10: "1.700.000", 12: "1.080.000", 13: "2.920.000", 14: "1.100.000",
            17: "an→minh 620.000 · lan→minh 600.000",
        ],
        "monthly-budget": [
            2: "18.000.000", 3: "1.500.000", 4: "19.500.000", 7: "5.000.000", 8: "850.000", 9: "3.200.000",
            10: "600.000", 11: "250.000", 12: "1.200.000", 13: "11.100.000", 14: "11.100.000", 17: "8.400.000",
            18: "43,08%",
        ],
        "loan-comparison": [
            3: "1.200.000.000 ₫", 4: "9", 5: "20", 6: "8", 7: "20", 8: "10", 9: "15", 11: "10.796.711,47 ₫",
            12: "10.037.280,83 ₫", 13: "12.895.261,41 ₫", 14: "1.391.210.752,85 ₫", 15: "1.208.947.398,7 ₫",
            16: "1.121.147.054,25 ₫", 19: "182.263.354,15 ₫", 20: "270.063.698,6 ₫",
        ],
        "savings": [
            3: "200.000.000 ₫", 4: "6", 5: "3", 6: "238.203.200 ₫", 7: "38.203.200 ₫", 9: "238.810.459,31 ₫",
            12: "5.000.000 ₫", 13: "196.680.524,82 ₫", 14: "180.000.000 ₫", 17: "500.000.000 ₫",
            18: "434.883.724,82 ₫", 20: "-65.116.275,18 ₫",
        ],
        "gold": [
            3: "2", 4: "27.100.000 ₫", 5: "26.300.000 ₫", 6: "65.250.000 ₫", 9: "135.500.000 ₫", 10: "5.187,62 USD",
            13: "50.000.000 ₫", 14: "3,69 chỉ",
        ],
    ]

    /// The same lines with an English Number Format.
    private static let expectedEnglish: [String: [Int: String]] = [
        "trip-split": [
            3: "900,000", 4: "2,400,000", 5: "650,000", 6: "180,000", 7: "450,000", 8: "520,000",
            9: "5,100,000", 10: "1,700,000", 12: "1,080,000", 13: "2,920,000", 14: "1,100,000",
            17: "an→minh 620,000 · lan→minh 600,000",
        ],
        "monthly-budget": [
            2: "18,000,000", 3: "1,500,000", 4: "19,500,000", 7: "5,000,000", 8: "850,000", 9: "3,200,000",
            10: "600,000", 11: "250,000", 12: "1,200,000", 13: "11,100,000", 14: "11,100,000", 17: "8,400,000",
            18: "43.08%",
        ],
        "loan-comparison": [
            3: "1,200,000,000 ₫", 4: "9", 5: "20", 6: "8", 7: "20", 8: "10", 9: "15", 11: "10,796,711.47 ₫",
            12: "10,037,280.83 ₫", 13: "12,895,261.41 ₫", 14: "1,391,210,752.85 ₫", 15: "1,208,947,398.7 ₫",
            16: "1,121,147,054.25 ₫", 19: "182,263,354.15 ₫", 20: "270,063,698.6 ₫",
        ],
        "savings": [
            3: "200,000,000 ₫", 4: "6", 5: "3", 6: "238,203,200 ₫", 7: "38,203,200 ₫", 9: "238,810,459.31 ₫",
            12: "5,000,000 ₫", 13: "196,680,524.82 ₫", 14: "180,000,000 ₫", 17: "500,000,000 ₫",
            18: "434,883,724.82 ₫", 20: "-65,116,275.18 ₫",
        ],
        "gold": [
            3: "2", 4: "27,100,000 ₫", 5: "26,300,000 ₫", 6: "65,250,000 ₫", 9: "135,500,000 ₫", 10: "5,187.62 USD",
            13: "50,000,000 ₫", 14: "3.69 chỉ",
        ],
    ]

    /// One input changed; every line that depends on it follows.
    private struct Edit {
        let template: String, from: String, to: String
        let vietnamese: [Int: String], english: [Int: String]
    }

    private static let edits: [Edit] = [
        Edit(template: "trip-split", from: "Xe khách: 900K #an", to: "Xe khách: 1tr2 #an",
             vietnamese: [
                 3: "1.200.000", 4: "2.400.000", 5: "650.000", 6: "180.000", 7: "450.000", 8: "520.000",
                 9: "5.400.000", 10: "1.800.000", 12: "1.380.000", 13: "2.920.000", 14: "1.100.000",
                 17: "lan→minh 700.000 · an→minh 420.000",
             ],
             english: [
                 3: "1,200,000", 4: "2,400,000", 5: "650,000", 6: "180,000", 7: "450,000", 8: "520,000",
                 9: "5,400,000", 10: "1,800,000", 12: "1,380,000", 13: "2,920,000", 14: "1,100,000",
                 17: "lan→minh 700,000 · an→minh 420,000",
             ]),
        Edit(template: "monthly-budget", from: "Lương: 18tr", to: "Lương: 8tr",
             vietnamese: [
                 2: "8.000.000", 3: "1.500.000", 4: "9.500.000", 7: "5.000.000", 8: "850.000", 9: "3.200.000",
                 10: "600.000", 11: "250.000", 12: "1.200.000", 13: "11.100.000", 14: "11.100.000",
                 17: "-1.600.000", 18: "-16,84%",
             ],
             english: [
                 2: "8,000,000", 3: "1,500,000", 4: "9,500,000", 7: "5,000,000", 8: "850,000", 9: "3,200,000",
                 10: "600,000", 11: "250,000", 12: "1,200,000", 13: "11,100,000", 14: "11,100,000",
                 17: "-1,600,000", 18: "-16.84%",
             ]),
        Edit(template: "loan-comparison", from: "lãi_A = 9", to: "lãi_A = 7",
             vietnamese: [
                 3: "1.200.000.000 ₫", 4: "7", 5: "20", 6: "8", 7: "20", 8: "10", 9: "15", 11: "9.303.587,23 ₫",
                 12: "10.037.280,83 ₫", 13: "12.895.261,41 ₫", 14: "1.032.860.934,58 ₫", 15: "1.208.947.398,7 ₫",
                 16: "1.121.147.054,25 ₫", 19: "-176.086.464,12 ₫", 20: "-88.286.119,67 ₫",
             ],
             english: [
                 3: "1,200,000,000 ₫", 4: "7", 5: "20", 6: "8", 7: "20", 8: "10", 9: "15", 11: "9,303,587.23 ₫",
                 12: "10,037,280.83 ₫", 13: "12,895,261.41 ₫", 14: "1,032,860,934.58 ₫", 15: "1,208,947,398.7 ₫",
                 16: "1,121,147,054.25 ₫", 19: "-176,086,464.12 ₫", 20: "-88,286,119.67 ₫",
             ]),
        Edit(template: "loan-comparison", from: "tiền_vay = 1 tỷ 2 vnd", to: "tiền_vay = 1 tỷ vnd",
             vietnamese: [
                 3: "1.000.000.000 ₫", 4: "9", 5: "20", 6: "8", 7: "20", 8: "10", 9: "15", 11: "8.997.259,56 ₫",
                 12: "8.364.400,69 ₫", 13: "10.746.051,18 ₫", 14: "1.159.342.294,04 ₫", 15: "1.007.456.165,58 ₫",
                 16: "934.289.211,87 ₫", 19: "151.886.128,46 ₫", 20: "225.053.082,17 ₫",
             ],
             english: [
                 3: "1,000,000,000 ₫", 4: "9", 5: "20", 6: "8", 7: "20", 8: "10", 9: "15", 11: "8,997,259.56 ₫",
                 12: "8,364,400.69 ₫", 13: "10,746,051.18 ₫", 14: "1,159,342,294.04 ₫", 15: "1,007,456,165.58 ₫",
                 16: "934,289,211.87 ₫", 19: "151,886,128.46 ₫", 20: "225,053,082.17 ₫",
             ]),
        Edit(template: "savings", from: "gốc = 200tr vnd", to: "gốc = 250tr vnd",
             vietnamese: [
                 3: "250.000.000 ₫", 4: "6", 5: "3", 6: "297.754.000 ₫", 7: "47.754.000 ₫", 9: "298.513.074,13 ₫",
                 12: "5.000.000 ₫", 13: "196.680.524,82 ₫", 14: "180.000.000 ₫", 17: "500.000.000 ₫",
                 18: "494.434.524,82 ₫", 20: "-5.565.475,18 ₫",
             ],
             english: [
                 3: "250,000,000 ₫", 4: "6", 5: "3", 6: "297,754,000 ₫", 7: "47,754,000 ₫", 9: "298,513,074.13 ₫",
                 12: "5,000,000 ₫", 13: "196,680,524.82 ₫", 14: "180,000,000 ₫", 17: "500,000,000 ₫",
                 18: "494,434,524.82 ₫", 20: "-5,565,475.18 ₫",
             ]),
        Edit(template: "savings", from: "tiền_góp = 5tr vnd", to: "tiền_góp = 7tr vnd",
             vietnamese: [
                 3: "200.000.000 ₫", 4: "6", 5: "3", 6: "238.203.200 ₫", 7: "38.203.200 ₫", 9: "238.810.459,31 ₫",
                 12: "7.000.000 ₫", 13: "275.352.734,75 ₫", 14: "252.000.000 ₫", 17: "500.000.000 ₫",
                 18: "513.555.934,75 ₫", 20: "13.555.934,75 ₫",
             ],
             english: [
                 3: "200,000,000 ₫", 4: "6", 5: "3", 6: "238,203,200 ₫", 7: "38,203,200 ₫", 9: "238,810,459.31 ₫",
                 12: "7,000,000 ₫", 13: "275,352,734.75 ₫", 14: "252,000,000 ₫", 17: "500,000,000 ₫",
                 18: "513,555,934.75 ₫", 20: "13,555,934.75 ₫",
             ]),
        Edit(template: "savings", from: "số_năm = 3", to: "số_năm = 5",
             vietnamese: [
                 3: "200.000.000 ₫", 4: "6", 5: "5", 6: "267.645.115,52 ₫", 7: "67.645.115,52 ₫",
                 9: "268.783.275,87 ₫", 12: "5.000.000 ₫", 13: "348.850.152,55 ₫", 14: "300.000.000 ₫",
                 17: "500.000.000 ₫", 18: "616.495.268,07 ₫", 20: "116.495.268,07 ₫",
             ],
             english: [
                 3: "200,000,000 ₫", 4: "6", 5: "5", 6: "267,645,115.52 ₫", 7: "67,645,115.52 ₫",
                 9: "268,783,275.87 ₫", 12: "5,000,000 ₫", 13: "348,850,152.55 ₫", 14: "300,000,000 ₫",
                 17: "500,000,000 ₫", 18: "616,495,268.07 ₫", 20: "116,495,268.07 ₫",
             ]),
        Edit(template: "gold", from: "số_chỉ = 2", to: "số_chỉ = 3",
             vietnamese: [
                 3: "3", 4: "40.650.000 ₫", 5: "39.450.000 ₫", 6: "65.250.000 ₫", 9: "135.500.000 ₫", 10: "5.187,62 USD",
                 13: "50.000.000 ₫", 14: "3,69 chỉ",
             ],
             english: [
                 3: "3", 4: "40,650,000 ₫", 5: "39,450,000 ₫", 6: "65,250,000 ₫", 9: "135,500,000 ₫", 10: "5,187.62 USD",
                 13: "50,000,000 ₫", 14: "3.69 chỉ",
             ]),
        Edit(template: "gold", from: "1 lượng vàng", to: "2 lượng vàng",
             vietnamese: [
                 3: "2", 4: "27.100.000 ₫", 5: "26.300.000 ₫", 6: "65.250.000 ₫", 9: "271.000.000 ₫", 10: "10.375,24 USD",
                 13: "50.000.000 ₫", 14: "3,69 chỉ",
             ],
             english: [
                 3: "2", 4: "27,100,000 ₫", 5: "26,300,000 ₫", 6: "65,250,000 ₫", 9: "271,000,000 ₫", 10: "10,375.24 USD",
                 13: "50,000,000 ₫", 14: "3.69 chỉ",
             ]),
        Edit(template: "gold", from: "ngân_sách = 50tr vnd", to: "ngân_sách = 60tr vnd",
             vietnamese: [
                 3: "2", 4: "27.100.000 ₫", 5: "26.300.000 ₫", 6: "65.250.000 ₫", 9: "135.500.000 ₫", 10: "5.187,62 USD",
                 13: "60.000.000 ₫", 14: "4,43 chỉ",
             ],
             english: [
                 3: "2", 4: "27,100,000 ₫", 5: "26,300,000 ₫", 6: "65,250,000 ₫", 9: "135,500,000 ₫", 10: "5,187.62 USD",
                 13: "60,000,000 ₫", 14: "4.43 chỉ",
             ]),
    ]

    func testEveryTemplateLineShowsItsResultWithoutAnError() async throws {
        let gold = try await goldSnapshot()
        XCTAssertEqual(NoteTemplates.all.map(\.id), ["trip-split", "monthly-budget", "loan-comparison", "savings", "gold"])
        for template in NoteTemplates.all {
            let lines = template.text.components(separatedBy: "\n")
            XCTAssertTrue((8...20).contains(lines.count), "\(template.title) has \(lines.count) lines")
            for (locale, expected) in [(vietnamese, Self.expectedVietnamese), (english, Self.expectedEnglish)] {
                let results = try evaluate(template.text, locale: locale, gold: gold)
                assertNoErrors(results, in: template.title)
                XCTAssertEqual(shown(results, locale: locale), expected[template.id], "\(template.title) \(locale.identifier)")
            }
        }
    }

    func testChangingOneInputUpdatesEveryLineThatUsesIt() async throws {
        let gold = try await goldSnapshot()
        for edit in Self.edits {
            let template = try XCTUnwrap(NoteTemplates.all.first { $0.id == edit.template })
            XCTAssertEqual(template.text.components(separatedBy: edit.from).count, 2, "\(edit.from) appears once")
            let text = template.text.replacingOccurrences(of: edit.from, with: edit.to)
            for (locale, expected) in [(vietnamese, edit.vietnamese), (english, edit.english)] {
                let results = try evaluate(text, locale: locale, gold: gold)
                assertNoErrors(results, in: edit.to)
                XCTAssertEqual(shown(results, locale: locale), expected, "\(edit.to) \(locale.identifier)")
            }
        }
    }

    /// With Decimals 0 the amount of gold rounds, so the line says it is approximate.
    func testTheGoldBudgetLineIsLabelledApproximate() async throws {
        let gold = try await goldSnapshot()
        let results = try evaluate(NoteTemplates.gold.text, locale: vietnamese, gold: gold)
        let line = try XCTUnwrap(results.first { $0.line.text.contains("sang chỉ vàng") })
        XCTAssertTrue(line.line.text.hasPrefix("Mua được khoảng: ngân_sách"))
        XCTAssertEqual(shown(results, locale: vietnamese, precision: 0)[line.line.number + 1], "4 chỉ")
    }

    /// Offline with nothing cached, the gold lines are blank and say why on hover, the budget
    /// line still shows, and no other template changes. Label lines (`Mua:`, `Bán lại:`,
    /// `Mua được khoảng:`) are plain text without a price, but still explain it; the USD line
    /// points at the lượng line it converts.
    func testWithoutGoldPricesTheGoldLinesAreBlankAndSayWhy() throws {
        for template in NoteTemplates.all where template.id != "gold" {
            let results = try evaluate(template.text, locale: vietnamese, gold: GoldSnapshot())
            assertNoErrors(results, in: template.title)
            XCTAssertEqual(shown(results, locale: vietnamese), Self.expectedVietnamese[template.id], template.title)
        }
        let results = try evaluate(NoteTemplates.gold.text, locale: vietnamese, gold: GoldSnapshot())
        XCTAssertEqual(shown(results, locale: vietnamese), [3: "2", 13: "50.000.000 ₫"])
        let bars = "No price for SJC gold bars yet.", rings = "No price for 9999 gold rings yet."
        XCTAssertEqual(explained(results, locale: vietnamese), [4: bars, 5: bars, 6: rings, 9: bars, 10: "Line 9 has no result.", 14: bars])
        let errors = results.compactMap { result -> Int? in
            if case .error(let diagnostic) = result.kind {
                XCTAssertTrue(diagnostic.message.hasPrefix("No price for"), diagnostic.message)
                return result.line.number + 1
            }
            return nil
        }
        // The label lines are text rather than errors; the two unlabelled gold lines are the missing price.
        XCTAssertEqual(errors, [6, 9])
    }

    func testTheCursorGoesToTheEndOfTheFirstAmountLine() {
        let lines = [
            "trip-split": "Xe khách: 900K #an", "monthly-budget": "Lương: 18tr",
            "loan-comparison": "tiền_vay = 1 tỷ 2 vnd", "savings": "gốc = 200tr vnd", "gold": "số_chỉ = 2",
        ]
        for template in NoteTemplates.all {
            let text = template.text as NSString
            let line = try! XCTUnwrap(lines[template.id])
            XCTAssertEqual(template.cursorOffset, NSMaxRange(text.range(of: line)), template.title)
        }
    }

    // MARK: - Helpers

    private func assertNoErrors(_ results: [LineResult], in name: String, file: StaticString = #filePath, line: UInt = #line) {
        for result in results {
            if case .error(let diagnostic) = result.kind {
                XCTFail("\(name) line \(result.line.number + 1): \(diagnostic.message)", file: file, line: line)
            }
        }
    }

    private func presentation(_ results: [LineResult], locale: Locale, precision: Int = 6) -> EditorPresentation {
        try! EditorPresentation(results: results, formatter: TallyFormatter(precision: precision), locale: locale)
    }

    private func lineNumber(at offset: Int, in results: [LineResult]) -> Int? {
        results.first { $0.line.utf16Offset == offset }.map { $0.line.number + 1 }
    }

    /// Line number → the text the results column shows.
    private func shown(_ results: [LineResult], locale: Locale, precision: Int = 6) -> [Int: String] {
        var lines: [Int: String] = [:]
        for shown in presentation(results, locale: locale, precision: precision).results {
            if let number = lineNumber(at: shown.lineOffset, in: results) { lines[number] = shown.text }
        }
        return lines
    }

    /// Line number → why a line without a result shows nothing, from its hover.
    private func explained(_ results: [LineResult], locale: Locale) -> [Int: String] {
        var lines: [Int: String] = [:]
        for explanation in presentation(results, locale: locale).explanations {
            if let number = lineNumber(at: explanation.lineOffset, in: results) { lines[number] = explanation.text }
        }
        return lines
    }

    private func evaluate(_ text: String, locale: Locale, gold: GoldSnapshot) throws -> [LineResult] {
        let context = EvaluationContext(
            units: TallyUnits(), exchangeRates: FixedRates(), dates: CalendarDateEvaluator(),
            clock: FixedClock(), timeZones: SystemTimeZoneProvider(), gold: gold
        )
        return try TallyEvaluator(parser: TallyParser(locale: locale)).evaluate(text, context: context)
    }

    /// PNJ's board of 21/12/2026 14:54: SJC bars 135.500.000 ₫ / 131.500.000 ₫, rings 130.500.000 ₫ / 126.000.000 ₫ per lượng.
    private func goldSnapshot() async throws -> GoldSnapshot {
        let board = """
            {"data":[{"masp":"SJC","tensp":"Vàng miếng SJC 999.9","giaban":13550,"giamua":13150},\
            {"masp":"N24K","tensp":"Nhẫn Trơn PNJ 999.9","giaban":13050,"giamua":12600}],\
            "updateDate":"21/12/2026 14:54:12"}
            """
        let source = PNJGold(transport: { request in
            (Data(board.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        })
        let folder = FileManager.default.temporaryDirectory.appending(path: "TallyTemplateTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let service = GoldPriceService(cacheURL: folder.appending(path: "gold-prices.json"), now: { FixedClock.date }, sources: [source])
        try await service.refresh(for: [.sjcBar, .ring], isActive: true)
        return await service.snapshot()
    }
}

/// 2026-12-21 15:00 in Vietnam, a few minutes after the recorded gold board.
private struct FixedClock: EvaluationClock {
    static let date = Date(timeIntervalSince1970: 1_797_840_000)
    let now = FixedClock.date
}

/// USD at 26.119,89 ₫.
private struct FixedRates: ExchangeRateProviding {
    func rate(from source: String, to destination: String) -> ExchangeRate? {
        let usd = Decimal(string: "26119.89")!
        switch (source, destination) {
        case ("USD", "VND"): return ExchangeRate(multiplier: usd, asOf: FixedClock.date, source: .cache)
        case ("VND", "USD"): return ExchangeRate(multiplier: 1 / usd, asOf: FixedClock.date, source: .cache)
        default: return nil
        }
    }
}
