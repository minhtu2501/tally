import AppKit
import TallyEngine
import UniformTypeIdentifiers
import XCTest

@MainActor
final class NoteExportTests: XCTestCase {
    private func makeSnapshot(
        currencies: [String: Double] = ["usd": 1, "eur": 0.92, "vnd": 25_000],
        coins: [String: CoinPrice] = [:]
    ) async throws -> ExchangeRateSnapshot {
        let cacheURL = FileManager.default.temporaryDirectory
            .appending(path: "NoteExportTests-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: cacheURL) }
        let payload: [String: Any] = ["date": "2026-12-19", "usd": currencies]
        let data = try JSONSerialization.data(withJSONObject: payload)
        try data.write(to: cacheURL)
        let service = CurrencyRateService(
            cacheURL: cacheURL,
            transport: { _ in throw URLError(.notConnectedToInternet) }
        )
        let table = await service.snapshot()
        return coins.isEmpty ? table : table.with(coinPrices: coins)
    }

    private func makeServices(
        snapshot: ExchangeRateSnapshot,
        stocks: StockSnapshot = StockSnapshot(),
        precision: Int = 6,
        numberLocale: Locale? = Locale(identifier: "en_US")
    ) -> TallyEditor.Services {
        TallyServices.make(snapshot: snapshot, stocks: stocks, precision: precision, numberLocale: numberLocale)
    }

    // MARK: - Plain Text Format

    func testPlainTextExportMatchesResultsColumnAndPreservesNonCalculatingLines() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "en_US")
        let services = makeServices(snapshot: snapshot, precision: 6, numberLocale: locale)

        let text = """
        # Dinner
        meal = 80
        20% of meal  // tip
        total
        prev / 4

        Ăn tối 300K #an
        Cafe: 80K #an
        #an total
        // paid by Minh
        100 USD to VND
        3 GB to MB
        line2 + 10
        """

        let exportSnapshot = NoteExportSnapshot(noteID: UUID(), title: "Weekend Trip", text: text, locale: locale)
        let rendered = try NoteExporter.export(snapshot: exportSnapshot, services: services, format: .plainText)

        let expectedLines = [
            "# Dinner",
            "meal = 80  →  80",
            "20% of meal  // tip  →  16",
            "total  →  96",
            "prev / 4  →  24",
            "",
            "Ăn tối 300K #an  →  300,000",
            "Cafe: 80K #an  →  80,000",
            "#an total  →  380,000",
            "// paid by Minh",
            "100 USD to VND  →  2,500,000 ₫",
            "3 GB to MB  →  3,000 MB",
            "line2 + 10  →  90",
        ]
        XCTAssertEqual(rendered, expectedLines.joined(separator: "\n"))
        // Gutter line numbers must not be prepended.
        XCTAssertFalse(rendered.hasPrefix("1 "))
        XCTAssertFalse(rendered.contains("\n2 meal = 80"))
    }

    func testPlainTextExportEmptyNoteProducesEmptyString() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "en_US")
        let services = makeServices(snapshot: snapshot, numberLocale: locale)

        let exportSnapshot = NoteExportSnapshot(noteID: UUID(), title: "Empty", text: "", locale: locale)
        let rendered = try NoteExporter.export(snapshot: exportSnapshot, services: services, format: .plainText)
        XCTAssertEqual(rendered, "")
    }

    func testExportMatchesLogicalLinesAcrossAlternateLineSeparators() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "en_US")
        let services = makeServices(snapshot: snapshot, numberLocale: locale)

        // CRLF, CR, Unicode line separator (U+2028), paragraph separator (U+2029), blank lines, and lineN references.
        let text = "a = 10\r\n\rb = line1 + 5\u{2028}// note\u{2029}line3 * 2"
        let exportSnapshot = NoteExportSnapshot(noteID: UUID(), title: "Separators", text: text, locale: locale)

        let plain = try NoteExporter.export(snapshot: exportSnapshot, services: services, format: .plainText)
        XCTAssertEqual(
            plain,
            [
                "a = 10  →  10",
                "",
                "b = line1 + 5  →  15",
                "// note",
                "line3 * 2  →  30",
            ].joined(separator: "\n")
        )

        let markdown = try NoteExporter.export(snapshot: exportSnapshot, services: services, format: .markdown)
        // Must have no raw CR or U+2028/U+2029 breaking table rows.
        XCTAssertFalse(markdown.contains("\r"))
        XCTAssertFalse(markdown.contains("\u{2028}"))
        XCTAssertFalse(markdown.contains("\u{2029}"))
        XCTAssertEqual(
            markdown,
            [
                "# Separators",
                "",
                "| Line | Result |",
                "| --- | ---: |",
                "| `a = 10` | 10 |",
                "| | |",
                "| `b = line1 + 5` | 15 |",
                "| `// note` | |",
                "| `line3 * 2` | 30 |",
            ].joined(separator: "\n")
        )
    }

    // MARK: - Markdown Format & Validity

    func testMarkdownExportEscapesPunctuationEmojiBackticksAndMultilineContent() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "en_US")
        let services = makeServices(snapshot: snapshot, numberLocale: locale)

        let text = [
            "# Budget *2026* 🍜",
            "2 * 3 + 4 * 5",
            "sub_total = 100",
            "// use `VND` | check ```fence``` & 👩‍👩‍👧",
            "`leading` and trailing`",
            "  spaced  ",
            "| pipe only |",
            "a \\| b",
            "<div>not html</div>",
            "",
            "sub_total * 2",
        ].joined(separator: "\n")

        let exportSnapshot = NoteExportSnapshot(
            noteID: UUID(),
            title: "Q1 *Plan* | `v2`\n🍜",
            text: text,
            locale: locale
        )

        let markdown = try NoteExporter.export(snapshot: exportSnapshot, services: services, format: .markdown)
        let lines = markdown.components(separatedBy: "\n")

        // Title stays single-line heading with punctuation escaped and emoji preserved.
        XCTAssertEqual(lines[0], #"# Q1 \*Plan\* \| \`v2\` 🍜"#)
        XCTAssertEqual(lines[1], "")
        XCTAssertEqual(lines[2], "| Line | Result |")
        XCTAssertEqual(lines[3], "| --- | ---: |")

        // Every logical line produces one valid two-column GFM table row.
        let bodyRows = Array(lines.dropFirst(4))
        XCTAssertEqual(bodyRows.count, 11)
        for row in bodyRows {
            XCTAssertTrue(row.hasPrefix("| "), "Row must start with pipe: \(row)")
            XCTAssertTrue(row.hasSuffix(" |"), "Row must end with pipe: \(row)")
            XCTAssertEqual(countUnescapedPipes(in: row), 3, "Every row must have exactly 2 columns (3 unescaped pipes): \(row)")
        }

        // Check specific escaping details.
        XCTAssertEqual(bodyRows[0], "| `# Budget *2026* 🍜` | |")
        XCTAssertEqual(bodyRows[1], "| `2 * 3 + 4 * 5` | 26 |")
        XCTAssertEqual(bodyRows[2], "| `sub_total = 100` | 100 |")
        // Contains ``` (3 backticks) and | -> uses 4-backtick code span and escaped pipe.
        XCTAssertEqual(bodyRows[3], #"| ````// use `VND` \| check ```fence``` & 👩‍👩‍👧```` | |"#)
        // Starts and ends with backtick -> double-backtick fence padded with single spaces.
        XCTAssertEqual(bodyRows[4], "| `` `leading` and trailing` `` | |")
        // Starts and ends with spaces (and non-space inside) -> padded with one extra space each side per CommonMark §6.1.
        XCTAssertEqual(bodyRows[5], "| `   spaced   ` | |")
        // Pipes escaped inside code span.
        XCTAssertEqual(bodyRows[6], #"| `\| pipe only \|` | |"#)
        // Backslash before pipe uses escaped text so the pipe stays escaped (odd backslash run) in GFM.
        XCTAssertEqual(bodyRows[7], #"| a \\\| b | |"#)
        // Raw HTML tags stay inside inline code span.
        XCTAssertEqual(bodyRows[8], "| `<div>not html</div>` | |")
        // Blank line stays empty table row.
        XCTAssertEqual(bodyRows[9], "| | |")
        XCTAssertEqual(bodyRows[10], "| `sub_total * 2` | 200 |")
    }

    func testMarkdownExportEmptyNoteProducesCleanHeadingWithoutEmptyTable() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "en_US")
        let services = makeServices(snapshot: snapshot, numberLocale: locale)

        let exportSnapshot = NoteExportSnapshot(noteID: UUID(), title: "Untitled", text: "", locale: locale)
        let markdown = try NoteExporter.export(snapshot: exportSnapshot, services: services, format: .markdown)
        XCTAssertEqual(markdown, "# Untitled")

        // Trailing `#` in a title is escaped so CommonMark ATX heading parsing does not strip it.
        let hashTitle = NoteExportSnapshot(noteID: UUID(), title: "Budget #", text: "", locale: locale)
        let hashMarkdown = try NoteExporter.export(snapshot: hashTitle, services: services, format: .markdown)
        XCTAssertEqual(hashMarkdown, "# Budget \\#")
    }

    // MARK: - Fidelity with EditorPresentation (Precision, Locale, Coins, Units, Totals, Tags, lineN)

    func testExportResultsMatchEditorPresentationAcrossLocalesPrecisionAndMarketValues() async throws {
        let pepePrice = CoinPrice(usd: Decimal(string: "0.00000374")!, asOf: Date(timeIntervalSince1970: 1_797_567_038))
        let btcPrice = CoinPrice(usd: 95_000, asOf: Date(timeIntervalSince1970: 1_797_567_038))
        let snapshot = try await makeSnapshot(coins: ["PEPE": pepePrice, "BTC": btcPrice])

        // German locale (comma decimal, dot grouping) + precision 2
        let german = Locale(identifier: "de_DE")
        let servicesDE = makeServices(snapshot: snapshot, precision: 2, numberLocale: german)
        let noteDE = """
        1.234,56 + 0,44
        0,5 BTC to VND
        PEPE to USD
        10 / 3
        0 °C to K
        """
        let evalDE = try servicesDE.evaluator.evaluate(noteDE, context: servicesDE.context)
        let expectedDE = try EditorPresentation(results: evalDE, formatter: servicesDE.formatter, locale: german)
        let docDE = try NoteExporter.evaluate(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "DE", text: noteDE, locale: german),
            services: servicesDE
        )
        XCTAssertEqual(docDE.lines.compactMap(\.result), expectedDE.results.map(\.text))
        XCTAssertEqual(docDE.lines[0].result, "1.235")
        XCTAssertEqual(docDE.lines[3].result, "3,33")

        // Precision 0 rounds differently from precision 4
        let english = Locale(identifier: "en_US")
        let servicesP0 = makeServices(snapshot: snapshot, precision: 0, numberLocale: english)
        let servicesP4 = makeServices(snapshot: snapshot, precision: 4, numberLocale: english)
        let smallNote = "1 / 3\n0.001234"
        let docP0 = try NoteExporter.evaluate(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "P0", text: smallNote, locale: english),
            services: servicesP0
        )
        let docP4 = try NoteExporter.evaluate(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "P4", text: smallNote, locale: english),
            services: servicesP4
        )
        let presP0 = try EditorPresentation(
            results: try servicesP0.evaluator.evaluate(smallNote, context: servicesP0.context),
            formatter: servicesP0.formatter,
            locale: english
        )
        let presP4 = try EditorPresentation(
            results: try servicesP4.evaluator.evaluate(smallNote, context: servicesP4.context),
            formatter: servicesP4.formatter,
            locale: english
        )
        XCTAssertEqual(docP0.lines.compactMap(\.result), presP0.results.map(\.text))
        XCTAssertEqual(docP4.lines.compactMap(\.result), presP4.results.map(\.text))
        XCTAssertNotEqual(docP0.lines[0].result, docP4.lines[0].result)
    }

    // MARK: - Error / Stale / Mismatched Result Safety

    func testLineLevelErrorsAndMissingDataLeaveResultBlankWithoutStaleValues() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "en_US")
        let services = makeServices(snapshot: snapshot, numberLocale: locale)

        let text = """
        10 / 0
        unknown_var + 1
        line0 + 5
        100 $FPT
        10 + 5
        """
        let doc = try NoteExporter.evaluate(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "Errors", text: text, locale: locale),
            services: services
        )
        XCTAssertEqual(doc.lines.map(\.result), [nil, nil, nil, nil, "15"])
    }

    func testEvaluatorThrowingErrorFailsExportSafely() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "en_US")
        let base = makeServices(snapshot: snapshot, numberLocale: locale)
        let failingServices = TallyEditor.Services(
            evaluator: FailingEvaluator(),
            context: base.context,
            formatter: base.formatter
        )

        XCTAssertThrowsError(
            try NoteExporter.export(
                snapshot: NoteExportSnapshot(noteID: UUID(), title: "Fail", text: "1 + 1", locale: locale),
                services: failingServices,
                format: .plainText
            )
        ) { error in
            XCTAssertEqual(error as? NoteExportError, .evaluationFailed("Simulated evaluator failure"))
        }
    }

    func testStaleOrMismatchedEvaluatorLineResultsAreRejectedRatherThanAttached() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "en_US")
        let base = makeServices(snapshot: snapshot, numberLocale: locale)
        // Returns a result whose source text doesn't match the snapshot ("10 + 20" vs "10 + 99").
        let staleServices = TallyEditor.Services(
            evaluator: StaleEvaluator(staleText: "10 + 20", staleValue: 30),
            context: base.context,
            formatter: base.formatter
        )

        XCTAssertThrowsError(
            try NoteExporter.export(
                snapshot: NoteExportSnapshot(noteID: UUID(), title: "Stale", text: "10 + 99", locale: locale),
                services: staleServices,
                format: .plainText
            )
        ) { error in
            XCTAssertEqual(error as? NoteExportError, .inconsistentEvaluation)
        }
    }

    // MARK: - Safe Suggested Filenames & NSSavePanel Configuration

    func testSuggestedFileNameSanitizesUnsafeCharactersAndAvoidsDuplicateExtensions() {
        XCTAssertEqual(
            NoteExportFileNaming.suggestedFileName(for: "Weekend Trip", format: .plainText),
            "Weekend Trip.txt"
        )
        XCTAssertEqual(
            NoteExportFileNaming.suggestedFileName(for: "Đà Lạt 🍜", format: .markdown),
            "Đà Lạt 🍜.md"
        )
        XCTAssertEqual(
            NoteExportFileNaming.suggestedFileName(for: "Q1/Q2: Budget\nPlan", format: .plainText),
            "Q1-Q2- Budget Plan.txt"
        )
        XCTAssertEqual(
            NoteExportFileNaming.suggestedFileName(for: "...hidden", format: .markdown),
            "hidden.md"
        )
        XCTAssertEqual(
            NoteExportFileNaming.suggestedFileName(for: "   ", format: .plainText),
            "Untitled.txt"
        )
        XCTAssertEqual(
            NoteExportFileNaming.suggestedFileName(for: "..", format: .markdown),
            "Untitled.md"
        )
        XCTAssertEqual(
            NoteExportFileNaming.suggestedFileName(for: "Budget.md", format: .markdown),
            "Budget.md"
        )
        XCTAssertEqual(
            NoteExportFileNaming.suggestedFileName(for: "Budget.TXT", format: .plainText),
            "Budget.txt"
        )

        // Very long multi-byte emoji title stays well under macOS 255-byte limit without splitting graphemes.
        let longTitle = String(repeating: "👩‍👩‍👧", count: 60)
        let longName = NoteExportFileNaming.suggestedFileName(for: longTitle, format: .markdown)
        XCTAssertTrue(longName.hasSuffix(".md"))
        XCTAssertLessThanOrEqual(longName.utf8.count, 200)
        XCTAssertGreaterThan(longName.utf8.count, 3)
    }

    func testConfigureSavePanelSetsExtensionContentTypeAndSafeSuggestedName() {
        let txtPanel = NSSavePanel()
        NoteExportFileNaming.configureSavePanel(txtPanel, title: "Q1/Budget", format: .plainText)
        XCTAssertEqual(txtPanel.nameFieldStringValue, "Q1-Budget.txt")
        XCTAssertEqual(txtPanel.allowedContentTypes, [.plainText])
        XCTAssertFalse(txtPanel.allowsOtherFileTypes)
        XCTAssertTrue(txtPanel.canCreateDirectories)
        XCTAssertEqual(txtPanel.prompt, "Export")

        let mdPanel = NSSavePanel()
        NoteExportFileNaming.configureSavePanel(mdPanel, title: "Trip Notes", format: .markdown)
        XCTAssertEqual(mdPanel.nameFieldStringValue, "Trip Notes.md")
        XCTAssertEqual(mdPanel.allowedContentTypes, [NoteExportFormat.markdown.contentType])
        XCTAssertFalse(mdPanel.allowsOtherFileTypes)
        XCTAssertTrue(mdPanel.canCreateDirectories)
        XCTAssertEqual(mdPanel.prompt, "Export")
    }

    // MARK: - Large Notepad Performance Measurement

    func testLargeNotepadExportPerformanceAndCompleteness() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "en_US")
        let services = makeServices(snapshot: snapshot, numberLocale: locale)

        var lines: [String] = ["# Annual Budget 2026"]
        for i in 1...1_000 {
            switch i % 10 {
            case 0:
                lines.append("")
            case 1:
                lines.append("// Section \(i / 10 + 1) — notes & `details` | check")
            case 2:
                lines.append("item_\(i) = \(i * 12) USD #team")
            case 3:
                lines.append("item_\(i - 1) to VND")
            case 4:
                lines.append("20% of \(i * 10)")
            case 5:
                lines.append("line\(lines.count) + 5")
            case 6:
                lines.append("\(i) km to m")
            case 7:
                lines.append("total")
            case 8:
                lines.append("#team total")
            default:
                lines.append("Plain note line \(i) with emoji 🍜 and Vietnamese Đà Lạt")
            }
        }
        let document = lines.joined(separator: "\n")
        let exportSnapshot = NoteExportSnapshot(noteID: UUID(), title: "Large Annual Budget", text: document, locale: locale)

        let plainStart = ContinuousClock.now
        let plain = try NoteExporter.export(snapshot: exportSnapshot, services: services, format: .plainText)
        let plainElapsed = plainStart.duration(to: .now)

        let mdStart = ContinuousClock.now
        let markdown = try NoteExporter.export(snapshot: exportSnapshot, services: services, format: .markdown)
        let mdElapsed = mdStart.duration(to: .now)

        XCTAssertEqual(plain.components(separatedBy: "\n").count, lines.count)
        XCTAssertEqual(markdown.components(separatedBy: "\n").count, lines.count + 4)

        let plainMs = Double(plainElapsed.components.seconds) * 1000.0 + Double(plainElapsed.components.attoseconds) / 1e15
        let mdMs = Double(mdElapsed.components.seconds) * 1000.0 + Double(mdElapsed.components.attoseconds) / 1e15
        print(String(format: "[NoteExportPerf] 1001 lines: plainText=%.2fms markdown=%.2fms", plainMs, mdMs))

        // Generous ceiling so CI never flakes while catching quadratic regressions.
        XCTAssertLessThan(plainMs, 2_000)
        XCTAssertLessThan(mdMs, 2_000)
    }

    func testExportIncludesVietnameseLoanPaymentsAndSimpleInterest() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "vi_VN")
        let services = makeServices(snapshot: snapshot, precision: 6, numberLocale: locale)

        let text = """
        # Kế hoạch vay
        vay 500tr lãi 9% 20 năm
        line2 * 240
        lãi đơn 100tr 6% 6 tháng
        total
        """
        let exportSnapshot = NoteExportSnapshot(noteID: UUID(), title: "Kế hoạch vay", text: text, locale: locale)

        let plain = try NoteExporter.export(snapshot: exportSnapshot, services: services, format: .plainText)
        let expectedPlain = [
            "# Kế hoạch vay",
            "vay 500tr lãi 9% 20 năm  →  4.498.629,78 ₫",
            "line2 * 240  →  1.079.671.147,02 ₫",
            "lãi đơn 100tr 6% 6 tháng  →  3.000.000 ₫",
            "total  →  1.087.169.776,8 ₫",
        ].joined(separator: "\n")
        XCTAssertEqual(plain, expectedPlain)

        let markdown = try NoteExporter.export(snapshot: exportSnapshot, services: services, format: .markdown)
        XCTAssertTrue(markdown.contains("| `vay 500tr lãi 9% 20 năm` | 4.498.629,78 ₫ |"))
        XCTAssertTrue(markdown.contains("| `lãi đơn 100tr 6% 6 tháng` | 3.000.000 ₫ |"))
    }

    func testExportIncludesVietnameseSavingsCompoundAndTotalLoanPhrases() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "vi_VN")
        let services = makeServices(snapshot: snapshot, precision: 6, numberLocale: locale)

        let text = """
        # Tiết kiệm & vay
        gửi 200tr 6% 3 năm
        gửi 200tr 6% 3 năm kỳ hạn 6 tháng
        lãi kép 100tr 6% 3 năm
        góp 5tr/tháng 8% 10 năm
        tổng lãi vay 500tr 9% 20 năm
        tổng trả vay 500tr 9% 20 năm
        Gửi mẹ: 2tr
        gửi mẹ 2tr
        """
        let exportSnapshot = NoteExportSnapshot(noteID: UUID(), title: "Tiết kiệm & vay", text: text, locale: locale)

        let plain = try NoteExporter.export(snapshot: exportSnapshot, services: services, format: .plainText)
        let expectedPlain = [
            "# Tiết kiệm & vay",
            "gửi 200tr 6% 3 năm  →  238.203.200 ₫",
            "gửi 200tr 6% 3 năm kỳ hạn 6 tháng  →  238.810.459,31 ₫",
            "lãi kép 100tr 6% 3 năm  →  19.101.600 ₫",
            "góp 5tr/tháng 8% 10 năm  →  914.730.175,91 ₫",
            "tổng lãi vay 500tr 9% 20 năm  →  579.671.147,02 ₫",
            "tổng trả vay 500tr 9% 20 năm  →  1.079.671.147,02 ₫",
            "Gửi mẹ: 2tr  →  2.000.000",
            "gửi mẹ 2tr",
        ].joined(separator: "\n")
        XCTAssertEqual(plain, expectedPlain)

        let markdown = try NoteExporter.export(snapshot: exportSnapshot, services: services, format: .markdown)
        XCTAssertTrue(markdown.contains("| `gửi 200tr 6% 3 năm` | 238.203.200 ₫ |"))
        XCTAssertTrue(markdown.contains("| `góp 5tr/tháng 8% 10 năm` | 914.730.175,91 ₫ |"))
        XCTAssertTrue(markdown.contains("| `tổng lãi vay 500tr 9% 20 năm` | 579.671.147,02 ₫ |"))
    }

    func testExportAndHoverIncludeVietnameseAmountShorthand() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "vi_VN")
        let services = makeServices(snapshot: snapshot, precision: 6, numberLocale: locale)

        let text = """
        1tr2 / 5 - 10%
        2tr - 20% + 8%
        18 củ + 2 củ - 4 củ rưỡi
        500 cành + 350 cành
        1 tỷ 2 * 30%
        line1 * 2
        vay 1 tỷ 2 lãi 9% 20 năm
        gửi 2 triệu rưỡi 6% 1 năm
        2 củ cà rốt 15K #an
        1 triệu người
        """
        let exportSnapshot = NoteExportSnapshot(noteID: UUID(), title: "Chi tiêu", text: text, locale: locale)

        let plain = try NoteExporter.export(snapshot: exportSnapshot, services: services, format: .plainText)
        let expectedPlain = [
            "1tr2 / 5 - 10%  →  216.000",
            "2tr - 20% + 8%  →  1.728.000",
            "18 củ + 2 củ - 4 củ rưỡi  →  15.500.000",
            "500 cành + 350 cành  →  850.000",
            "1 tỷ 2 * 30%  →  360.000.000",
            "line1 * 2  →  432.000",
            "vay 1 tỷ 2 lãi 9% 20 năm  →  10.796.711,47 ₫",
            "gửi 2 triệu rưỡi 6% 1 năm  →  2.650.000 ₫",
            "2 củ cà rốt 15K #an",
            "1 triệu người",
        ].joined(separator: "\n")
        XCTAssertEqual(plain, expectedPlain)

        let markdown = try NoteExporter.export(snapshot: exportSnapshot, services: services, format: .markdown)
        XCTAssertTrue(markdown.contains("| `1tr2 / 5 - 10%` | 216.000 |"))
        XCTAssertTrue(markdown.contains("| `18 củ + 2 củ - 4 củ rưỡi` | 15.500.000 |"))
        XCTAssertTrue(markdown.contains("| `1 tỷ 2 * 30%` | 360.000.000 |"))
        XCTAssertTrue(markdown.contains("| `2 củ cà rốt 15K #an` | |"))

        // Hover presentation for `line1` carries the evaluated shorthand value.
        let results = try services.evaluator.evaluate(text, context: services.context)
        let presentation = try EditorPresentation(results: results, formatter: services.formatter, locale: locale)
        XCTAssertEqual(presentation.references.map(\.help), ["Line 1: 216.000"])
    }

    // MARK: - Helpers

    private func countUnescapedPipes(in row: String) -> Int {
        var count = 0
        var escaped = false
        for ch in row {
            if escaped {
                escaped = false
                continue
            }
            if ch == "\\" {
                escaped = true
            } else if ch == "|" {
                count += 1
            }
        }
        return count
    }
}

private struct FailingEvaluator: Evaluator {
    struct SimulatedError: LocalizedError {
        var errorDescription: String? { "Simulated evaluator failure" }
    }
    func evaluate(_ document: String, context: EvaluationContext) throws -> [LineResult] {
        throw SimulatedError()
    }
}

private struct StaleEvaluator: Evaluator {
    let staleText: String
    let staleValue: Decimal

    func evaluate(_ document: String, context: EvaluationContext) throws -> [LineResult] {
        let line = SourceLine(number: 0, utf16Offset: 0, text: staleText)
        return [LineResult(line: line, kind: .value(.number(staleValue)))]
    }
}
