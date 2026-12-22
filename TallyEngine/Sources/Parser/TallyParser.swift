import Foundation

public struct TallyParser: Parser {
    /// A line this long is only scanned far enough to recognize a paragraph of prose.
    private static let proseProbeLength = 2_048
    private let separators: NumberSeparators
    /// Whether `vàng` alone may be gold.
    private var readsGoldWord = true

    /// Reads numbers as `1,234.5`, independent of the user's region.
    public init() {
        separators = .periodDecimal
    }

    /// Reads numbers with the locale's decimal separator. A comma-decimal locale such as `vi_VN`
    /// reads `4,8` as 4.8 and `280.000` as 280000; other locales keep `1,234.5`.
    public init(locale: Locale) {
        separators = NumberSeparators(locale: locale)
    }

    public var forNoteWithGoldVariable: TallyParser {
        var parser = self
        parser.readsGoldWord = false
        return parser
    }

    public func parse(_ line: SourceLine) -> ParsedLine {
        let limit = ParserLexer.maximumLineLength
        guard line.text.utf16.prefix(limit + 1).count <= limit else {
            var probe = ParserLexer(String(line.text.prefix(Self.proseProbeLength)), separators: separators)
            if LineExpressionParser.looksLikeProse(probe.scan().lexemes) { return ParsedLine(kind: .comment) }
            return ParsedLine(kind: .error(Diagnostic(message: "This line is too long to parse.")))
        }

        if let total = tagTotal(line.text) { return total }

        let parsed = parseCalculation(line)
        if let settleUp = settleUp(line.text) {
            // A variable named like the keyword (`split = 7`) keeps today's reading of the line.
            let variableLine = settleUp.keyword.count == 1 ? parsed : nil
            return ParsedLine(kind: .settleUp(settleUp.line, variableLine: variableLine), tokens: settleUp.tokens,
                              usesTagTotal: true)
        }
        return parsed
    }

    private func parseCalculation(_ line: SourceLine) -> ParsedLine {
        var lexer = ParserLexer(line.text, separators: separators)
        let (lexemes, diagnostic) = lexer.scan()
        if diagnostic == nil, let lunar = LunarPhraseParser.parse(lexemes) { return lunar }
        let tags = Self.tags(in: lexemes)
        if diagnostic == nil, let inWords = inWords(lexemes, tags: tags) { return inWords }
        var parser = LineExpressionParser(lexemes: lexemes, separators: separators, readsGoldWord: readsGoldWord)
        let kind: ParsedLine.Kind
        do {
            if let diagnostic { throw diagnostic }
            kind = try parser.parseLine()
        } catch {
            if !tags.isEmpty, !parser.hasEquation, parser.assignedName == nil {
                var trailing = LineExpressionParser(lexemes: lexemes, separators: separators, readsGoldWord: readsGoldWord)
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

    /// `1250000 bằng chữ`: a calculation, then the words that ask for its result in words. nil when the line
    /// doesn't end so or anything else comes before them, as in `Viết số 5 bằng chữ`; it then reads as before.
    /// Without a result to write in words, the line is plain text.
    private func inWords(_ lexemes: [ParserLexeme], tags: [String]) -> ParsedLine? {
        guard LineExpressionParser.endsInWords(lexemes) else { return nil }
        var parser = LineExpressionParser(lexemes: lexemes, separators: separators, readsGoldWord: readsGoldWord, isInWords: true)
        guard let kind = try? parser.parseLine(), !parser.isText, !parser.hasEquation else { return nil }
        return ParsedLine(kind: kind, tokens: parser.tokens, fallsBackToText: true, textTokens: Self.textTokens(lexemes),
                          tags: tags, assignedName: parser.assignedName, references: parser.references(isText: false),
                          isInWords: true)
    }

    /// A line that calculates with `#tag total`, or nil when it reads as anything else.
    private func tagTotal(_ text: String) -> ParsedLine? {
        guard text.utf8.contains(UInt8(ascii: "#")) else { return nil }
        var lexer = ParserLexer(text, separators: separators, readsTagTotals: true)
        let (lexemes, diagnostic) = lexer.scan()
        let isInWords = LineExpressionParser.endsInWords(lexemes, readsTagTotals: true)
        var parser = LineExpressionParser(lexemes: lexemes, separators: separators, readsTagTotals: true,
                                          readsGoldWord: readsGoldWord, isInWords: isInWords)
        guard diagnostic == nil, let kind = try? parser.parseLine(), parser.usesTagTotal, !parser.hasEquation else { return nil }

        var isMath = true
        if case let .expression(expression) = kind, case .tagTotal = expression.kind { isMath = isInWords }
        if isMath, let first = lexemes.first, case .tag = first.kind {
            let heading = Token(kind: .comment, range: SourceRange(
                location: first.range.location, length: text.utf16.count - first.range.location
            ))
            return ParsedLine(kind: kind, tokens: parser.tokens, fallsBackToText: true, textTokens: [heading],
                              usesTagTotal: true, isHeadingWithoutResult: true,
                              references: parser.references(isText: false), isInWords: isInWords)
        }
        var textTokens: [Token] = []
        if isInWords {
            var note = ParserLexer(text, separators: separators)
            textTokens = Self.textTokens(note.scan().lexemes)
        }
        return ParsedLine(kind: kind, tokens: parser.tokens,
                          fallsBackToText: parser.hasLabel || parser.hasGluedSuffix || isInWords,
                          textTokens: textTokens, usesTagTotal: true, assignedName: parser.assignedName,
                          references: parser.references(isText: false), isInWords: isInWords)
    }

    /// The keywords of a settle-up line, as lowercase words in composed form.
    private static let settleUpKeywords: [[String]] = [["chia", "đều"], ["chia", "deu"], ["split", "evenly"], ["split"]]

    /// `chia đều #an #minh`: a keyword, then two or more different tags and nothing else but an optional
    /// comment. Anything else, including `chia đều #an`, is read as before.
    private func settleUp(_ text: String) -> (line: SettleUp, keyword: [String], tokens: [Token])? {
        guard text.utf8.contains(UInt8(ascii: "#")) else { return nil }
        var lexer = ParserLexer(text, separators: separators)
        let (lexemes, diagnostic) = lexer.scan()
        guard diagnostic == nil else { return nil }
        let words = lexemes.prefix { $0.isWord }.map { $0.spelling.precomposedStringWithCanonicalMapping.lowercased() }
        guard let keyword = Self.settleUpKeywords.first(where: { $0 == words }) else { return nil }

        var people: [SettleUp.Person] = []
        var tokens = lexemes.prefix(keyword.count).map { Token(kind: .keyword, range: $0.range) }
        for (position, lexeme) in lexemes.enumerated().dropFirst(keyword.count) {
            switch lexeme.kind {
            case .tag(let tag):
                if !people.contains(where: { $0.tag == tag }) {
                    people.append(SettleUp.Person(tag: tag, name: String(lexeme.spelling.dropFirst())))
                }
                tokens.append(Token(kind: .tag, range: lexeme.range))
            case .trivia where position == lexemes.count - 1:
                // Only a comment may follow the tags, not more words as in `split #an #minh nhé`.
                let start = text.utf16.index(text.utf16.startIndex, offsetBy: lexeme.range.location)
                let rest = text[start...]
                guard rest.hasPrefix("//") || rest.hasPrefix("#") else { return nil }
                tokens.append(Token(kind: .comment, range: lexeme.range))
            default:
                return nil
            }
        }
        guard people.count >= 2 else { return nil }
        return (SettleUp(people: people), keyword, tokens)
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
