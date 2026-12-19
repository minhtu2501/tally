import AppKit
import ImageIO
import TallyEngine
import UniformTypeIdentifiers
import XCTest

@MainActor
final class NoteImageExportTests: XCTestCase {
    private func makeSnapshot(
        currencies: [String: Double] = ["usd": 1, "eur": 0.92, "vnd": 25_000],
        coins: [String: CoinPrice] = [:]
    ) async throws -> ExchangeRateSnapshot {
        let cacheURL = FileManager.default.temporaryDirectory
            .appending(path: "NoteImageExportTests-\(UUID().uuidString).json")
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

    // MARK: - Selection vs Whole Notepad & Real Line Numbers

    func testSelectionDetectionRequiresAtLeastOneFullNonBlankLine() {
        let text = "meal = 80\n20% of meal\n\ntotal\nprev / 4"
        let ns = text as NSString

        // Caret only -> whole note
        XCTAssertNil(NoteImageSelection.selectedLineRange(in: text, selection: NSRange(location: 0, length: 0)))

        // Partial word inside line 1 -> whole note
        XCTAssertNil(NoteImageSelection.selectedLineRange(in: text, selection: ns.range(of: "meal")))

        // Crossing a newline partially without spanning any full line ("80\n20%") -> whole note
        XCTAssertNil(NoteImageSelection.selectedLineRange(in: text, selection: ns.range(of: "80\n20%")))

        // Blank line alone -> whole note
        let blankOffset = ns.range(of: "\n\n").location + 1
        XCTAssertNil(NoteImageSelection.selectedLineRange(in: text, selection: NSRange(location: blankOffset, length: 1)))

        // Exact single full line without newline -> line 0 only
        XCTAssertEqual(NoteImageSelection.selectedLineRange(in: text, selection: ns.range(of: "meal = 80")), 0...0)

        // Triple-click single full line including trailing newline -> line 0 only (does not pull in line 1)
        XCTAssertEqual(NoteImageSelection.selectedLineRange(in: text, selection: ns.range(of: "meal = 80\n")), 0...0)

        // Multi-line selection spanning lines 4..5 ("total\nprev / 4")
        XCTAssertEqual(NoteImageSelection.selectedLineRange(in: text, selection: ns.range(of: "total\nprev / 4")), 3...4)

        // Partial start + full middle line + partial end ("80\n20% of meal\n\ntot") -> lines 0...3
        let start = ns.range(of: "80").location
        let end = NSMaxRange(ns.range(of: "tot"))
        XCTAssertEqual(NoteImageSelection.selectedLineRange(in: text, selection: NSRange(location: start, length: end - start)), 0...3)
    }

    func testPrepareSelectionKeepsRealLineNumbersAndFullDocumentEvaluatedResults() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "en_US")
        let services = makeServices(snapshot: snapshot, numberLocale: locale)

        let text = """
        # Weekend trip
        nights = 2
        room = 84 USD
        room x nights #an
        Dinner: 72 USD #lan
        Coffee 18.50 USD #an

        #an total
        #lan total
        line8 + line9
        line10 / 3
        """
        let ns = text as NSString
        let selStart = ns.range(of: "#an total").location
        let selEnd = ns.length
        let selection = NSRange(location: selStart, length: selEnd - selStart)

        let doc = try NoteImageExporter.prepare(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "Weekend trip", text: text, locale: locale),
            selection: selection,
            services: services
        )

        XCTAssertTrue(doc.isSelection)
        XCTAssertEqual(doc.title, "Weekend trip")
        XCTAssertEqual(doc.lines.map(\.number), [8, 9, 10, 11])
        XCTAssertEqual(doc.lines.map(\.source), ["#an total", "#lan total", "line8 + line9", "line10 / 3"])
        XCTAssertEqual(doc.lines.map(\.result), ["186.5 USD", "72 USD", "258.5 USD", "86.17 USD"])
        // Reference tokens on line 10 and line 11 are preserved for underline highlighting.
        XCTAssertTrue(doc.lines[2].highlights.contains { $0.kind == .reference })
        XCTAssertTrue(doc.lines[3].highlights.contains { $0.kind == .reference })
    }

    func testPrepareTrimsTrailingBlankLinesWhileKeepingInternalBlankLines() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "en_US")
        let services = makeServices(snapshot: snapshot, numberLocale: locale)

        let text = "a = 10\n\na + 5\n\n   \n\t\n"
        let doc = try NoteImageExporter.prepare(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "Trimmed", text: text, locale: locale),
            selection: nil,
            services: services
        )

        XCTAssertFalse(doc.isSelection)
        XCTAssertEqual(doc.lines.map(\.number), [1, 2, 3])
        XCTAssertEqual(doc.lines.map(\.source), ["a = 10", "", "a + 5"])
        XCTAssertEqual(doc.lines.map(\.result), ["10", nil, "15"])

        // Selection including trailing blank lines trims them too while keeping real line numbers.
        let ns = text as NSString
        let start = ns.range(of: "a + 5").location
        let selDoc = try NoteImageExporter.prepare(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "Trimmed", text: text, locale: locale),
            selection: NSRange(location: start, length: ns.length - start),
            services: services
        )
        XCTAssertTrue(selDoc.isSelection)
        XCTAssertEqual(selDoc.lines.map(\.number), [3])
        XCTAssertEqual(selDoc.lines.map(\.source), ["a + 5"])
        XCTAssertEqual(selDoc.lines.map(\.result), ["15"])

        // Empty note still keeps one empty row and never crashes.
        let emptyDoc = try NoteImageExporter.prepare(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "   \n ", text: "\n\n", locale: locale),
            selection: nil,
            services: services
        )
        XCTAssertEqual(emptyDoc.title, "Untitled")
        XCTAssertEqual(emptyDoc.lines.count, 1)
        XCTAssertEqual(emptyDoc.lines[0].number, 1)
    }

    // MARK: - Default PNG Filename & Save Panel

    func testSuggestedPNGFileNameAndSavePanelConfiguration() {
        XCTAssertEqual(NoteExportFileNaming.suggestedPNGFileName(for: "Weekend Trip"), "Weekend Trip.png")
        XCTAssertEqual(NoteExportFileNaming.suggestedPNGFileName(for: "Đà Lạt 🍜"), "Đà Lạt 🍜.png")
        XCTAssertEqual(NoteExportFileNaming.suggestedPNGFileName(for: "Q1/Q2: Budget\nPlan"), "Q1-Q2- Budget Plan.png")
        XCTAssertEqual(NoteExportFileNaming.suggestedPNGFileName(for: "Budget.png"), "Budget.png")
        XCTAssertEqual(NoteExportFileNaming.suggestedPNGFileName(for: "Budget.PNG"), "Budget.png")
        XCTAssertEqual(NoteExportFileNaming.suggestedPNGFileName(for: "...hidden"), "hidden.png")
        XCTAssertEqual(NoteExportFileNaming.suggestedPNGFileName(for: "   "), "Untitled.png")
        XCTAssertEqual(NoteExportFileNaming.suggestedPNGFileName(for: ".."), "Untitled.png")

        let panel = NSSavePanel()
        NoteExportFileNaming.configurePNGSavePanel(panel, title: "Q1/Budget")
        XCTAssertEqual(panel.title, "Export as PNG")
        XCTAssertEqual(panel.prompt, "Export")
        XCTAssertEqual(panel.nameFieldStringValue, "Q1-Budget.png")
        XCTAssertEqual(panel.allowedContentTypes, [.png])
        XCTAssertFalse(panel.allowsOtherFileTypes)
        XCTAssertFalse(panel.isExtensionHidden)
        XCTAssertTrue(panel.canCreateDirectories)
    }

    // MARK: - Size Limit Behaviour

    func testSizeLimitRejectsExcessivelyTallNoteWithHelpfulSuggestion() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "en_US")
        let services = makeServices(snapshot: snapshot, numberLocale: locale)

        let manyLines = (1...500).map { "item_\($0) = \($0) * 10" }.joined(separator: "\n")
        let doc = try NoteImageExporter.prepare(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "Huge Note", text: manyLines, locale: locale),
            selection: nil,
            services: services
        )

        XCTAssertThrowsError(
            try NoteImageRenderer.render(
                doc,
                font: .monospacedSystemFont(ofSize: 15, weight: .regular),
                theme: .standard,
                appearance: NSAppearance(named: .aqua)!,
                configuration: NoteImageRenderer.Configuration()
            )
        ) { error in
            guard case let NoteExportError.imageTooTall(pixelHeight, maxPixelHeight, isSelection) = error else {
                return XCTFail("Expected imageTooTall, got \(error)")
            }
            XCTAssertGreaterThan(pixelHeight, maxPixelHeight)
            XCTAssertEqual(maxPixelHeight, NoteImageRenderer.Configuration.defaultMaxPixelHeight)
            XCTAssertFalse(isSelection)
            let message = error.localizedDescription
            XCTAssertTrue(message.localizedCaseInsensitiveContains("select fewer lines"), "Message should suggest selecting fewer lines: \(message)")
        }

        // Same limit check for a selection exceeding maxPixelHeight.
        let selDoc = try NoteImageExporter.prepare(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "Huge Note", text: manyLines, locale: locale),
            selection: NSRange(location: 0, length: manyLines.utf16.count),
            services: services
        )
        XCTAssertThrowsError(
            try NoteImageRenderer.render(
                selDoc,
                font: .monospacedSystemFont(ofSize: 15, weight: .regular),
                theme: .standard,
                appearance: NSAppearance(named: .aqua)!,
                configuration: NoteImageRenderer.Configuration(maxPixelHeight: 800)
            )
        ) { error in
            guard case let NoteExportError.imageTooTall(_, maxPixelHeight, isSelection) = error else {
                return XCTFail("Expected imageTooTall, got \(error)")
            }
            XCTAssertEqual(maxPixelHeight, 800)
            XCTAssertTrue(isSelection)
            XCTAssertTrue(error.localizedDescription.localizedCaseInsensitiveContains("selected lines"))
        }
    }

    // MARK: - Pasteboard Types & Encoding Metadata

    func testPasteboardWritesPNGAndTIFFWith2xDPIAndNoPlainTextTypes() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "en_US")
        let services = makeServices(snapshot: snapshot, numberLocale: locale)

        let doc = try NoteImageExporter.prepare(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "Lunch", text: "3 x 4.50 USD\ntotal", locale: locale),
            selection: nil,
            services: services
        )
        let rendered = try NoteImageRenderer.render(
            doc,
            font: .monospacedSystemFont(ofSize: 15, weight: .regular),
            theme: .standard,
            appearance: NSAppearance(named: .aqua)!
        )
        let encoded = try NoteImageRenderer.encodeForPasteboard(rendered)

        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }

        XCTAssertTrue(NoteImageRenderer.writeToPasteboard(pasteboard, encoded: encoded))

        let types = Set(pasteboard.types ?? [])
        XCTAssertTrue(types.contains(.png))
        XCTAssertTrue(types.contains(.tiff))
        // Must not dump text/URL/HTML into plain-text fields.
        XCTAssertNil(pasteboard.string(forType: .string))
        XCTAssertFalse(types.contains(.string))
        XCTAssertFalse(types.contains(.rtf))
        XCTAssertFalse(types.contains(.html))
        XCTAssertFalse(types.contains(.fileURL))

        // Verify both PNG and TIFF decode to exact 2x pixel dimensions and 144 DPI.
        let pngData = try XCTUnwrap(pasteboard.data(forType: .png))
        let tiffData = try XCTUnwrap(pasteboard.data(forType: .tiff))
        XCTAssertGreaterThan(pngData.count, 500)
        XCTAssertGreaterThan(tiffData.count, 500)

        for (label, data) in [("PNG", pngData), ("TIFF", tiffData)] {
            let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil), "\(label) must decode")
            let props = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            XCTAssertEqual(props[kCGImagePropertyPixelWidth] as? Int, rendered.pixelWidth, "\(label) width")
            XCTAssertEqual(props[kCGImagePropertyPixelHeight] as? Int, rendered.pixelHeight, "\(label) height")
            let dpiWidth = try XCTUnwrap(props[kCGImagePropertyDPIWidth] as? Double, "\(label) DPIWidth")
            XCTAssertEqual(dpiWidth, 144.0, accuracy: 1.0, "\(label) should encode 2x (144 DPI)")
        }

        // NSImage(pasteboard:) works out of the box for Cocoa targets.
        let pastedImage = try XCTUnwrap(NSImage(pasteboard: pasteboard))
        XCTAssertEqual(pastedImage.size.width, rendered.pointSize.width, accuracy: 1.0)
        XCTAssertEqual(pastedImage.size.height, rendered.pointSize.height, accuracy: 1.0)
    }

    // MARK: - Rendering Across Appearances, Themes, Wrapping, and Vietnamese Formatting

    func testRenderingLightDarkAndMultipleThemesHasValidDimensionsScaleAndContentInBothColumns() async throws {
        let btc = CoinPrice(usd: 100_000, asOf: Date(timeIntervalSince1970: 1_797_567_038))
        let snapshot = try await makeSnapshot(coins: ["BTC": btc])
        let locale = Locale(identifier: "en_US")
        let services = makeServices(snapshot: snapshot, numberLocale: locale)

        let text = """
        # Two nights for three
        nights = 2
        room = 84 USD
        room x nights #an
        Dinner: 72 USD #lan
        Coffee 18.50 USD #an

        #an total
        #lan total
        line8 + line9
        line10 / 3
        0.5 BTC to VND
        """
        let doc = try NoteImageExporter.prepare(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "Weekend trip", text: text, locale: locale),
            selection: nil,
            services: services
        )
        let font = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
        let light = NSAppearance(named: .aqua)!
        let dark = NSAppearance(named: .darkAqua)!

        var backgroundSamples: [String: (r: UInt8, g: UInt8, b: UInt8)] = [:]

        for theme in [ColorTheme.standard, .ocean, .amber] {
            for (name, appearance) in [("light", light), ("dark", dark)] {
                let rendered = try NoteImageRenderer.render(doc, font: font, theme: theme, appearance: appearance)

                XCTAssertEqual(rendered.scale, 2.0)
                XCTAssertEqual(rendered.pointSize.width, NoteImageRenderer.Configuration.defaultCardWidth)
                XCTAssertEqual(rendered.pixelWidth, Int(rendered.pointSize.width * 2))
                XCTAssertEqual(rendered.pixelHeight, Int(rendered.pointSize.height * 2))
                XCTAssertEqual(rendered.cgImage.width, rendered.pixelWidth)
                XCTAssertEqual(rendered.cgImage.height, rendered.pixelHeight)
                XCTAssertGreaterThan(rendered.pointSize.height, 260)

                let pixels = try rgbaPixels(of: rendered.cgImage)
                // Corners must be opaque (solid theme backdrop, no transparent corners).
                let corner = pixels.pixel(x: 2, y: 2)
                XCTAssertEqual(corner.a, 255, "\(theme.rawValue)-\(name) outer background must be opaque")
                backgroundSamples["\(theme.rawValue)-\(name)"] = (corner.r, corner.g, corner.b)

                // Check light vs dark luminance on outer background.
                let luma = 0.299 * Double(corner.r) + 0.587 * Double(corner.g) + 0.114 * Double(corner.b)
                if name == "light" {
                    XCTAssertGreaterThan(luma, 190, "\(theme.rawValue)-light should have bright background")
                } else {
                    XCTAssertLessThan(luma, 80, "\(theme.rawValue)-dark should have dark background")
                }

                // Verify non-background pixels appear in header, line-number gutter, source column, AND results column.
                let m = rendered.layoutMetrics
                let s = Int(rendered.scale)

                let headerInk = pixels.nonMatchingPixelCount(
                    in: CGRect(x: m.headerRect.minX + 10, y: m.headerRect.minY + 6, width: m.headerRect.width - 20, height: m.headerRect.height - 12),
                    scale: s,
                    background: pixels.pixel(x: Int((m.headerRect.maxX - 8) * CGFloat(s)), y: Int((m.headerRect.minY + 6) * CGFloat(s)))
                )
                XCTAssertGreaterThan(headerInk, 150, "\(theme.rawValue)-\(name) should draw title text")

                let cardEditorBg = pixels.pixel(
                    x: Int((m.sourceColumnX + m.sourceColumnWidth - 4) * CGFloat(s)),
                    y: Int((m.bodyRect.minY + 4) * CGFloat(s))
                )
                let cardResultsBg = pixels.pixel(
                    x: Int((m.resultsColumnX + 8) * CGFloat(s)),
                    y: Int((m.bodyRect.minY + 4) * CGFloat(s))
                )

                let lineNumInk = pixels.nonMatchingPixelCount(
                    in: CGRect(x: m.lineNumberColumnX + 4, y: m.bodyRect.minY + 10, width: m.lineNumberColumnWidth - 4, height: m.bodyRect.height - 20),
                    scale: s,
                    background: cardEditorBg
                )
                XCTAssertGreaterThan(lineNumInk, 100, "\(theme.rawValue)-\(name) should draw line numbers")

                let sourceInk = pixels.nonMatchingPixelCount(
                    in: CGRect(x: m.sourceColumnX, y: m.bodyRect.minY + 10, width: m.sourceColumnWidth, height: m.bodyRect.height - 20),
                    scale: s,
                    background: cardEditorBg
                )
                XCTAssertGreaterThan(sourceInk, 1_500, "\(theme.rawValue)-\(name) should draw source calculations")

                let resultsInk = pixels.nonMatchingPixelCount(
                    in: CGRect(x: m.resultsColumnX + 8, y: m.bodyRect.minY + 10, width: m.resultsColumnWidth - 16, height: m.bodyRect.height - 20),
                    scale: s,
                    background: cardResultsBg
                )
                XCTAssertGreaterThan(resultsInk, 800, "\(theme.rawValue)-\(name) should draw results column")
            }
        }

        // Distinct themes produce distinct palette backgrounds.
        XCTAssertNotEqual(backgroundSamples["standard-light"]?.b, backgroundSamples["amber-light"]?.b)
        XCTAssertNotEqual(backgroundSamples["ocean-dark"]?.b, backgroundSamples["amber-dark"]?.b)
    }

    func testLongWrappedLinesGrowHeightAndKeepResultAlignedToFirstRow() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "en_US")
        let services = makeServices(snapshot: snapshot, numberLocale: locale)

        let shortNote = "100 USD\n200 USD"
        let longWrappedNote = """
        Hotel booking for three people across two weekends with breakfast and airport transfer included: 480 USD #an
        Shared dinner and late night dessert with everyone after returning from the mountain hike: 195 USD #lan
        line1 + line2
        """

        let shortDoc = try NoteImageExporter.prepare(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "Short", text: shortNote, locale: locale),
            selection: nil,
            services: services
        )
        let longDoc = try NoteImageExporter.prepare(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "Long", text: longWrappedNote, locale: locale),
            selection: nil,
            services: services
        )
        XCTAssertEqual(longDoc.lines.map(\.result), ["480 USD", "195 USD", "675 USD"])

        let font = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
        let appearance = NSAppearance(named: .aqua)!
        let shortImg = try NoteImageRenderer.render(shortDoc, font: font, theme: .standard, appearance: appearance)
        let longImg = try NoteImageRenderer.render(longDoc, font: font, theme: .standard, appearance: appearance)

        // 3 long wrapped lines must be significantly taller than 2 short lines (wrapping occurred).
        XCTAssertGreaterThan(longImg.pointSize.height, shortImg.pointSize.height + 60)

        // Results column must have ink on the first row band of line 1.
        let pixels = try rgbaPixels(of: longImg.cgImage)
        let m = longImg.layoutMetrics
        let s = Int(longImg.scale)
        let resultsBg = pixels.pixel(x: Int((m.resultsColumnX + 8) * CGFloat(s)), y: Int((m.bodyRect.minY + 4) * CGFloat(s)))
        let firstRowBand = CGRect(x: m.resultsColumnX + 8, y: m.bodyRect.minY + 12, width: m.resultsColumnWidth - 16, height: 24)
        XCTAssertGreaterThan(pixels.nonMatchingPixelCount(in: firstRowBand, scale: s, background: resultsBg), 80)
    }

    func testVietnameseLoanAndDongFormattingMatchesEditorAndRendersCleanly() async throws {
        let snapshot = try await makeSnapshot()
        let locale = Locale(identifier: "vi_VN")
        let services = makeServices(snapshot: snapshot, precision: 6, numberLocale: locale)

        let text = """
        # Kế hoạch vay mua nhà
        vay 500tr lãi 9% 20 năm
        trả góp 24tr 0% 12 tháng
        lãi đơn 100tr 6% 6 tháng
        line2 * 240
        total
        """
        let doc = try NoteImageExporter.prepare(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "Kế hoạch vay", text: text, locale: locale),
            selection: nil,
            services: services
        )

        let eval = try services.evaluator.evaluate(text, context: services.context)
        let presentation = try EditorPresentation(results: eval, formatter: services.formatter, locale: locale)
        XCTAssertEqual(doc.lines.compactMap(\.result), presentation.results.map(\.text))
        XCTAssertEqual(doc.lines[1].result, "4.498.629,78 ₫")
        XCTAssertEqual(doc.lines[2].result, "2.000.000 ₫")
        XCTAssertEqual(doc.lines[3].result, "3.000.000 ₫")

        let rendered = try NoteImageRenderer.render(
            doc,
            font: .monospacedSystemFont(ofSize: 15, weight: .regular),
            theme: .forest,
            appearance: NSAppearance(named: .darkAqua)!
        )
        let png = try NoteImageRenderer.encodePNG(rendered)
        XCTAssertGreaterThan(png.count, 1_000)
    }

    // MARK: - Pixel Inspection Helper

    private struct RGBABuffer {
        let width: Int
        let height: Int
        let bytes: [UInt8]

        func pixel(x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
            let cx = max(0, min(x, width - 1))
            let cy = max(0, min(y, height - 1))
            let offset = (cy * width + cx) * 4
            return (bytes[offset], bytes[offset + 1], bytes[offset + 2], bytes[offset + 3])
        }

        func nonMatchingPixelCount(
            in pointRect: CGRect,
            scale: Int,
            background: (r: UInt8, g: UInt8, b: UInt8, a: UInt8),
            tolerance: Int = 18
        ) -> Int {
            let minX = max(0, Int(floor(pointRect.minX)) * scale)
            let maxX = min(width, Int(ceil(pointRect.maxX)) * scale)
            let minY = max(0, Int(floor(pointRect.minY)) * scale)
            let maxY = min(height, Int(ceil(pointRect.maxY)) * scale)
            guard minX < maxX, minY < maxY else { return 0 }

            var count = 0
            for y in minY..<maxY {
                for x in minX..<maxX {
                    let p = pixel(x: x, y: y)
                    let diff = abs(Int(p.r) - Int(background.r))
                        + abs(Int(p.g) - Int(background.g))
                        + abs(Int(p.b) - Int(background.b))
                    if diff > tolerance {
                        count += 1
                    }
                }
            }
            return count
        }
    }

    private func rgbaPixels(of cgImage: CGImage) throws -> RGBABuffer {
        let width = cgImage.width
        let height = cgImage.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let ctx = try XCTUnwrap(CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return RGBABuffer(width: width, height: height, bytes: bytes)
    }
}
