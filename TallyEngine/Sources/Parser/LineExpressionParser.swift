import Foundation

struct LineExpressionParser {
    private enum Precedence: Int {
        case conversion = 1, ratio, sum, product, unary, power
    }

    private enum Infix {
        case binary(BinaryOperator, Precedence)
        case percentOf, percentRatio, conversion

        var precedence: Precedence {
            switch self {
            case let .binary(_, precedence): return precedence
            case .percentOf: return .product
            case .percentRatio: return .ratio
            case .conversion: return .conversion
            }
        }

        var isRightAssociative: Bool {
            if case .binary(.power, _) = self { return true }
            return false
        }
    }

    enum ConversionFamily {
        case unit, currency, timeZone, ambiguous
    }

    private static let maximumDepth = 64
    private static let currencyCodes = Set(Locale.Currency.isoCurrencies.map(\.identifier))
    /// Case-insensitive spellings of common currencies. Other ISO codes must be written in capitals
    /// so that lowercase unit words such as `cup` keep their meaning.
    private static let currencyWords: [String: String] = [
        "usd": "USD", "vnd": "VND", "eur": "EUR", "euro": "EUR", "euros": "EUR",
        "gbp": "GBP", "jpy": "JPY", "cny": "CNY", "krw": "KRW", "sgd": "SGD", "thb": "THB",
        "hkd": "HKD", "twd": "TWD", "aud": "AUD", "cad": "CAD", "chf": "CHF", "₫": "VND",
    ]
    /// Scale words that may follow a number after a space, as in `640 K` or `200 M`.
    static let scaleWords: [String: NumberScale] = ["k": .thousand, "K": .thousand, "M": .million]
    private static let zoneAliases: Set<String> = [
        "UTC", "GMT", "Z", "PST", "PDT", "MST", "MDT", "CST", "CDT", "EST", "EDT",
        "HST", "AKST", "AKDT", "BST", "CET", "CEST", "EET", "EEST", "IST", "ICT",
        "JST", "KST", "SGT", "HKT", "AEST", "AEDT", "ACST", "ACDT", "AWST", "NZST", "NZDT",
    ]
    private static let zoneRegions: Set<String> = [
        "africa", "america", "antarctica", "arctic", "asia", "atlantic", "australia",
        "etc", "europe", "indian", "pacific",
    ]

    var lexemes: [ParserLexeme]
    let separators: NumberSeparators
    let codeEnd: Int
    var cursor = 0
    /// The line starts with a `Label:` prefix, so a failure reads as note text rather than an error.
    private(set) var hasLabel = false
    var contentStart = 0
    /// The line is a label or heading with nothing to calculate.
    private(set) var isText = false
    /// A number carries a glued word suffix that may be note shorthand, as in `150tr`.
    var hasGluedSuffix = false
    /// The line has an `=` that is not a `name = expression` assignment, as in `3 + 4 = 7`.
    /// Such a line is a written-out sum in a note, never a calculation or an error.
    private(set) var hasEquation = false
    /// The line calculates with `#tag total`.
    private(set) var usesTagTotal = false
    /// The name in `name = expression`, even when the expression fails.
    private(set) var assignedName: String?
    /// The line is `Ăn tối 300K #an`: words, then the amount being read.
    private(set) var isTrailingAmount = false
    /// `vàng` alone may be gold. False in a note with a variable of that name.
    let readsGoldWord: Bool
    /// True when the line starts with an incomplete `vay ...` finance phrase during typing.
    var isIncompleteFinance = false
    /// True when a complete finance phrase failed with an explicit finance diagnostic (e.g. `%/tháng`).
    var hasFinanceDiagnostic = false
    /// How many times a primary was read, across every speculative parse: lets tests check that nesting costs
    /// what it should. A class, so that restoring a saved parser keeps the count.
    final class Work { var primaries = 0 }
    let work = Work()

    /// With `readsTagTotals`, tags are part of the calculation; otherwise it ends at the first one. With
    /// `isInWords`, the `bằng chữ` that ends the line is a keyword after the calculation, not part of it.
    init(lexemes: [ParserLexeme], separators: NumberSeparators = .periodDecimal, readsTagTotals: Bool = false,
         readsGoldWord: Bool = true, isInWords: Bool = false) {
        self.lexemes = lexemes
        self.separators = separators
        self.readsGoldWord = readsGoldWord
        guard isInWords, let codeEnd = Self.inWordsEnd(of: lexemes, readsTagTotals: readsTagTotals) else {
            self.codeEnd = Self.codeEnd(of: lexemes, readsTagTotals: readsTagTotals)
            return
        }
        self.codeEnd = codeEnd - 2
        for index in (codeEnd - 2)..<codeEnd { self.lexemes[index].highlight = .keyword }
    }

    private static func codeEnd(of lexemes: [ParserLexeme], readsTagTotals: Bool) -> Int {
        lexemes.firstIndex { lexeme in
            switch lexeme.kind {
            case .trivia: return true
            case .tag: return !readsTagTotals
            default: return false
            }
        } ?? lexemes.count
    }

    /// Whether something and then `bằng chữ` or `bang chu` end the line, before any tags or comment.
    static func endsInWords(_ lexemes: [ParserLexeme], readsTagTotals: Bool = false) -> Bool {
        inWordsEnd(of: lexemes, readsTagTotals: readsTagTotals) != nil
    }

    /// Where `bằng chữ` ends when it ends the calculation. With `readsTagTotals`, tags are in the calculation,
    /// so those after the phrase, as in `#an total bằng chữ #receipts`, are skipped here.
    private static func inWordsEnd(of lexemes: [ParserLexeme], readsTagTotals: Bool) -> Int? {
        var end = codeEnd(of: lexemes, readsTagTotals: readsTagTotals)
        if readsTagTotals {
            while end > 0, case .tag = lexemes[end - 1].kind { end -= 1 }
        }
        guard end > 2, lexemes[end - 2].isWord, lexemes[end - 1].isWord else { return nil }
        let words = lexemes[(end - 2)..<end].map { normalizedVietnameseWord($0.spelling) }
        return words == ["bằng", "chữ"] || words == ["bang", "chu"] ? end : nil
    }

    var tokens: [Token] {
        lexemes.map { Token(kind: $0.highlight, range: $0.range) }
    }

    mutating func parseLine() throws -> ParsedLine.Kind {
        if codeEnd == 0 {
            switch lexemes.last?.highlight {
            case .header: return .header
            case .comment: return .comment
            default: return .blank
            }
        }

        if skipLabel() {
            if cursor == codeEnd {
                isText = true
                return .comment
            }
        }

        if codeEnd - cursor == 1, let aggregation = aggregation(for: lexemes[cursor].grammarText) {
            lexemes[cursor].highlight = .keyword
            return .aggregate(aggregation)
        }

        let equals = (cursor..<codeEnd).filter { lexemes[$0].grammarText == "=" }
        let isAssignment = equals.first == cursor + 1 && current.map(isIdentifier) == true
        hasEquation = equals.count > (isAssignment ? 1 : 0)

        let name: String?
        if peek(1)?.grammarText == "=" {
            guard let first = current, isIdentifier(first) else {
                throw failure("Expected a variable name before '='.")
            }
            name = first.spelling
            assignedName = name
            cursor += 2
        } else {
            name = nil
        }

        let expression = try parseExpression(minimum: Precedence.conversion.rawValue, depth: 0)
        guard current == nil else { throw failure("Unexpected token after the expression.") }
        if let name { return .assignment(name: name, expression: expression) }
        return .expression(expression)
    }

    /// `Ăn tối 300K`: the one amount or expression that ends a tagged line after plain words.
    /// nil when it isn't clear which amount is meant.
    mutating func parseTrailingAmount() throws -> ParsedLine.Kind? {
        isTrailingAmount = true
        _ = skipLabel()
        // `Mua $FPT #an` is one share, but the 300K in `Mua $FPT 300K #an` stays the amount.
        guard var start = (cursor..<codeEnd).first(where: {
            lexemes[$0].startsWithAmount || LineReference.target(of: lexemes[$0].spelling) != nil
        }) ?? (cursor..<codeEnd).first(where: { lexemes[$0].isTicker }),
              isNumber(lexemes[start]) || lexemes[start].isWord || lexemes[start].isTicker else { return nil }
        while start > cursor, ["(", "₫"].contains(lexemes[start - 1].grammarText) { start -= 1 }
        guard start > cursor else { return nil }
        let before = lexemes[start - 1]
        guard before.highlight != .operator, before.isWord || before.isTicker || [")", ",", ";", ".", ":"].contains(before.spelling) else { return nil }
        for index in cursor..<start { lexemes[index].highlight = .comment }
        cursor = start
        let expression = try parseExpression(minimum: Precedence.conversion.rawValue, depth: 0)
        return current == nil ? .expression(expression) : nil
    }

    /// Dims a `Label:` prefix and moves past it.
    private mutating func skipLabel() -> Bool {
        guard let colon = labelColon() else { return false }
        hasLabel = true
        for index in 0...colon { lexemes[index].highlight = .comment }
        cursor = colon + 1
        contentStart = cursor
        return true
    }

    /// The first `:` after at least one word, as in `Tạm ứng: 150` or `Total (net): 5 + 3`.
    private func labelColon() -> Int? {
        guard let colon = lexemes[..<codeEnd].firstIndex(where: { $0.grammarText == ":" }) else { return nil }
        return lexemes[..<colon].contains(where: { $0.isWord || $0.isTicker }) ? colon : nil
    }

    /// True when an unparseable line reads as sentence text: two plain words in a row, as in
    /// `Mình gửi bạn`, or a word with non-ASCII letters, as in `tăng 5%`. Tally's grammar has no
    /// such words. Keywords such as `to` never count, so `3 GB to` stays a calculation error.
    static func looksLikeProse(_ lexemes: [ParserLexeme]) -> Bool {
        var previous: ParserLexeme?
        for lexeme in lexemes {
            if lexeme.isWord, lexeme.highlight == .identifier,
               lexeme.spelling.contains(where: { $0.isLetter && !$0.isASCII }) {
                return true
            }
            if let previous, previous.isTicker || (previous.isWord && previous.highlight == .identifier),
               lexeme.isWord, lexeme.highlight == .identifier,
               lexeme.range.location > previous.end {
                return true
            }
            previous = lexeme
        }
        return false
    }

    /// Words such as `line3` in the calculation. Text that didn't parse is still searched, so a
    /// half-typed line keeps its references. In a sentence, only a word beside an operator counts.
    func references(isText: Bool) -> [LineReference] {
        let content = lexemes[contentStart..<codeEnd]
        let isSentence = isText && zip(content, content.dropFirst()).contains { word, next in
            word.isWord && next.isWord && word.highlight == .identifier && next.highlight == .identifier
        }
        return content.indices.compactMap { index in
            let lexeme = content[index]
            guard lexeme.isWord, lexeme.highlight != .comment, let target = LineReference.target(of: lexeme.spelling) else { return nil }
            let besideOperator = [index - 1, index + 1].contains { content.indices.contains($0) && content[$0].highlight == .operator }
            return isSentence && !besideOperator ? nil : LineReference(target: target, range: lexeme.range)
        }
    }

    var current: ParserLexeme? { peek() }

    func peek(_ ahead: Int = 0) -> ParserLexeme? {
        let index = cursor + ahead
        return index < codeEnd ? lexemes[index] : nil
    }

    private mutating func expect(_ text: String, message: String) throws {
        guard current?.grammarText == text else { throw failure(message) }
        if text == "a" { lexemes[cursor].highlight = .keyword }
        cursor += 1
    }

    private func failure(_ message: String) -> Diagnostic {
        if let token = current {
            if case let .invalid(reason) = token.kind {
                return Diagnostic(message: reason, range: token.range)
            }
            return Diagnostic(message: message, range: token.range)
        }
        return Diagnostic(message: message, range: SourceRange(location: lexemes[codeEnd - 1].end, length: 0))
    }

    private func aggregation(for word: String) -> Aggregation? {
        switch word {
        case "sum": return .sum
        case "total": return .total
        case "avg": return .average
        default: return nil
        }
    }

    func isIdentifier(_ token: ParserLexeme) -> Bool {
        token.isWord && token.highlight == .identifier && !token.spelling.hasPrefix("°") && token.spelling != "₫"
    }

    mutating func parseExpression(minimum: Int, depth: Int) throws -> Expression {
        guard depth < Self.maximumDepth else { throw failure("This expression is nested too deeply.") }
        var left = try parsePrefix(depth: depth)

        while true {
            skipInlineLabel()
            guard let operation = infix(after: left), operation.precedence.rawValue >= minimum else { break }
            if lexemes[cursor].grammarText == "x" { lexemes[cursor].highlight = .operator }
            if case .conversion = operation, lexemes[cursor].grammarText == "sang" { lexemes[cursor].highlight = .keyword }
            cursor += 1
            let nextMinimum = operation.precedence.rawValue + (operation.isRightAssociative ? 0 : 1)
            switch operation {
            case .conversion:
                left = try parseConversion(of: left)
            case .percentRatio:
                try expect("a", message: "Expected 'a' after 'as'.")
                try expect("%", message: "Expected '%' after 'as a'.")
                try expect("of", message: "Expected 'of' after 'as a %'.")
                let whole = try parseExpression(minimum: nextMinimum, depth: depth + 1)
                left = spanning(.percentRatio(part: left, whole: whole), from: left.range, through: whole.range)
            case .percentOf:
                let base = try parseExpression(minimum: nextMinimum, depth: depth + 1)
                left = spanning(.percentOf(percent: left, base: base), from: left.range, through: base.range)
            case let .binary(binary, _):
                let right = try parseExpression(minimum: nextMinimum, depth: depth + 1)
                let kind = binaryKind(binary, left: left, right: right)
                left = spanning(kind, from: left.range, through: right.range)
            }
        }
        return left
    }

    private func infix(after left: Expression) -> Infix? {
        switch current?.grammarText {
        case "+", "plus": return .binary(.add, .sum)
        case "-", "−", "minus": return .binary(.subtract, .sum)
        case "*", "×": return .binary(.multiply, .product)
        case "x", "X":
            // `50 x 12`: a lone x between two operands multiplies; otherwise it stays a word.
            guard let sign = current, !sign.isWord || canStartOperand(peek(1)) else { return nil }
            return .binary(.multiply, .product)
        case "/", "÷": return .binary(.divide, .product)
        case "%", "mod", "modulo": return .binary(.modulo, .product)
        case "^": return .binary(.power, .power)
        case "of":
            if case .percentage = left.kind { return .percentOf }
            return nil
        case "as": return .percentRatio
        case "in", "to": return .conversion
        case "sang": return convertsWithSang(after: left, at: cursor) ? .conversion : nil
        default: return nil
        }
    }

    private func binaryKind(_ binary: BinaryOperator, left: Expression, right: Expression) -> Expression.Kind {
        if case .percentage = right.kind {
            switch binary {
            case .add: return .percentChange(base: left, percent: right, direction: .increase)
            case .subtract: return .percentChange(base: left, percent: right, direction: .decrease)
            default: break
            }
        }
        return .binary(binary, left: left, right: right)
    }

    private mutating func parsePrefix(depth: Int) throws -> Expression {
        guard let token = current else { throw failure("Expected an expression.") }
        switch token.grammarText {
        case "+", "-", "−":
            cursor += 1
            let operand = try parseExpression(minimum: Precedence.unary.rawValue, depth: depth + 1)
            let operation: UnaryOperator = token.grammarText == "+" ? .plus : .minus
            return spanning(.unary(operation, operand: operand), from: token.range, through: operand.range)
        default:
            break
        }

        let expression = try parsePrimary(depth: depth)
        if let percent = current, percent.grammarText == "%", !canStartModuloOperand(peek(1)) {
            cursor += 1
            return spanning(.percentage(expression), from: expression.range, through: percent.range)
        }
        return expression
    }

    /// `3,2(sieuthi)` or `161 (ngàn đồng)`: words in parentheses after a value annotate it.
    private mutating func skipInlineLabel() {
        guard let end = inlineLabelEnd(at: cursor) else { return }
        for label in cursor...end { lexemes[label].highlight = .comment }
        cursor = end + 1
    }

    func inlineLabelEnd(at start: Int) -> Int? {
        guard start < codeEnd, lexemes[start].grammarText == "(" else { return nil }
        var index = start + 1
        while index < codeEnd, lexemes[index].isWord { index += 1 }
        guard index > start + 1, index < codeEnd, lexemes[index].grammarText == ")" else { return nil }
        return index
    }

    func canStartOperand(_ token: ParserLexeme?) -> Bool {
        guard let token else { return false }
        return token.isTicker || ["+", "-", "−"].contains(token.grammarText) || canStartModuloOperand(token)
    }

    func canStartModuloOperand(_ token: ParserLexeme?) -> Bool {
        guard let token else { return false }
        switch token.kind {
        case .number, .date: return true
        case .word:
            return isIdentifier(token) || ["prev", "today", "tomorrow", "yesterday", "now", "time"]
                .contains(token.grammarText)
        case .punctuation: return token.grammarText == "("
        default: return false
        }
    }

    private mutating func parsePrimary(depth: Int) throws -> Expression {
        work.primaries += 1
        guard let token = current else { throw failure("Expected an expression.") }
        if let total = parseTagTotal() { return total }
        switch token.kind {
        case .number:
            return parseMeasurement(of: parseNumber())
        case .date:
            cursor += 1
            return Expression(kind: .date(.literal(token.spelling, timeZone: nil)), range: token.range)
        case let .ticker(ticker):
            cursor += 1
            return Expression(kind: .stock(ticker), range: token.range)
        case .word where token.spelling == "₫" && peek(1).map(isNumber) == true:
            // `₫50.000`: the dong sign before an amount.
            lexemes[cursor].highlight = .currency
            cursor += 1
            let amount = parseNumber()
            return spanning(.money(amount, currencyCode: "VND"), from: token.range, through: amount.range)
        case .word:
            if !goldNeedsWeight, let gold = parseGoldPhrase(needsWeight: false) { return gold }
            if let salary = tryParseSalaryExpression(depth: depth) { return salary }
            if let finance = try tryParseFinanceExpression(depth: depth) { return finance }
            return try parseWord(token)
        case .punctuation where token.grammarText == "(":
            cursor += 1
            let inner = try parseExpression(minimum: Precedence.conversion.rawValue, depth: depth + 1)
            guard let closing = current, closing.grammarText == ")" else {
                throw failure("Expected a closing parenthesis.")
            }
            cursor += 1
            let group = spanning(inner.kind, from: token.range, through: closing.range)
            return parseMeasurement(of: group)
        default:
            throw failure("Expected a number, variable, or expression in parentheses.")
        }
    }

    /// `#an total` or `total #an`.
    private mutating func parseTagTotal() -> Expression? {
        guard let first = current, let second = peek(1) else { return nil }
        let kind: Expression.Kind
        if case let .tag(tag) = first.kind, let aggregation = aggregation(for: second.grammarText) {
            kind = .tagTotal(aggregation, tag: tag)
            lexemes[cursor + 1].highlight = .keyword
        } else if case let .tag(tag) = second.kind, let aggregation = aggregation(for: first.grammarText) {
            kind = .tagTotal(aggregation, tag: tag)
            lexemes[cursor].highlight = .keyword
        } else {
            return nil
        }
        cursor += 2
        usesTagTotal = true
        return spanning(kind, from: first.range, through: second.range)
    }

    func isNumber(_ token: ParserLexeme) -> Bool {
        if case .number = token.kind { return true }
        return false
    }

    /// Reads the number at the cursor and any scale suffix (`K`, `M`, or Vietnamese amount shorthand).
    mutating func parseNumber() -> Expression {
        parseNumberWithScale(context: .ordinary).expression
    }

    private mutating func parseWord(_ token: ParserLexeme) throws -> Expression {
        if (Self.zoneAliases.contains(token.spelling.uppercased()) || isZonePathStart(token)),
           let zone = readZone(), ["in", "to"].contains(peek(zone.count)?.grammarText) {
            highlightZone(count: zone.count)
            let now = Expression(kind: .date(.now), range: zone.range)
            return Expression(kind: .conversion(now, to: .timeZone(zone.name)), range: zone.range)
        }

        let kind: Expression.Kind
        switch token.grammarText {
        case "prev": kind = .previous
        case "today": kind = .date(.today)
        case "tomorrow": kind = .date(.tomorrow)
        case "yesterday": kind = .date(.yesterday)
        case "now", "time": kind = .date(.now)
        default:
            guard isIdentifier(token) else { throw failure("Expected a variable or date.") }
            kind = .variable(token.spelling)
        }
        cursor += 1
        return Expression(kind: kind, range: token.range)
    }

    private mutating func parseMeasurement(of expression: Expression) -> Expression {
        if let token = current, case let .ticker(ticker) = token.kind {
            // `100 $FPT` is 100 shares at the price of one.
            cursor += 1
            let share = Expression(kind: .stock(ticker), range: token.range)
            return spanning(.binary(.multiply, left: expression, right: share), from: expression.range, through: token.range)
        }
        if let gold = parseGoldPhrase(needsWeight: true) {
            // `2 chỉ vàng` is two chỉ at the price of one.
            return spanning(.binary(.multiply, left: expression, right: gold), from: expression.range, through: gold.range)
        }
        if let world = parseWorldGold(of: expression) { return world }
        guard let token = current, isProviderSymbol(token), !convertsWithSang(after: expression, at: cursor) else { return expression }
        let currency = Self.currencyCode(for: token.spelling)
        if currency.map(CoinCatalog.isCoin) ?? true, token.range.location == expression.range.location + expression.range.length {
            hasGluedSuffix = true
        }
        lexemes[cursor].highlight = currency == nil ? .unit : .currency
        cursor += 1
        let kind: Expression.Kind = currency.map { .money(expression, currencyCode: $0) }
            ?? .quantity(expression, unit: token.spelling)
        return spanning(kind, from: expression.range, through: token.range)
    }

    static func currencyCode(for word: String) -> String? {
        currencyCodes.contains(word) ? word : currencyWords[word.lowercased()] ?? (CoinCatalog.isCoin(word) ? word : nil)
    }

    private func isProviderSymbol(_ token: ParserLexeme) -> Bool {
        if token.grammarText == "in" {
            // An inch suffix can end a quantity or precede its own conversion.
            guard let following = peek(1) else { return true }
            return following.grammarText == "in" || following.grammarText == "to"
                || following.highlight == .operator || following.grammarText == ")"
        }
        if token.grammarText == "x", canStartOperand(peek(1)) { return false }
        return token.isWord && token.highlight == .identifier
    }

    private mutating func parseConversion(of expression: Expression) throws -> Expression {
        if let gold = parseGoldDestination(of: expression) { return gold }
        let family = conversionFamily(of: expression)
        if family == .timeZone {
            guard let zone = readZone() else { throw failure("Expected a time zone.") }
            highlightZone(count: zone.count)
            return spanning(.conversion(expression, to: .timeZone(zone.name)), from: expression.range, through: zone.range)
        }

        guard let token = current, token.isWord, token.highlight == .identifier || token.grammarText == "in" else {
            throw failure("Expected a conversion destination.")
        }

        let target: ConversionTarget
        switch family {
        case .unit:
            target = .unit(token.spelling)
            lexemes[cursor].highlight = .unit
        case .currency:
            target = .currency(Self.currencyCode(for: token.spelling) ?? token.spelling)
            lexemes[cursor].highlight = .currency
        case .ambiguous, .timeZone:
            target = .symbol(Self.currencyWords[token.grammarText] ?? token.spelling)
            // What `line3` or `prev` holds is only known later, but a currency is a currency.
            if Self.currencyCode(for: token.spelling) != nil { lexemes[cursor].highlight = .currency }
        }
        cursor += 1
        return spanning(.conversion(expression, to: target), from: expression.range, through: token.range)
    }

    func conversionFamily(of expression: Expression) -> ConversionFamily {
        switch expression.kind {
        case .quantity: return .unit
        case .money, .stock, .gold: return .currency
        case .date: return .timeZone
        case let .conversion(_, target):
            switch target {
            case .unit, .gold: return .unit
            case .currency: return .currency
            case .timeZone: return .timeZone
            case .symbol: return .ambiguous
            }
        case let .binary(operation, left, right) where operation == .add || operation == .subtract:
            let leftIsDate = conversionFamily(of: left) == .timeZone
            let rightIsDate = conversionFamily(of: right) == .timeZone
            if (leftIsDate && !rightIsDate) || (operation == .add && !leftIsDate && rightIsDate) {
                return .timeZone
            }
            return .ambiguous
        case let .finance(_, principal, _, _, _, _):
            return conversionFamily(of: principal)
        default:
            return .ambiguous
        }
    }

    private func isZonePathStart(_ token: ParserLexeme) -> Bool {
        guard Self.zoneRegions.contains(token.grammarText), let slash = peek(1) else { return false }
        return slash.grammarText == "/" && slash.range.location == token.end
    }

    private func readZone() -> (name: String, range: SourceRange, count: Int)? {
        guard let first = current, isIdentifier(first) else { return nil }
        var last = first
        var name = first.spelling
        var count = 1

        while let separator = peek(count), separator.range.location == last.end,
              let part = peek(count + 1), part.range.location == separator.end {
            if ["/", "-"].contains(separator.grammarText), isIdentifier(part) {
                name += separator.spelling + part.spelling
            } else if ["+", "-"].contains(separator.grammarText),
                      ["etc/gmt", "gmt", "utc"].contains(name.lowercased()),
                      case .number = part.kind {
                name += separator.spelling + part.spelling
            } else {
                break
            }
            last = part
            count += 2
        }

        if count == 1 {
            while let part = peek(count), isIdentifier(part), part.range.location > last.end {
                name += " " + part.spelling
                last = part
                count += 1
            }
        }

        let range = SourceRange(location: first.range.location, length: last.end - first.range.location)
        return (name, range, count)
    }

    private mutating func highlightZone(count: Int) {
        for index in cursor..<(cursor + count) {
            lexemes[index].highlight = .timeZone
        }
        cursor += count
    }

    func spanning(_ kind: Expression.Kind, from first: SourceRange, through last: SourceRange) -> Expression {
        let range = SourceRange(location: first.location, length: last.location + last.length - first.location)
        return Expression(kind: kind, range: range)
    }
}
