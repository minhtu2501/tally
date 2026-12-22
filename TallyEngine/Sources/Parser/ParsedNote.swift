import Foundation

/// Every line of a note, read with the names the note assigns anywhere: a word such as `split` or `vàng`
/// is a variable in a note that assigns it, above or below.
struct ParsedNote {
    let lines: [ParsedLine]
    let assignedNames: Set<String>

    init(_ source: [SourceLine], parser: any Parser) throws {
        func parse(with parser: any Parser) throws -> [ParsedLine] {
            try source.map { line in
                try Task.checkCancellation()
                return parser.parse(line)
            }
        }
        var parsed = try parse(with: parser)
        let names = Set(parsed.compactMap(\.assignedName))
        if names.contains(where: LineExpressionParser.isGoldWord) {
            parsed = try parse(with: parser.forNoteWithGoldVariable)
        }
        assignedNames = names
        lines = parsed.map { line in
            // `split #an #minh` reads as before when the note has a variable named `split`.
            guard case let .settleUp(_, variableLine?) = line.kind,
                  case let .expression(expression) = variableLine.kind, case let .variable(name) = expression.kind,
                  names.contains(name)
            else { return line }
            return variableLine
        }
    }
}
