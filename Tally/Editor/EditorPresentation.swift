import AppKit
import TallyEngine

struct EditorPresentation: Equatable, Sendable {
    struct Result: Equatable, Sendable {
        let lineOffset: Int
        let text: String
    }

    struct Highlight: Equatable, Sendable {
        let range: NSRange
        let kind: Token.Kind

        var color: NSColor {
            switch kind {
            case .number, .date: .systemBlue
            case .operator, .delimiter: .secondaryLabelColor
            case .keyword: .systemPurple
            case .unit, .currency, .timeZone: .systemTeal
            case .comment: .secondaryLabelColor
            case .header, .identifier: .labelColor
            case .invalid: .systemRed
            }
        }
    }

    let results: [Result]
    let highlights: [Highlight]

    static let empty = EditorPresentation(results: [], highlights: [])

    /// Moves results and colors with their text after an edit that replaced `oldRange` in the
    /// previous text with `newLength` characters, so unchanged lines keep both until the next
    /// evaluation. `isLineStart` answers for offsets in the edited text.
    func adjusted(replacing oldRange: NSRange, newLength: Int, isLineStart: (Int) -> Bool) -> EditorPresentation {
        let oldEnd = NSMaxRange(oldRange)
        let delta = newLength - oldRange.length

        let results = self.results.compactMap { result -> Result? in
            Self.adjustedLineOffset(result.lineOffset, replacing: oldRange, newLength: newLength, isLineStart: isLineStart)
                .map { Result(lineOffset: $0, text: result.text) }
        }
        let highlights = self.highlights.compactMap { highlight -> Highlight? in
            if NSMaxRange(highlight.range) <= oldRange.location { return highlight }
            guard highlight.range.location >= oldEnd else { return nil }
            return Highlight(
                range: NSRange(location: highlight.range.location + delta, length: highlight.range.length),
                kind: highlight.kind
            )
        }
        return EditorPresentation(results: results, highlights: highlights)
    }

    /// Where a line that started at `offset` starts after the edit, or nil when the edit removed its start.
    static func adjustedLineOffset(
        _ offset: Int, replacing oldRange: NSRange, newLength: Int, isLineStart: (Int) -> Bool
    ) -> Int? {
        if offset < oldRange.location { return offset }
        // A line after the edit moves with it while it still starts a line.
        let moved = offset + newLength - oldRange.length
        if offset >= NSMaxRange(oldRange), isLineStart(moved) { return moved }
        // The edited line keeps its last value in place until evaluation replaces it.
        if offset == oldRange.location { return offset }
        return nil
    }

    private init(results: [Result], highlights: [Highlight]) {
        self.results = results
        self.highlights = highlights
    }

    init(results: [LineResult], formatter: any ValueFormatting, locale: Locale) throws {
        var formatted: [Result] = []
        var highlights: [Highlight] = []

        for result in results {
            try Task.checkCancellation()
            if case let .value(value) = result.kind {
                let text = formatter.format(value, locale: locale)
                if !text.isEmpty {
                    formatted.append(Result(lineOffset: result.line.utf16Offset, text: text))
                }
            }

            let lineLength = result.line.text.utf16.count
            for token in result.tokens {
                let range = token.range
                guard range.location >= 0, range.location <= lineLength,
                      range.length > 0, range.length <= lineLength - range.location else { continue }
                let documentRange = result.line.documentRange(for: range)
                highlights.append(Highlight(
                    range: NSRange(location: documentRange.location, length: documentRange.length),
                    kind: token.kind
                ))
            }
        }

        self.init(results: formatted, highlights: highlights)
    }
}
