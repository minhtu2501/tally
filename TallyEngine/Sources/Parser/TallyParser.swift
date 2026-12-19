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

        if let total = tagTotal(line.text) { return total }

        var lexer = ParserLexer(line.text, separators: separators)
        let (lexemes, diagnostic) = lexer.scan()
        let tags = Self.tags(in: lexemes)
        var parser = LineExpressionParser(lexemes: lexemes, separators: separators)
        let kind: ParsedLine.Kind
        do {
            if let diagnostic { throw diagnostic }
            kind = try parser.parseLine()
        } catch {
            if !tags.isEmpty, !parser.hasEquation, parser.assignedName == nil {
                var trailing = LineExpressionParser(lexemes: lexemes, separators: separators)
                if let amount = try? trailing.parseTrailingAmount() {
                    return ParsedLine(kind: amount, tokens: trailing.tokens, fallsBackToText: true,
                                      textTokens: Self.textTokens(lexemes), tags: tags,
                                      references: trailing.references(isText: false))
                }
                return Self.text(lexemes, parser)
            }
            // Sentences and labelled notes are plain text, not failed calculations.
            if parser.hasLabel || parser.hasEquation
                || (!parser.hasFinanceDiagnostic && (parser.isIncompleteFinance || LineExpressionParser.looksLikeProse(lexemes))) {
                return Self.text(lexemes, parser)
            }
            let diagnostic = error as? Diagnostic ?? Diagnostic(message: "Could not parse this line.")
            return ParsedLine(kind: .error(diagnostic), tokens: parser.tokens, assignedName: parser.assignedName,
                              references: parser.references(isText: true))
        }

        if parser.isText || parser.hasEquation { return Self.text(lexemes, parser) }
        // A tagged note such as `Taxi - 120K #an` that fails to calculate is text, not an error.
        let isTaggedNote = !tags.isEmpty && parser.assignedName == nil
        return ParsedLine(kind: kind, tokens: parser.tokens,
                          fallsBackToText: parser.hasLabel || parser.hasGluedSuffix || isTaggedNote,
                          textTokens: Self.textTokens(lexemes), tags: tags,
                          assignedName: parser.assignedName, references: parser.references(isText: false))
    }

    /// A line that calculates with `#tag total`, or nil when it reads as anything else.
    private func tagTotal(_ text: String) -> ParsedLine? {
        guard text.utf8.contains(UInt8(ascii: "#")) else { return nil }
        var lexer = ParserLexer(text, separators: separators, readsTagTotals: true)
        let (lexemes, diagnostic) = lexer.scan()
        var parser = LineExpressionParser(lexemes: lexemes, separators: separators, readsTagTotals: true)
        guard diagnostic == nil, let kind = try? parser.parseLine(), parser.usesTagTotal, !parser.hasEquation else { return nil }

        var isMath = true
        if case let .expression(expression) = kind, case .tagTotal = expression.kind { isMath = false }
        if isMath, let first = lexemes.first, case .tag = first.kind {
            let heading = Token(kind: .comment, range: SourceRange(
                location: first.range.location, length: text.utf16.count - first.range.location
            ))
            return ParsedLine(kind: kind, tokens: parser.tokens, fallsBackToText: true, textTokens: [heading],
                              usesTagTotal: true, isHeadingWithoutResult: true,
                              references: parser.references(isText: false))
        }
        return ParsedLine(kind: kind, tokens: parser.tokens, fallsBackToText: parser.hasLabel || parser.hasGluedSuffix,
                          usesTagTotal: true, assignedName: parser.assignedName,
                          references: parser.references(isText: false))
    }

    private static func tags(in lexemes: [ParserLexeme]) -> [String] {
        var tags: [String] = []
        for case let .tag(tag) in lexemes.map(\.kind) where !tags.contains(tag) { tags.append(tag) }
        return tags
    }

    private static func text(_ lexemes: [ParserLexeme], _ parser: LineExpressionParser) -> ParsedLine {
        ParsedLine(kind: .comment, tokens: textTokens(lexemes),
                   assignedName: parser.hasEquation ? nil : parser.assignedName, references: parser.references(isText: true))
    }

    /// Note text has no highlighting except its tags and a trailing comment.
    private static func textTokens(_ lexemes: [ParserLexeme]) -> [Token] {
        lexemes.compactMap { lexeme in
            switch lexeme.kind {
            case .trivia, .tag: return Token(kind: lexeme.highlight, range: lexeme.range)
            default: return nil
            }
        }
    }
}
