import AppKit
import ImageIO
import TallyEngine
import UniformTypeIdentifiers

struct NoteImageHighlight: Equatable, Sendable {
    /// Line-local UTF-16 range.
    let range: NSRange
    let kind: Token.Kind
}

struct NoteImageLine: Equatable, Sendable {
    /// 1-based line number in the full notepad.
    let number: Int
    let source: String
    let result: String?
    let highlights: [NoteImageHighlight]
}

struct NoteImageDocument: Equatable, Sendable {
    let title: String
    let lines: [NoteImageLine]
    let isSelection: Bool
}

enum NoteImageSelection {
    /// Returns the 0-based inclusive line index range when `selection` spans at least one full line
    /// and includes at least one non-blank line; otherwise returns `nil` (export the whole notepad).
    static func selectedLineRange(in text: String, selection: NSRange?) -> ClosedRange<Int>? {
        guard let selection, selection.length > 0 else { return nil }
        let totalUTF16 = text.utf16.count
        guard totalUTF16 > 0 else { return nil }

        let selStart = max(0, min(selection.location, totalUTF16))
        let selEnd = max(selStart, min(NSMaxRange(selection), totalUTF16))
        guard selEnd > selStart else { return nil }

        let lines = SourceLine.split(text)
        var firstTouched: Int?
        var lastTouched: Int?
        var hasFullLine = false
        var hasNonBlankLine = false

        for index in lines.indices {
            let line = lines[index]
            let start = line.utf16Offset
            let contentEnd = start + line.text.utf16.count
            let nextStart = index + 1 < lines.count ? lines[index + 1].utf16Offset : totalUTF16

            // A selection ending right at the start of the next line (e.g. triple-click) does not touch it.
            guard selStart < nextStart && selEnd > start else { continue }

            if firstTouched == nil { firstTouched = index }
            lastTouched = index

            if !line.text.trimmingCharacters(in: .whitespaces).isEmpty {
                hasNonBlankLine = true
            }

            if contentEnd > start {
                if selStart <= start && selEnd >= contentEnd {
                    hasFullLine = true
                }
            } else if index + 1 < lines.count, selStart <= start && selEnd >= nextStart {
                hasFullLine = true
            }
        }

        guard hasFullLine, hasNonBlankLine, let firstTouched, let lastTouched else {
            return nil
        }
        return firstTouched...lastTouched
    }
}

enum NoteImageExporter {
    /// Evaluates the full notepad so variables, `prev`, totals, tags, and `lineN` match the editor,
    /// slices to `selection` when it spans at least one full line, and trims trailing blank lines.
    static func prepare(
        snapshot: NoteExportSnapshot,
        selection: NSRange?,
        services: TallyEditor.Services
    ) throws -> NoteImageDocument {
        let sourceLines = SourceLine.split(snapshot.text)
        let lineResults: [LineResult]
        do {
            lineResults = try services.evaluator.evaluate(snapshot.text, context: services.context)
        } catch {
            throw NoteExportError.evaluationFailed(error.localizedDescription)
        }

        guard lineResults.count == sourceLines.count else {
            throw NoteExportError.inconsistentEvaluation
        }

        var allLines: [NoteImageLine] = []
        allLines.reserveCapacity(sourceLines.count)

        for (sourceLine, lineResult) in zip(sourceLines, lineResults) {
            guard lineResult.line == sourceLine else {
                throw NoteExportError.inconsistentEvaluation
            }
            var formatted: String?
            if case let .value(value) = lineResult.kind {
                let text = services.formatter.format(
                    value,
                    locale: snapshot.locale,
                    isMarketDerived: lineResult.isMarketDerived
                )
                if !text.isEmpty {
                    formatted = text
                }
            }

            let lineLength = sourceLine.text.utf16.count
            var highlights: [NoteImageHighlight] = []
            highlights.reserveCapacity(lineResult.tokens.count)
            for token in lineResult.tokens {
                let range = token.range
                guard range.location >= 0, range.location <= lineLength,
                      range.length > 0, range.length <= lineLength - range.location else { continue }
                highlights.append(NoteImageHighlight(
                    range: NSRange(location: range.location, length: range.length),
                    kind: token.kind
                ))
            }

            allLines.append(NoteImageLine(
                number: sourceLine.number + 1,
                source: sourceLine.text,
                result: formatted,
                highlights: highlights
            ))
        }

        let selectedRange = NoteImageSelection.selectedLineRange(in: snapshot.text, selection: selection)
        var sliced: [NoteImageLine]
        let isSelection: Bool
        if let selectedRange {
            sliced = Array(allLines[selectedRange])
            isSelection = true
        } else {
            sliced = allLines
            isSelection = false
        }

        while sliced.count > 1,
              sliced.last?.source.trimmingCharacters(in: .whitespaces).isEmpty == true,
              sliced.last?.result == nil {
            sliced.removeLast()
        }

        return NoteImageDocument(title: normalizedTitle(snapshot.title), lines: sliced, isSelection: isSelection)
    }

    private static func normalizedTitle(_ rawTitle: String) -> String {
        let singleLine = rawTitle
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return singleLine.isEmpty ? "Untitled" : singleLine
    }
}

struct RenderedNoteImage: Sendable {
    struct LayoutMetrics: Equatable, Sendable {
        let cardRect: CGRect
        let headerRect: CGRect
        let bodyRect: CGRect
        let lineNumberColumnX: CGFloat
        let lineNumberColumnWidth: CGFloat
        let sourceColumnX: CGFloat
        let sourceColumnWidth: CGFloat
        let dividerX: CGFloat
        let resultsColumnX: CGFloat
        let resultsColumnWidth: CGFloat
    }

    let cgImage: CGImage
    let pointSize: CGSize
    let scale: CGFloat
    let pixelWidth: Int
    let pixelHeight: Int
    let document: NoteImageDocument
    let layoutMetrics: LayoutMetrics
}

struct EncodedNoteImage: Sendable {
    let rendered: RenderedNoteImage
    let pngData: Data
    let tiffData: Data?
}

enum NoteImageRenderer {
    struct Configuration: Equatable, Sendable {
        static let defaultCardWidth: CGFloat = 600
        static let defaultScale: CGFloat = 2
        static let defaultMaxPixelHeight: Int = 16_000

        var cardWidth: CGFloat
        var scale: CGFloat
        var maxPixelHeight: Int

        init(
            cardWidth: CGFloat = Self.defaultCardWidth,
            scale: CGFloat = Self.defaultScale,
            maxPixelHeight: Int = Self.defaultMaxPixelHeight
        ) {
            self.cardWidth = cardWidth
            self.scale = scale
            self.maxPixelHeight = maxPixelHeight
        }
    }

    private static let outerPadding: CGFloat = 16
    private static let cardCornerRadius: CGFloat = 12
    private static let headerHorizontalPadding: CGFloat = 18
    private static let headerTopPadding: CGFloat = 13
    private static let headerBottomPadding: CGFloat = 12
    private static let bodyTopPadding: CGFloat = 14
    private static let bodyBottomPadding: CGFloat = 14
    private static let lineNumberLeftPadding: CGFloat = 14
    private static let lineNumberToSourceGap: CGFloat = 14
    private static let sourceRightPadding: CGFloat = 16
    private static let resultHorizontalInset: CGFloat = 16
    private static let bodyLineSpacing: CGFloat = 1.5

    @MainActor
    static func render(
        _ document: NoteImageDocument,
        font: NSFont,
        theme: ColorTheme,
        appearance: NSAppearance,
        configuration: Configuration = Configuration()
    ) throws -> RenderedNoteImage {
        var outcome: Result<RenderedNoteImage, Error>?
        appearance.performAsCurrentDrawingAppearance {
            outcome = Result {
                try renderInCurrentAppearance(
                    document,
                    font: font,
                    theme: theme,
                    appearance: appearance,
                    configuration: configuration
                )
            }
        }
        return try outcome!.get()
    }

    nonisolated static func encodePNG(_ image: RenderedNoteImage) throws -> Data {
        try encode(image, type: .png, extraProperties: [:])
    }

    nonisolated static func encodeTIFF(_ image: RenderedNoteImage) throws -> Data {
        let tiffProperties: [CFString: Any] = [
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFCompression: 5 // LZW lossless compression
            ]
        ]
        return try encode(image, type: .tiff, extraProperties: tiffProperties)
    }

    nonisolated static func encodeForPasteboard(_ image: RenderedNoteImage) throws -> EncodedNoteImage {
        let png = try encodePNG(image)
        let tiff = try encodeTIFF(image)
        return EncodedNoteImage(rendered: image, pngData: png, tiffData: tiff)
    }

    @MainActor
    static func writeToPasteboard(_ pasteboard: NSPasteboard, encoded: EncodedNoteImage) -> Bool {
        guard let tiffData = encoded.tiffData else { return false }
        let item = NSPasteboardItem()
        item.setData(encoded.pngData, forType: .png)
        item.setData(tiffData, forType: .tiff)
        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }

    private nonisolated static func encode(
        _ image: RenderedNoteImage,
        type: UTType,
        extraProperties: [CFString: Any]
    ) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            type.identifier as CFString,
            1,
            nil
        ) else {
            throw NoteExportError.imageEncodingFailed
        }
        let dpi = 72.0 * Double(image.scale)
        var properties: [CFString: Any] = [
            kCGImagePropertyDPIWidth: dpi,
            kCGImagePropertyDPIHeight: dpi,
        ]
        for (key, value) in extraProperties {
            properties[key] = value
        }
        CGImageDestinationAddImage(destination, image.cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw NoteExportError.imageEncodingFailed
        }
        return data as Data
    }

    @MainActor
    private static func renderInCurrentAppearance(
        _ document: NoteImageDocument,
        font: NSFont,
        theme: ColorTheme,
        appearance: NSAppearance,
        configuration: Configuration
    ) throws -> RenderedNoteImage {
        let palette = theme.palette
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let scale = max(1, configuration.scale)
        let totalWidth = ceil(configuration.cardWidth)
        let innerCardWidth = totalWidth - 2 * outerPadding

        // 1. Measure title header
        let titleFont = makeTitleFont(for: font)
        let titleParagraph = NSMutableParagraphStyle()
        titleParagraph.lineBreakMode = .byWordWrapping
        titleParagraph.lineSpacing = 2
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: titleFont,
            .foregroundColor: palette.emphasis,
            .paragraphStyle: titleParagraph,
        ]
        let titleStorage = NSTextStorage(string: document.title, attributes: titleAttributes)
        let titleLayout = NSLayoutManager()
        let titleMaxWidth = innerCardWidth - 2 * headerHorizontalPadding
        let titleContainer = NSTextContainer(size: NSSize(width: titleMaxWidth, height: .greatestFiniteMagnitude))
        titleContainer.lineFragmentPadding = 0
        titleStorage.addLayoutManager(titleLayout)
        titleLayout.addTextContainer(titleContainer)
        titleLayout.ensureLayout(for: titleContainer)
        let titleUsedRect = titleLayout.usedRect(for: titleContainer)
        let titleTextHeight = max(ceil(titleUsedRect.height), ceil(titleLayout.defaultLineHeight(for: titleFont)))
        let headerHeight = headerTopPadding + titleTextHeight + headerBottomPadding

        // 2. Compute column widths
        let lineNumberFont = makeLineNumberFont(for: font)
        let maxLineNumber = document.lines.last?.number ?? 1
        let digits = max(2, String(maxLineNumber).count)
        let digitWidth = ("0" as NSString).size(withAttributes: [.font: lineNumberFont]).width
        let lineNumberColumnWidth = ceil(lineNumberLeftPadding + CGFloat(digits) * digitWidth)

        let maxResultTextWidth = document.lines.compactMap(\.result).reduce(CGFloat(0)) { widest, text in
            max(widest, ceil((text as NSString).size(withAttributes: [.font: font]).width))
        }
        let minResultsWidth = max(144, floor(innerCardWidth * 0.25))
        let maxResultsWidth = floor(innerCardWidth * 0.42)
        let minSourceWidth: CGFloat = 180
        let availableForResults = max(
            minResultsWidth,
            innerCardWidth - lineNumberColumnWidth - lineNumberToSourceGap - sourceRightPadding - minSourceWidth
        )
        let clampedMaxResults = min(maxResultsWidth, availableForResults)
        let desiredResultsWidth = ceil(maxResultTextWidth + 2 * resultHorizontalInset)
        let resultsColumnWidth = min(max(desiredResultsWidth, minResultsWidth), clampedMaxResults)

        let cardX = outerPadding
        let dividerX = cardX + innerCardWidth - resultsColumnWidth
        let sourceX = cardX + lineNumberColumnWidth + lineNumberToSourceGap
        let sourceWidth = max(60, dividerX - sourceRightPadding - sourceX)

        // 3. Build and measure body TextKit 1 layout
        let bodyParagraph = NSMutableParagraphStyle()
        bodyParagraph.lineBreakMode = .byWordWrapping
        bodyParagraph.lineSpacing = bodyLineSpacing

        let bodyBaseAttributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: palette.text,
            .paragraphStyle: bodyParagraph,
        ]

        let joinedText = document.lines.map(\.source).joined(separator: "\n")
        let bodyStorage = NSTextStorage(string: joinedText, attributes: bodyBaseAttributes)

        var lineStartOffsets: [Int] = []
        lineStartOffsets.reserveCapacity(document.lines.count)
        var runningUTF16 = 0
        bodyStorage.beginEditing()
        for (index, line) in document.lines.enumerated() {
            lineStartOffsets.append(runningUTF16)
            for highlight in line.highlights {
                let shifted = NSRange(location: runningUTF16 + highlight.range.location, length: highlight.range.length)
                guard NSMaxRange(shifted) <= bodyStorage.length else { continue }
                let color = EditorPresentation.Highlight(range: shifted, kind: highlight.kind).color(in: palette)
                bodyStorage.addAttribute(.foregroundColor, value: color, range: shifted)
                if highlight.kind == .reference {
                    bodyStorage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: shifted)
                }
            }
            runningUTF16 += line.source.utf16.count
            if index + 1 < document.lines.count {
                runningUTF16 += 1 // "\n"
            }
        }
        bodyStorage.endEditing()

        let bodyLayout = NSLayoutManager()
        let bodyContainer = NSTextContainer(size: NSSize(width: sourceWidth, height: .greatestFiniteMagnitude))
        bodyContainer.lineFragmentPadding = 0
        bodyStorage.addLayoutManager(bodyLayout)
        bodyLayout.addTextContainer(bodyContainer)
        bodyLayout.ensureLayout(for: bodyContainer)

        let defaultLineHeight = ceil(bodyLayout.defaultLineHeight(for: font))
        let bodyUsedHeight: CGFloat
        if joinedText.isEmpty {
            bodyUsedHeight = defaultLineHeight
        } else {
            let usedRect = bodyLayout.usedRect(for: bodyContainer)
            var bottom = usedRect.maxY
            if bodyLayout.extraLineFragmentTextContainer != nil {
                bottom = max(bottom, bodyLayout.extraLineFragmentRect.maxY)
            }
            bodyUsedHeight = max(defaultLineHeight, ceil(bottom))
        }

        let bodyHeight = bodyTopPadding + bodyUsedHeight + bodyBottomPadding
        let cardHeight = headerHeight + bodyHeight
        let totalHeight = ceil(outerPadding + cardHeight + outerPadding)

        let pixelWidth = Int(ceil(totalWidth * scale))
        let pixelHeight = Int(ceil(totalHeight * scale))
        guard pixelHeight <= configuration.maxPixelHeight else {
            throw NoteExportError.imageTooTall(
                pixelHeight: pixelHeight,
                maxPixelHeight: configuration.maxPixelHeight,
                isSelection: document.isSelection
            )
        }

        // 4. Create 2x sRGB bitmap context and draw
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let cgContext = CGContext(
                  data: nil,
                  width: pixelWidth,
                  height: pixelHeight,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            throw NoteExportError.imageEncodingFailed
        }

        cgContext.interpolationQuality = .high
        cgContext.setAllowsAntialiasing(true)
        cgContext.setShouldAntialias(true)
        cgContext.setAllowsFontSmoothing(true)
        cgContext.setShouldSmoothFonts(true)
        cgContext.scaleBy(x: scale, y: scale)
        // Flip to top-left origin so TextKit 1 draws right-side up.
        cgContext.translateBy(x: 0, y: totalHeight)
        cgContext.scaleBy(x: 1, y: -1)

        let cardRect = NSRect(x: cardX, y: outerPadding, width: innerCardWidth, height: cardHeight)
        let headerRect = NSRect(x: cardX, y: cardRect.minY, width: innerCardWidth, height: headerHeight)
        let bodyRect = NSRect(x: cardX, y: headerRect.maxY, width: innerCardWidth, height: bodyHeight)

        let nsContext = NSGraphicsContext(cgContext: cgContext, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsContext
        defer { NSGraphicsContext.restoreGraphicsState() }

        // Solid opaque outer theme backdrop (never transparent corners in chat bubbles).
        // For the Default theme, AppKit's windowBackgroundColor resolves equal to textBackgroundColor
        // offscreen, so use a subtle neutral window surface that frames the rounded card clearly.
        let canvasRect = NSRect(x: 0, y: 0, width: totalWidth, height: totalHeight)
        let outerBackground: NSColor
        if theme == .standard {
            outerBackground = isDark
                ? NSColor(srgbRed: 0.165, green: 0.165, blue: 0.173, alpha: 1)
                : NSColor(srgbRed: 0.941, green: 0.945, blue: 0.953, alpha: 1)
        } else {
            outerBackground = palette.windowBackground
        }
        (isDark ? NSColor(srgbRed: 0.12, green: 0.12, blue: 0.12, alpha: 1) : NSColor.white).setFill()
        canvasRect.fill()
        outerBackground.setFill()
        canvasRect.fill()

        // Inner rounded card
        let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: cardCornerRadius, yRadius: cardCornerRadius)
        NSGraphicsContext.saveGraphicsState()
        cardPath.addClip()

        palette.editorBackground.setFill()
        cardRect.fill()

        let resultsBgRect = NSRect(x: dividerX, y: bodyRect.minY, width: resultsColumnWidth, height: bodyRect.height)
        palette.resultsBackground.setFill()
        resultsBgRect.fill()

        // Header title
        let titleGlyphRange = titleLayout.glyphRange(for: titleContainer)
        let titleOrigin = NSPoint(x: headerRect.minX + headerHorizontalPadding, y: headerRect.minY + headerTopPadding)
        titleLayout.drawGlyphs(forGlyphRange: titleGlyphRange, at: titleOrigin)

        // Hairline dividers (1 physical pixel at 2x)
        let hairline = 1.0 / scale
        palette.divider.setFill()
        NSRect(x: cardRect.minX, y: bodyRect.minY, width: cardRect.width, height: hairline).fill()
        NSRect(x: dividerX, y: bodyRect.minY, width: hairline, height: bodyRect.height).fill()

        // Body text glyphs
        let bodyTextOrigin = NSPoint(x: sourceX, y: bodyRect.minY + bodyTopPadding)
        let bodyGlyphRange = bodyLayout.glyphRange(for: bodyContainer)
        if bodyGlyphRange.length > 0 {
            bodyLayout.drawBackground(forGlyphRange: bodyGlyphRange, at: bodyTextOrigin)
            bodyLayout.drawGlyphs(forGlyphRange: bodyGlyphRange, at: bodyTextOrigin)
        }

        // Line numbers and results aligned to each logical line's first visual row
        let nsJoined = joinedText as NSString
        let controls = CharacterSet.controlCharacters.union(.newlines)
        let emptyBaseline = bodyLayout.defaultBaselineOffset(for: font)
        let lineNumberRightX = cardRect.minX + lineNumberColumnWidth
        let resultColor = palette.result ?? palette.text
        let resultX = dividerX + resultHorizontalInset
        let resultLabelWidth = max(20, resultsColumnWidth - 2 * resultHorizontalInset)

        let resultParagraph = NSMutableParagraphStyle()
        resultParagraph.alignment = .right
        resultParagraph.lineBreakMode = .byTruncatingTail

        for (index, line) in document.lines.enumerated() {
            let offset = lineStartOffsets[index]
            let rowBaselineY: CGFloat
            let rowTopY: CGFloat
            let rowHeight: CGFloat

            if joinedText.isEmpty {
                rowTopY = bodyTextOrigin.y
                rowHeight = defaultLineHeight
                rowBaselineY = bodyTextOrigin.y + emptyBaseline
            } else if offset >= nsJoined.length {
                if bodyLayout.extraLineFragmentTextContainer != nil {
                    let extra = bodyLayout.extraLineFragmentRect
                    rowTopY = bodyTextOrigin.y + extra.minY
                    rowHeight = extra.height
                    rowBaselineY = bodyTextOrigin.y + extra.minY + emptyBaseline
                } else {
                    rowTopY = bodyTextOrigin.y + bodyUsedHeight - defaultLineHeight
                    rowHeight = defaultLineHeight
                    rowBaselineY = rowTopY + emptyBaseline
                }
            } else {
                let glyph = bodyLayout.glyphIndexForCharacter(at: offset)
                let fragment = bodyLayout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
                let isControl = Unicode.Scalar(nsJoined.character(at: offset)).map { controls.contains($0) } ?? false
                let baselineOffset = isControl ? emptyBaseline : bodyLayout.location(forGlyphAt: glyph).y
                rowTopY = bodyTextOrigin.y + fragment.minY
                rowHeight = fragment.height
                rowBaselineY = bodyTextOrigin.y + fragment.minY + baselineOffset
            }

            // Line number (no caret highlight in exported card)
            let numberAttributed = NSAttributedString(
                string: String(line.number),
                attributes: [
                    .font: lineNumberFont,
                    .foregroundColor: palette.dimmed,
                ]
            )
            let numberWidth = numberAttributed.size().width
            numberAttributed.draw(with: NSRect(x: lineNumberRightX - numberWidth, y: rowBaselineY, width: 0, height: 0))

            // Result on the first visual row of this line
            if let resultText = line.result, !resultText.isEmpty {
                let fitted = fittedResultFont(font, for: resultText, width: resultLabelWidth)
                let resultBaselineOffset = bodyLayout.defaultBaselineOffset(for: fitted)
                let drawY = fitted == font ? rowTopY : (rowBaselineY - resultBaselineOffset)
                let drawHeight = max(rowHeight, ceil(bodyLayout.defaultLineHeight(for: fitted)) + 2)
                let resultAttributed = NSAttributedString(
                    string: resultText,
                    attributes: [
                        .font: fitted,
                        .foregroundColor: resultColor,
                        .paragraphStyle: resultParagraph,
                    ]
                )
                resultAttributed.draw(
                    with: NSRect(x: resultX, y: drawY, width: resultLabelWidth, height: drawHeight),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
                )
            }
        }

        NSGraphicsContext.restoreGraphicsState()

        // Crisp card border
        let borderInset = hairline / 2
        let borderPath = NSBezierPath(
            roundedRect: cardRect.insetBy(dx: borderInset, dy: borderInset),
            xRadius: cardCornerRadius - borderInset,
            yRadius: cardCornerRadius - borderInset
        )
        borderPath.lineWidth = hairline
        let borderColor = theme == .standard
            ? NSColor(white: isDark ? 1 : 0, alpha: isDark ? 0.14 : 0.12)
            : palette.divider
        borderColor.setStroke()
        borderPath.stroke()

        guard let cgImage = cgContext.makeImage() else {
            throw NoteExportError.imageEncodingFailed
        }

        let metrics = RenderedNoteImage.LayoutMetrics(
            cardRect: cardRect,
            headerRect: headerRect,
            bodyRect: bodyRect,
            lineNumberColumnX: cardRect.minX,
            lineNumberColumnWidth: lineNumberColumnWidth,
            sourceColumnX: sourceX,
            sourceColumnWidth: sourceWidth,
            dividerX: dividerX,
            resultsColumnX: dividerX,
            resultsColumnWidth: resultsColumnWidth
        )

        return RenderedNoteImage(
            cgImage: cgImage,
            pointSize: CGSize(width: totalWidth, height: totalHeight),
            scale: scale,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            document: document,
            layoutMetrics: metrics
        )
    }

    private static func makeTitleFont(for editorFont: NSFont) -> NSFont {
        let size = min(max(15, editorFont.pointSize + 1), 20)
        let base = NSFont.systemFont(ofSize: size, weight: .semibold)
        return base.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: size) } ?? base
    }

    private static func makeLineNumberFont(for editorFont: NSFont) -> NSFont {
        let size = min(max(9, (editorFont.pointSize * 0.72).rounded()), 16)
        return .monospacedDigitSystemFont(ofSize: size, weight: .regular)
    }

    private static func fittedResultFont(_ font: NSFont, for text: String, width: CGFloat) -> NSFont {
        let textWidth = ceil((text as NSString).size(withAttributes: [.font: font]).width)
        guard textWidth > width, width > 0 else { return font }
        let readableSize = max(min(12, font.pointSize), font.pointSize * 0.8)
        return NSFont(descriptor: font.fontDescriptor, size: max(readableSize, font.pointSize * width / textWidth)) ?? font
    }
}
