import AppKit
import Foundation
import SwiftUI
import TallyEngine
import UniformTypeIdentifiers

enum NoteExportFormat: String, CaseIterable, Equatable, Sendable {
    case plainText
    case markdown

    var fileExtension: String {
        switch self {
        case .plainText: "txt"
        case .markdown: "md"
        }
    }

    var contentType: UTType {
        switch self {
        case .plainText: .plainText
        case .markdown: UTType(filenameExtension: "md") ?? .plainText
        }
    }

    var copyActionTitle: String {
        switch self {
        case .plainText: "Copy with Results (Plain Text)"
        case .markdown: "Copy with Results (Markdown)"
        }
    }

    var exportActionTitle: String {
        switch self {
        case .plainText: "Export as Plain Text…"
        case .markdown: "Export as Markdown…"
        }
    }

    var savePanelTitle: String {
        switch self {
        case .plainText: "Export as Plain Text"
        case .markdown: "Export as Markdown"
        }
    }

    var copiedStatusMessage: String {
        switch self {
        case .plainText: "Copied plain text"
        case .markdown: "Copied Markdown"
        }
    }
}

struct NoteExportSnapshot: Equatable, Sendable {
    let noteID: UUID
    let title: String
    let text: String
    let locale: Locale
}

struct NoteExportLine: Equatable, Sendable {
    let number: Int
    let source: String
    let result: String?
}

struct NoteExportDocument: Equatable, Sendable {
    let title: String
    let lines: [NoteExportLine]
}

struct NoteExportStatus: Equatable, Sendable {
    let message: String
    let symbol: String
}

enum NoteExportError: LocalizedError, Equatable, Sendable {
    case noSelectedNote
    case resultsPending
    case inconsistentEvaluation
    case evaluationFailed(String)
    case clipboardUnavailable
    case writeFailed(String)
    case imageTooTall(pixelHeight: Int, maxPixelHeight: Int, isSelection: Bool)
    /// The image would fit without its transfer QR codes.
    case transferCodesTooTall(pixelHeight: Int, maxPixelHeight: Int)
    case imageEncodingFailed

    var errorDescription: String? {
        switch self {
        case .noSelectedNote:
            "There is no open notepad to export."
        case .resultsPending:
            "Results are still preparing. Try again in a moment."
        case .inconsistentEvaluation:
            "Results didn’t match the current notepad lines. Nothing was exported."
        case .evaluationFailed(let message):
            message
        case .clipboardUnavailable:
            "Couldn’t write to the clipboard."
        case .writeFailed(let message):
            message
        case .imageTooTall(let pixelHeight, let maxPixelHeight, let isSelection):
            if isSelection {
                "The selected lines are too long for a single image (\(pixelHeight) px tall; maximum is \(maxPixelHeight) px). Select fewer lines and try again."
            } else {
                "This notepad is too long for a single image (\(pixelHeight) px tall; maximum is \(maxPixelHeight) px). Select fewer lines and try again."
            }
        case .transferCodesTooTall(let pixelHeight, let maxPixelHeight):
            "The transfer QR codes make this image too tall (\(pixelHeight) px; maximum is \(maxPixelHeight) px). Turn them off in Settings → Transfers, or split the group into smaller ones."
        case .imageEncodingFailed:
            "Couldn’t render the notepad image."
        }
    }
}

enum NoteExportFileNaming {
    private static let maxBaseUTF8Bytes = 180

    static func suggestedFileName(for title: String, format: NoteExportFormat) -> String {
        let base = sanitizedBaseName(from: title, strippingExtension: format.fileExtension)
        return "\(base).\(format.fileExtension)"
    }

    static func suggestedPNGFileName(for title: String) -> String {
        let base = sanitizedBaseName(from: title, strippingExtension: "png")
        return "\(base).png"
    }

    @MainActor
    static func configureSavePanel(_ panel: NSSavePanel, title: String, format: NoteExportFormat) {
        panel.title = format.savePanelTitle
        panel.prompt = "Export"
        panel.allowedContentTypes = [format.contentType]
        panel.allowsOtherFileTypes = false
        panel.isExtensionHidden = false
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = suggestedFileName(for: title, format: format)
    }

    @MainActor
    static func configurePNGSavePanel(_ panel: NSSavePanel, title: String) {
        panel.title = "Export as PNG"
        panel.prompt = "Export"
        panel.allowedContentTypes = [.png]
        panel.allowsOtherFileTypes = false
        panel.isExtensionHidden = false
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = suggestedPNGFileName(for: title)
    }

    private static func sanitizedBaseName(from rawTitle: String, strippingExtension ext: String) -> String {
        var cleaned = ""
        cleaned.reserveCapacity(rawTitle.count)
        let controls = CharacterSet.controlCharacters.union(.newlines)
        var lastWasSpace = false

        for scalar in rawTitle.unicodeScalars {
            if scalar == "/" || scalar == ":" {
                cleaned.append("-")
                lastWasSpace = false
            } else if controls.contains(scalar) || scalar == " " || scalar == "\t" {
                if !lastWasSpace {
                    cleaned.append(" ")
                    lastWasSpace = true
                }
            } else {
                cleaned.unicodeScalars.append(scalar)
                lastWasSpace = false
            }
        }

        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)

        // Never suggest hidden dotfiles or relative path traversals like ".".
        while cleaned.hasPrefix(".") {
            cleaned.removeFirst()
            cleaned = cleaned.trimmingCharacters(in: .whitespaces)
        }

        let suffix = ".\(ext)"
        if cleaned.count > suffix.count,
           cleaned.range(of: suffix, options: [.anchored, .backwards, .caseInsensitive]) != nil {
            cleaned.removeLast(suffix.count)
            cleaned = cleaned.trimmingCharacters(in: .whitespaces)
        }

        if cleaned.utf8.count > maxBaseUTF8Bytes {
            var truncated = ""
            var byteCount = 0
            for ch in cleaned {
                let chBytes = ch.utf8.count
                if byteCount + chBytes > maxBaseUTF8Bytes { break }
                truncated.append(ch)
                byteCount += chBytes
            }
            cleaned = truncated.trimmingCharacters(in: .whitespaces)
        }

        if cleaned.isEmpty || cleaned == "." || cleaned == ".." {
            return "Untitled"
        }
        return cleaned
    }
}

enum NoteExporter {
    static let plainTextSeparator = "  →  "

    static func evaluate(snapshot: NoteExportSnapshot, services: TallyEditor.Services) throws -> NoteExportDocument {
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

        var lines: [NoteExportLine] = []
        lines.reserveCapacity(sourceLines.count)

        for (sourceLine, lineResult) in zip(sourceLines, lineResults) {
            guard lineResult.line == sourceLine else {
                throw NoteExportError.inconsistentEvaluation
            }
            let text = lineResult.formatted(with: services.formatter, locale: snapshot.locale)
            let formatted: String? = text.isEmpty ? nil : text
            lines.append(NoteExportLine(number: sourceLine.number + 1, source: sourceLine.text, result: formatted))
        }

        return NoteExportDocument(title: snapshot.title, lines: lines)
    }

    static func render(_ document: NoteExportDocument, format: NoteExportFormat) -> String {
        switch format {
        case .plainText:
            renderPlainText(document)
        case .markdown:
            renderMarkdown(document)
        }
    }

    static func export(
        snapshot: NoteExportSnapshot,
        services: TallyEditor.Services,
        format: NoteExportFormat
    ) throws -> String {
        let document = try evaluate(snapshot: snapshot, services: services)
        return render(document, format: format)
    }

    private static func renderPlainText(_ document: NoteExportDocument) -> String {
        if isEmptyDocument(document) { return "" }

        var rendered: [String] = []
        rendered.reserveCapacity(document.lines.count)
        for line in document.lines {
            if let result = line.result {
                rendered.append("\(line.source)\(plainTextSeparator)\(result)")
            } else {
                rendered.append(line.source)
            }
        }
        return rendered.joined(separator: "\n")
    }

    private static func renderMarkdown(_ document: NoteExportDocument) -> String {
        let heading = "# \(markdownHeadingText(document.title))"
        if isEmptyDocument(document) { return heading }

        var rows: [String] = []
        rows.reserveCapacity(document.lines.count + 4)
        rows.append(heading)
        rows.append("")
        rows.append("| Line | Result |")
        rows.append("| --- | ---: |")

        for line in document.lines {
            let sourceCell: String
            if line.source.trimmingCharacters(in: .whitespaces).isEmpty && line.result == nil {
                sourceCell = ""
            } else if line.source.contains(#"\|"#) {
                // GFM table cell scanning treats `\\|` as an unescaped pipe even inside code spans,
                // whereas plain escaped text turns any `k` backslashes before `|` into `2k + 1` (odd).
                sourceCell = markdownEscapedText(line.source)
            } else {
                sourceCell = markdownCodeSpanCell(line.source)
            }
            let resultCell = line.result.map(markdownEscapedText) ?? ""
            switch (sourceCell.isEmpty, resultCell.isEmpty) {
            case (false, false): rows.append("| \(sourceCell) | \(resultCell) |")
            case (false, true): rows.append("| \(sourceCell) | |")
            case (true, false): rows.append("| | \(resultCell) |")
            case (true, true): rows.append("| | |")
            }
        }
        return rows.joined(separator: "\n")
    }

    private static func isEmptyDocument(_ document: NoteExportDocument) -> Bool {
        document.lines.count == 1 && document.lines[0].source.isEmpty && document.lines[0].result == nil
    }

    private static func markdownHeadingText(_ rawTitle: String) -> String {
        let singleLine = rawTitle
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let normalized = singleLine.isEmpty ? "Untitled" : singleLine
        return markdownEscapedText(normalized).replacingOccurrences(of: "#", with: "\\#")
    }

    /// Formats a non-empty GFM table cell as a CommonMark inline code span, escaping pipes for GFM
    /// table cell boundaries and choosing a backtick fence longer than any run in the text.
    private static func markdownCodeSpanCell(_ raw: String) -> String {
        let pipeEscaped = raw.replacingOccurrences(of: "|", with: #"\|"#)
        var maxRun = 0
        var currentRun = 0
        for ch in pipeEscaped {
            if ch == "`" {
                currentRun += 1
                if currentRun > maxRun { maxRun = currentRun }
            } else {
                currentRun = 0
            }
        }
        let fence = String(repeating: "`", count: maxRun + 1)
        let startsWithSpace = pipeEscaped.first == " "
        let endsWithSpace = pipeEscaped.last == " "
        let needsPadding = pipeEscaped.first == "`"
            || pipeEscaped.last == "`"
            || (startsWithSpace && endsWithSpace && pipeEscaped.contains { $0 != " " })
        if needsPadding {
            return "\(fence) \(pipeEscaped) \(fence)"
        }
        return "\(fence)\(pipeEscaped)\(fence)"
    }

    /// Escapes Markdown syntax punctuation for plain text in headings and table cells while leaving
    /// Unicode letters, numbers, currency symbols, and emoji intact.
    private static func markdownEscapedText(_ raw: String) -> String {
        var escaped = ""
        escaped.reserveCapacity(raw.count)
        for ch in raw {
            switch ch {
            case "\\", "`", "*", "_", "{", "}", "[", "]", "<", ">", "|", "~":
                escaped.append("\\")
                escaped.append(ch)
            default:
                escaped.append(ch)
            }
        }
        return escaped
    }
}

struct NoteExportIO {
    var pasteboard: @MainActor () -> NSPasteboard
    var chooseDestination: @MainActor (_ title: String, _ format: NoteExportFormat) -> URL?
    var choosePNGDestination: @MainActor (_ title: String) -> URL?
    var writeData: (_ data: Data, _ url: URL) throws -> Void
    var presentError: @MainActor (_ title: String, _ message: String) -> Void
    var locale: @MainActor () -> Locale
    var appearance: @MainActor () -> NSAppearance?
    var imageConfiguration: NoteImageRenderer.Configuration
    /// How long the footer says what was copied or exported.
    var statusLifetime: Duration = .seconds(2.5)

    init(
        pasteboard: @escaping @MainActor () -> NSPasteboard,
        chooseDestination: @escaping @MainActor (_ title: String, _ format: NoteExportFormat) -> URL?,
        choosePNGDestination: (@MainActor (_ title: String) -> URL?)? = nil,
        writeData: @escaping (_ data: Data, _ url: URL) throws -> Void,
        presentError: @escaping @MainActor (_ title: String, _ message: String) -> Void,
        locale: @escaping @MainActor () -> Locale,
        appearance: @escaping @MainActor () -> NSAppearance? = { nil },
        imageConfiguration: NoteImageRenderer.Configuration = NoteImageRenderer.Configuration()
    ) {
        self.pasteboard = pasteboard
        self.chooseDestination = chooseDestination
        self.choosePNGDestination = choosePNGDestination ?? { title in
            let panel = NSSavePanel()
            NoteExportFileNaming.configurePNGSavePanel(panel, title: title)
            return panel.runModal() == .OK ? panel.url : nil
        }
        self.writeData = writeData
        self.presentError = presentError
        self.locale = locale
        self.appearance = appearance
        self.imageConfiguration = imageConfiguration
    }

    static let live = NoteExportIO(
        pasteboard: { .general },
        chooseDestination: { title, format in
            let panel = NSSavePanel()
            NoteExportFileNaming.configureSavePanel(panel, title: title, format: format)
            return panel.runModal() == .OK ? panel.url : nil
        },
        choosePNGDestination: { title in
            let panel = NSSavePanel()
            NoteExportFileNaming.configurePNGSavePanel(panel, title: title)
            return panel.runModal() == .OK ? panel.url : nil
        },
        writeData: { data, url in
            try data.write(to: url, options: .atomic)
        },
        presentError: { title, message in
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = title
            alert.informativeText = message
            alert.runModal()
        },
        locale: { .current }
    )
}

/// Shared copy/export menu items for the full window toolbar and quick notepad More Actions menu.
struct NoteExportMenuItems: View {
    let workspace: TallyWorkspace

    var body: some View {
        Button(NoteExportFormat.plainText.copyActionTitle) {
            workspace.copyCurrentNote(format: .plainText)
        }
        Button(NoteExportFormat.markdown.copyActionTitle) {
            workspace.copyCurrentNote(format: .markdown)
        }
        Button(workspace.copyImageActionTitle) {
            workspace.copyCurrentNoteAsImage()
        }
        Divider()
        Button(NoteExportFormat.plainText.exportActionTitle) {
            workspace.exportCurrentNote(format: .plainText)
        }
        Button(NoteExportFormat.markdown.exportActionTitle) {
            workspace.exportCurrentNote(format: .markdown)
        }
        Button(workspace.exportPNGActionTitle) {
            workspace.exportCurrentNoteAsPNG()
        }
    }
}

/// Compact toolbar menu button to copy or export the current notepad with results.
struct NoteExportToolbarButton: View {
    let workspace: TallyWorkspace

    var body: some View {
        Menu {
            NoteExportMenuItems(workspace: workspace)
        } label: {
            Label("Copy or Export", systemImage: "square.and.arrow.up")
        }
        .menuIndicator(.hidden)
        .disabled(!workspace.canExportCurrentNote)
        .help("Copy or Export Notepad with Results")
        .accessibilityLabel("Copy or Export Notepad with Results")
    }
}
