import Foundation

public struct TallyParser: Parser {
    /// A line this long is only scanned far enough to recognize a paragraph of prose.
    private static let proseProbeLength = 2_048
    private let separators: NumberSeparators

    /// Reads numbers as `1,234.5`, independent of the user's region.
    public init() {
        separators = .periodDecimal
    }

    /// Reads numbers with the locale's decimal separator. A comma-decimal locale such as `vi_VN`
    /// reads `4,8` as 4.8 and `280.000` as 280000; other locales keep `1,234.5`.
    public init(locale: Locale) {
        separators = NumberSeparators(locale: locale)
    }

    public func parse(_ line: SourceLine) -> ParsedLine {
        let limit = ParserLexer.maximumLineLength
        guard line.text.utf16.prefix(limit + 1).count <= limit else {
            var probe = ParserLexer(String(line.text.prefix(Self.proseProbeLength)), separators: separators)
            if LineExpressionParser.looksLikeProse(probe.scan().lexemes) { return ParsedLine(kind: .comment) }
            return ParsedLine(kind: .error(Diagnostic(message: "This line is too long to parse.")))
        }

        var lexer = ParserLexer(line.text, separators: separators)
        let (lexemes, diagnostic) = lexer.scan()
        var parser = LineExpressionParser(lexemes: lexemes)
        let kind: ParsedLine.Kind
        do {
            if let diagnostic { throw diagnostic }
            kind = try parser.parseLine()
        } catch {
            // Sentences and labelled notes are plain text, not failed calculations.
            if parser.hasLabel || parser.hasEquation || LineExpressionParser.looksLikeProse(lexemes) {
                return Self.text(lexemes)
            }
            let diagnostic = error as? Diagnostic ?? Diagnostic(message: "Could not parse this line.")
            return ParsedLine(kind: .error(diagnostic), tokens: parser.tokens)
        }

        if parser.isText || parser.hasEquation { return Self.text(lexemes) }
        return ParsedLine(kind: kind, tokens: parser.tokens,
                          fallsBackToText: parser.hasLabel || parser.hasGluedSuffix)
    }

    /// Note text has no highlighting except a trailing `//` comment.
    private static func text(_ lexemes: [ParserLexeme]) -> ParsedLine {
        let comment = lexemes.last.flatMap { lexeme -> Token? in
            guard case .trivia = lexeme.kind else { return nil }
            return Token(kind: lexeme.highlight, range: lexeme.range)
        }
        return ParsedLine(kind: .comment, tokens: comment.map { [$0] } ?? [])
    }
}
