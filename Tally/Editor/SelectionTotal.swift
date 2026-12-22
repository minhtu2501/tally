import AppKit
import TallyEngine

/// The count, sum and average of the lines a selection touches, shown below the editor.
struct SelectionTotal: Equatable, Sendable {
    enum Outcome: Equatable, Sendable {
        /// Formatted as the results column formats them.
        case totals(sum: String, average: String)
        /// An `avg` of these lines would be an error, but their `total` isn't. `averageReason` is short;
        /// `detail` is the engine's message.
        case sumOnly(sum: String, averageReason: String, detail: String)
        /// A `total` of these lines would be an error. `reason` is short; `detail` is the engine's message.
        case failure(reason: String, detail: String)
        /// Every line with a result is a total of other lines.
        case onlyTotals
    }

    /// A value the readout can copy.
    struct Copy: Equatable, Sendable {
        /// `sum` or `average`.
        let name: String
        let value: String
        var title: String { "Copy \(name.capitalized)" }
        /// What the readout shows before the value.
        var label: String { name == "sum" ? "Sum" : "Avg" }
    }

    /// One part of the readout: plain text, or a value that copies itself when clicked.
    enum Piece: Equatable, Sendable {
        case text(String)
        case copy(Copy)

        var text: String {
            switch self {
            case .text(let text): text
            case .copy(let copy): "\(copy.label) \(copy.value)"
            }
        }
    }

    /// Lines that count.
    let count: Int
    /// Totals, averages, tag totals and settle-up lines that were selected but not counted.
    let leftOut: Int
    let outcome: Outcome

    var countText: String { count == 1 ? "1 line" : "\(count) lines" }

    /// The values that can be copied, in the order shown.
    var copies: [Copy] {
        switch outcome {
        case .totals(let sum, let average): [Copy(name: "sum", value: sum), Copy(name: "average", value: average)]
        case .sumOnly(let sum, _, _): [Copy(name: "sum", value: sum)]
        case .failure, .onlyTotals: []
        }
    }

    /// The readout from widest to narrowest. A narrow footer drops the count first, then the average;
    /// both values stay in the tooltip and the context menu.
    var layouts: [[Piece]] {
        let count = Piece.text(countText)
        switch outcome {
        case .totals:
            let sum = Piece.copy(copies[0]), average = Piece.copy(copies[1])
            return [[count, sum, average], [sum, average], [sum]]
        case .sumOnly(_, let reason, _):
            let sum = Piece.copy(copies[0]), average = Piece.text("Avg \(reason.lowercased())")
            return [[count, sum, average], [sum, average], [sum]]
        case .failure(let reason, _):
            return [[count, .text(reason)], [.text(reason)]]
        case .onlyTotals:
            return [[count, .text("Only totals selected")], [.text("Only totals selected")]]
        }
    }

    /// The whole readout on one line, as it shows when there is room.
    var text: String { Self.text(of: layouts[0]) }

    static func text(of pieces: [Piece]) -> String { pieces.map(\.text).joined(separator: " · ") }

    var accessibilityText: String {
        let lines = "Selection, \(countText)"
        let readout = switch outcome {
        case .totals(let sum, let average): "\(lines), sum \(sum), average \(average)"
        case .sumOnly(let sum, let reason, _): "\(lines), sum \(sum), average \(reason.lowercased())"
        case .failure(let reason, _): "\(lines), \(reason)"
        case .onlyTotals: "\(lines), only totals selected"
        }
        return leftOutNote.map { "\(readout). \($0)" } ?? readout
    }

    /// Why the count may be lower than the number of selected results.
    var leftOutNote: String? {
        guard leftOut > 0 else { return nil }
        let lines = leftOut == 1 ? "1 total line is" : "\(leftOut) total lines are"
        return "\(lines) left out, so nothing is counted twice."
    }

    /// The tooltip, for the readout and each of its values. It states everything, even what a narrow
    /// footer leaves out.
    func help() -> String {
        var parts = [countText]
        switch outcome {
        case .totals(let sum, let average):
            parts += ["Sum \(sum)", "Average \(average)"]
        case .sumOnly(let sum, let reason, let detail):
            parts += ["Sum \(sum)", "Average: \(reason). The average would be an error: \(detail)"]
        case .failure(let reason, let detail):
            parts.append("\(reason). A total of these lines would be an error: \(detail)")
        case .onlyTotals:
            parts.append("The selected lines with results are all totals of other lines.")
        }
        if let leftOutNote { parts.append(leftOutNote) }
        switch copies.count {
        case 2: parts.append("Click a value to copy it, or Control-click for Copy Sum and Copy Average.")
        case 1: parts.append("Click the sum to copy it, or Control-click for Copy Sum.")
        default: break
        }
        return parts.joined(separator: "\n")
    }
}

/// Adds up the results a selection touches with the engine's `total`, from results already worked out.
struct SelectionTotaling: Sendable {
    let context: EvaluationContext
    let formatter: any ValueFormatting
    let locale: Locale

    /// The results touched by any of `selections`, by their index in `results`. A line counts as soon as
    /// any of its characters is selected; a selection that ends at a line's start leaves that line out.
    /// `results` and `lineStarts` are in text order.
    static func touched(_ results: [EditorPresentation.Result], lineStarts: [Int], selections: [NSRange]) -> [Range<Int>] {
        var spans: [Range<Int>] = []
        for selection in selections where selection.length > 0 && !lineStarts.isEmpty {
            let first = lineStarts.lastIndex(atMost: selection.location)
            let last = lineStarts.lastIndex(atMost: NSMaxRange(selection) - 1)
            let start = lineStarts[first]
            let end = last + 1 < lineStarts.count ? lineStarts[last + 1] : Int.max
            let lower = results.firstIndex(atLeast: start)
            let upper = end == Int.max ? results.count : results.firstIndex(atLeast: end)
            if lower < upper { spans.append(lower..<upper) }
        }
        // Several selections, as Option-drag makes, may touch the same lines.
        spans.sort { $0.lowerBound < $1.lowerBound }
        return spans.reduce(into: []) { merged, span in
            if let last = merged.last, span.lowerBound <= last.upperBound {
                merged[merged.count - 1] = last.lowerBound..<max(last.upperBound, span.upperBound)
            } else {
                merged.append(span)
            }
        }
    }

    /// nil unless the selection touches two or more lines with a numeric result.
    func total(of results: [EditorPresentation.Result], in spans: [Range<Int>]) -> SelectionTotal? {
        var numeric = 0
        var counted: [EditorPresentation.Result] = []
        for span in spans {
            for result in results[span] where result.value != nil {
                numeric += 1
                if !result.isAggregate { counted.append(result) }
            }
        }
        guard numeric >= 2 else { return nil }
        let leftOut = numeric - counted.count
        guard !counted.isEmpty else { return SelectionTotal(count: 0, leftOut: leftOut, outcome: .onlyTotals) }
        let totals = TallyEvaluator.totals(of: counted.compactMap(\.value), context: context)
        let isMarketDerived = counted.contains(where: \.isMarketDerived)
        func formatted(_ value: Value) -> String { formatter.format(value, locale: locale, isMarketDerived: isMarketDerived) }
        let outcome: SelectionTotal.Outcome = switch (totals.sum, totals.average) {
        case (.success(let sum), .success(let average)):
            .totals(sum: formatted(sum), average: formatted(average))
        case (.success(let sum), .failure(let failure)):
            .sumOnly(sum: formatted(sum), averageReason: Self.reason(failure.reason), detail: failure.message)
        case (.failure(let failure), _):
            .failure(reason: Self.reason(failure.reason), detail: failure.message)
        }
        return SelectionTotal(count: counted.count, leftOut: leftOut, outcome: outcome)
    }

    /// The engine's reason in a few words.
    static func reason(_ reason: TotalsFailure.Reason) -> String {
        switch reason {
        case .differentCurrencies: "Can’t add different currencies"
        case .incompatibleUnits: "Can’t add these units"
        case .differentKinds: "Can’t add different kinds"
        case .outOfRange: "Out of range"
        case .noValues: "No values"
        }
    }
}

private extension Array where Element == Int {
    /// The index of the last element at most `value`, in an ascending array that starts at or below it.
    func lastIndex(atMost value: Int) -> Int {
        var low = 0, high = count
        while low < high {
            let middle = (low + high) / 2
            if self[middle] <= value { low = middle + 1 } else { high = middle }
        }
        return Swift.max(0, low - 1)
    }
}

private extension Array where Element == EditorPresentation.Result {
    /// The index of the first result whose line starts at or after `offset`, or `count`.
    func firstIndex(atLeast offset: Int) -> Int {
        var low = 0, high = count
        while low < high {
            let middle = (low + high) / 2
            if self[middle].lineOffset < offset { low = middle + 1 } else { high = middle }
        }
        return low
    }
}
