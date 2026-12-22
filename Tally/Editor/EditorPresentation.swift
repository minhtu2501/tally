import AppKit
import TallyEngine

struct EditorPresentation: Equatable, Sendable {
    struct Result: Equatable, Sendable {
        let lineOffset: Int
        let text: String
        /// Where the stock and gold prices on the line come from, shown on hover.
        var detail: String? = nil
        /// A settle-up line's transfers, which may go on separate rows; empty for every other result.
        var transfers: [String] = []
        /// The amount in words of a line that ends in `bằng chữ`; its words may go on separate rows too.
        var isInWords = false
        /// What the line adds to the sum of a selection: its number, percentage, quantity or money.
        var value: Value? = nil
        /// The line adds up other lines, so a selection's sum leaves it out.
        var isAggregate = false
        var isMarketDerived = false

        var mayTakeRows: Bool { isInWords || !transfers.isEmpty }
        /// What may go on separate rows; empty for a result that stays on one.
        var rowParts: [String] { isInWords ? text.components(separatedBy: " ") : transfers }

        func moved(to lineOffset: Int) -> Result {
            Result(lineOffset: lineOffset, text: text, detail: detail, transfers: transfers, isInWords: isInWords, value: value,
                   isAggregate: isAggregate, isMarketDerived: isMarketDerived)
        }
    }

    struct Highlight: Equatable, Sendable {
        let range: NSRange
        let kind: Token.Kind

        func color(in palette: ThemePalette) -> NSColor {
            switch kind {
            case .number, .date: palette.number
            case .operator, .delimiter, .comment: palette.dimmed
            case .keyword, .reference: palette.keyword
            case .unit, .currency, .timeZone, .tag: palette.unit
            case .header, .identifier: palette.emphasis
            case .invalid: palette.error
            }
        }
    }

    /// `line3` in the text, with what hovering over it shows.
    struct Reference: Equatable, Sendable {
        let range: NSRange
        let help: String
    }

    let results: [Result]
    let highlights: [Highlight]
    let references: [Reference]
    /// Lines that are empty for a reason worth showing on hover.
    let explanations: [Result]

    static let empty = EditorPresentation(results: [], highlights: [], references: [], explanations: [])

    /// The text covered by highlights that differ, or nil when they are all the same.
    static func changedRange(from old: [Highlight], to new: [Highlight]) -> NSRange? {
        var start = 0
        while start < old.count, start < new.count, old[start] == new[start] { start += 1 }
        var oldEnd = old.count, newEnd = new.count
        while oldEnd > start, newEnd > start, old[oldEnd - 1] == new[newEnd - 1] {
            oldEnd -= 1
            newEnd -= 1
        }
        return NSRange.union((old[start..<oldEnd] + new[start..<newEnd]).map(\.range))
    }

    /// Moves results and colors with their text after an edit that replaced `oldRange` in the
    /// previous text with `newLength` characters, so unchanged lines keep both until the next
    /// evaluation. `isLineStart` answers for offsets in the edited text.
    func adjusted(replacing oldRange: NSRange, newLength: Int, isLineStart: (Int) -> Bool) -> EditorPresentation {
        let oldEnd = NSMaxRange(oldRange)
        let delta = newLength - oldRange.length

        func moved(_ result: Result) -> Result? {
            Self.adjustedLineOffset(result.lineOffset, replacing: oldRange, newLength: newLength, isLineStart: isLineStart)
                .map { result.moved(to: $0) }
        }
        func moved(_ range: NSRange) -> NSRange? {
            if NSMaxRange(range) <= oldRange.location { return range }
            return range.location >= oldEnd ? NSRange(location: range.location + delta, length: range.length) : nil
        }
        // When a deleted line's result meets the next line's, the next line keeps its own.
        func moved(_ results: [Result]) -> [Result] {
            results.reduce(into: []) { kept, result in
                guard let result = moved(result) else { return }
                if kept.last?.lineOffset == result.lineOffset { kept.removeLast() }
                kept.append(result)
            }
        }
        return EditorPresentation(
            results: moved(results),
            highlights: highlights.compactMap { highlight in
                moved(highlight.range).map { Highlight(range: $0, kind: highlight.kind) }
            },
            references: references.compactMap { reference in
                moved(reference.range).map { Reference(range: $0, help: reference.help) }
            },
            explanations: moved(explanations)
        )
    }

    /// Moves everything past small replacements inside lines, such as `line9` becoming `line10`,
    /// in one pass. A replaced reference keeps its color.
    func adjusted(for shift: TextShift) -> EditorPresentation {
        EditorPresentation(
            results: results.map { $0.moved(to: shift($0.lineOffset)) },
            highlights: highlights.map { Highlight(range: shift($0.range), kind: $0.kind) },
            references: references.map { Reference(range: shift($0.range), help: $0.help) },
            explanations: explanations.map { $0.moved(to: shift($0.lineOffset)) }
        )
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

    private init(results: [Result], highlights: [Highlight], references: [Reference], explanations: [Result]) {
        self.results = results
        self.highlights = highlights
        self.references = references
        self.explanations = explanations
    }

    init(results: [LineResult], formatter: any ValueFormatting, locale: Locale) throws {
        var formatted: [Result] = []
        var highlights: [Highlight] = []
        var references: [Reference] = []
        var explanations: [Result] = []

        for result in results {
            try Task.checkCancellation()
            let stocks = result.stocks.map { $0.explanation(locale: locale) } + result.gold.map { $0.explanation(locale: locale) }
            let parts = result.formattedParts(with: formatter, locale: locale)
            let text = parts.joined(separator: result.partSeparator)
            if !text.isEmpty {
                let settlement = result.settlement.map {
                    [$0.explanation(formatter: formatter, locale: locale, isMarketDerived: result.isMarketDerived)]
                } ?? []
                var number: [String] = []
                if let words = result.words {
                    // In the Number Format the results column uses, which may differ from the interface's.
                    number = [words.explanation(locale: formatter.numberLocale(for: locale))]
                } else if let reason = result.wordsUnavailable {
                    number = [reason]
                }
                let salary = result.salary.map { [$0.explanation(formatter: formatter, locale: locale)] } ?? []
                let details = settlement + salary + number + stocks + (result.lunar.map { [$0.detail(with: formatter, locale: locale)] } ?? [])
                let detail = details.isEmpty ? nil : details.joined(separator: "\n\n")
                // A date has a result but no amount to add.
                let value: Value? = switch result.kind {
                case .value(.date): nil
                case .value(let value): value
                default: nil
                }
                formatted.append(Result(
                    lineOffset: result.line.utf16Offset, text: text, detail: detail,
                    transfers: result.settlement == nil ? [] : parts,
                    isInWords: result.words != nil, value: value,
                    isAggregate: result.isAggregate, isMarketDerived: result.isMarketDerived
                ))
            }

            let reasons = (result.emptyReason.map { [$0] } ?? []) + stocks
            if text.isEmpty, !reasons.isEmpty {
                explanations.append(Result(lineOffset: result.line.utf16Offset, text: reasons.joined(separator: "\n\n")))
            }
            for reference in result.references {
                let line = result.line.number + 1
                var help = reference.emptyReason(on: line)
                if reference.target > 0, reference.target < line, case let .value(value) = results[reference.target - 1].kind {
                    let isMarketDerived = results[reference.target - 1].isMarketDerived
                    help = "Line \(reference.target): \(formatter.format(value, locale: locale, isMarketDerived: isMarketDerived))"
                }
                let range = result.line.documentRange(for: reference.range)
                references.append(Reference(range: NSRange(location: range.location, length: range.length), help: help))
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

        self.init(results: formatted, highlights: highlights, references: references, explanations: explanations)
    }
}

/// Where offsets end up after several separate replacements, given in text order.
struct TextShift {
    private let replacements: [(range: NSRange, delta: Int, newLocation: Int)]

    init(_ replacements: [(range: NSRange, text: String)]) {
        var total = 0
        self.replacements = replacements.map { replacement in
            let delta = replacement.text.utf16.count - replacement.range.length
            defer { total += delta }
            return (replacement.range, delta, replacement.range.location + total)
        }
    }

    /// The replaced ranges in the new text.
    var newRanges: [NSRange] {
        replacements.map { NSRange(location: $0.newLocation, length: $0.range.length + $0.delta) }
    }

    func callAsFunction(_ offset: Int) -> Int {
        // The last replacement that starts before the offset.
        var low = 0, high = replacements.count
        while low < high {
            let middle = (low + high) / 2
            if replacements[middle].range.location < offset { low = middle + 1 } else { high = middle }
        }
        guard low > 0 else { return offset }
        let last = replacements[low - 1]
        let newLength = last.range.length + last.delta
        let past = offset - NSMaxRange(last.range)
        return past >= 0 ? last.newLocation + newLength + past
            : last.newLocation + min(offset - last.range.location, newLength)
    }

    func callAsFunction(_ range: NSRange) -> NSRange {
        let start = self(range.location)
        return NSRange(location: start, length: self(NSMaxRange(range)) - start)
    }
}

extension NSRange {
    /// The smallest range that covers all of them, or nil when there are none.
    static func union(_ ranges: [NSRange]) -> NSRange? {
        ranges.first.map { ranges.reduce($0, NSUnionRange) }
    }
}
