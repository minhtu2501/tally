import Foundation

extension LineExpressionParser {
    private static let financeMonthWords: Set<String> = ["tháng", "thang", "month", "months"]
    private static let financeSingularMonthWords: Set<String> = ["tháng", "thang", "month"]
    private static let financeYearWords: Set<String> = ["năm", "nam", "year", "years"]
    private static let financeAnnualQualifierWords: Set<String> = ["năm", "nam", "year", "years", "yr"]
    private static let financeNonAnnualQualifierWords: Set<String> = [
        "tháng", "thang", "month", "months", "mo", "ngày", "ngay", "day", "days",
    ]
    private static let financeSingleWordHeads: Set<String> = ["vay", "gửi", "gui", "góp", "gop"]
    private static let financeReservedWords: Set<String> = [
        "lãi", "lai", "suất", "suat", "đơn", "don", "kép", "kep", "góp", "gop",
        "mỗi", "moi", "tiết", "tiet", "kiệm", "kiem",
        "trong", "kỳ", "ky", "hạn", "han", "tháng", "thang", "năm", "nam",
        "month", "months", "year", "years",
    ]

    private struct FinanceHead {
        let operation: FinanceOperation
        let headCount: Int
        let allowsMonthlyDeposit: Bool
        let requiresMonthlyDeposit: Bool
    }

    private typealias ParsedRate = (expression: Expression, diagnostic: Diagnostic?)
    private typealias ParsedTerm = (expression: Expression, unit: FinanceTermUnit, diagnostic: Diagnostic?)

    /// Attempts to parse an explicit Vietnamese finance phrase (loan payments, total loan cost,
    /// simple/compound interest, savings deposit, or regular monthly saving). Restores parser state
    /// completely when the tokens do not form a complete finance expression.
    mutating func tryParseFinanceExpression(depth: Int) throws -> Expression? {
        guard let first = current, first.isWord else { return nil }
        let startIndex = cursor
        let savedLexemes = lexemes
        let savedGluedSuffix = hasGluedSuffix

        func restore() {
            cursor = startIndex
            lexemes = savedLexemes
            hasGluedSuffix = savedGluedSuffix
        }

        let firstWord = Self.normalizedFinanceWord(first.spelling)
        guard let head = matchFinanceHead(firstWord: firstWord) else { return nil }

        for offset in 0..<head.headCount {
            lexemes[cursor + offset].highlight = .keyword
        }
        cursor += head.headCount

        var firstDiagnostic: Diagnostic?
        guard let principal = parseFinancePrincipal(depth: depth + 1, diagnostic: &firstDiagnostic) else {
            restore()
            markIncompleteFinanceIfNeeded(firstWord: firstWord, startIndex: startIndex)
            return nil
        }

        let operation: FinanceOperation
        if head.allowsMonthlyDeposit, tryParseMonthlyDepositQualifier() {
            operation = .regularMonthlySaving
        } else if head.requiresMonthlyDeposit {
            restore()
            markIncompleteFinanceIfNeeded(firstWord: firstWord, startIndex: startIndex)
            return nil
        } else {
            operation = head.operation
        }

        let allowsCompoundingPeriod = operation == .savingsBalance || operation == .compoundInterest
        let postPrincipalCursor = cursor
        let postPrincipalLexemes = lexemes
        let postPrincipalDiagnostic = firstDiagnostic

        var parsedRate: ParsedRate?
        var parsedTerm: ParsedTerm?
        var parsedPeriod: ParsedTerm?

        // Order 1: `<rate>` first, followed by either `kỳ hạn <period> <term>` or `<term> [kỳ hạn <period>]`.
        if let rate = tryParseFinanceRate(depth: depth + 1) {
            let postRateCursor = cursor
            let postRateLexemes = lexemes
            if allowsCompoundingPeriod,
               let period = tryParseCompoundingPeriod(depth: depth + 1),
               let term = tryParseFinanceTerm(depth: depth + 1) {
                parsedRate = rate
                parsedPeriod = period
                parsedTerm = term
            } else {
                cursor = postRateCursor
                lexemes = postRateLexemes
                if let term = tryParseFinanceTerm(depth: depth + 1) {
                    parsedRate = rate
                    parsedTerm = term
                    if allowsCompoundingPeriod {
                        parsedPeriod = tryParseCompoundingPeriod(depth: depth + 1)
                    }
                }
            }
        }

        // Order 2: `kỳ hạn <period> <rate> <term>` (for compound savings / compound interest).
        if parsedRate == nil || parsedTerm == nil, allowsCompoundingPeriod {
            cursor = postPrincipalCursor
            lexemes = postPrincipalLexemes
            firstDiagnostic = postPrincipalDiagnostic
            if let period = tryParseCompoundingPeriod(depth: depth + 1),
               let rate = tryParseFinanceRate(depth: depth + 1),
               let term = tryParseFinanceTerm(depth: depth + 1) {
                parsedPeriod = period
                parsedRate = rate
                parsedTerm = term
            }
        }

        // Order 3: `<term>` first, with optional `kỳ hạn <period>` before or after `<rate>`.
        if parsedRate == nil || parsedTerm == nil {
            cursor = postPrincipalCursor
            lexemes = postPrincipalLexemes
            firstDiagnostic = postPrincipalDiagnostic
            if let term = tryParseFinanceTerm(depth: depth + 1) {
                let midPeriod = allowsCompoundingPeriod ? tryParseCompoundingPeriod(depth: depth + 1) : nil
                if let rate = tryParseFinanceRate(depth: depth + 1) {
                    parsedTerm = term
                    parsedRate = rate
                    parsedPeriod = midPeriod ?? (allowsCompoundingPeriod ? tryParseCompoundingPeriod(depth: depth + 1) : nil)
                }
            }
        }

        guard let rate = parsedRate, let term = parsedTerm else {
            restore()
            markIncompleteFinanceIfNeeded(firstWord: firstWord, startIndex: startIndex)
            return nil
        }

        if let financeDiagnostic = firstDiagnostic ?? rate.diagnostic ?? term.diagnostic ?? parsedPeriod?.diagnostic {
            guard isAtFinanceBoundary() else {
                restore()
                return nil
            }
            hasFinanceDiagnostic = true
            throw financeDiagnostic
        }

        let compoundingPeriod = parsedPeriod.map { FinanceCompoundingPeriod(amount: $0.expression, unit: $0.unit) }
        let endRange = lexemes[cursor - 1].range
        return spanning(
            .finance(
                operation,
                principal: principal,
                annualRate: rate.expression,
                term: term.expression,
                termUnit: term.unit,
                compoundingPeriod: compoundingPeriod
            ),
            from: first.range,
            through: endRange
        )
    }

    private func matchFinanceHead(firstWord: String) -> FinanceHead? {
        func word(at offset: Int) -> String? {
            guard let token = peek(offset), token.isWord else { return nil }
            return Self.normalizedFinanceWord(token.spelling)
        }

        if firstWord == "vay" {
            return FinanceHead(operation: .monthlyLoanPayment, headCount: 1, allowsMonthlyDeposit: false, requiresMonthlyDeposit: false)
        }
        if firstWord == "trả" || firstWord == "tra",
           let second = word(at: 1), ["góp", "gop"].contains(second) {
            return FinanceHead(operation: .monthlyLoanPayment, headCount: 2, allowsMonthlyDeposit: false, requiresMonthlyDeposit: false)
        }
        if firstWord == "lãi" || firstWord == "lai", let second = word(at: 1) {
            if ["đơn", "don"].contains(second) {
                return FinanceHead(operation: .simpleInterest, headCount: 2, allowsMonthlyDeposit: false, requiresMonthlyDeposit: false)
            }
            if ["kép", "kep"].contains(second) {
                return FinanceHead(operation: .compoundInterest, headCount: 2, allowsMonthlyDeposit: false, requiresMonthlyDeposit: false)
            }
        }
        if firstWord == "gửi" || firstWord == "gui" {
            if let second = word(at: 1), ["tiết", "tiet"].contains(second),
               let third = word(at: 2), ["kiệm", "kiem"].contains(third) {
                return FinanceHead(operation: .savingsBalance, headCount: 3, allowsMonthlyDeposit: true, requiresMonthlyDeposit: false)
            }
            return FinanceHead(operation: .savingsBalance, headCount: 1, allowsMonthlyDeposit: true, requiresMonthlyDeposit: false)
        }
        if firstWord == "tiết" || firstWord == "tiet",
           let second = word(at: 1), ["kiệm", "kiem"].contains(second) {
            return FinanceHead(operation: .savingsBalance, headCount: 2, allowsMonthlyDeposit: true, requiresMonthlyDeposit: false)
        }
        if firstWord == "góp" || firstWord == "gop" {
            return FinanceHead(operation: .regularMonthlySaving, headCount: 1, allowsMonthlyDeposit: true, requiresMonthlyDeposit: true)
        }
        if firstWord == "tổng" || firstWord == "tong", let second = word(at: 1) {
            if ["lãi", "lai"].contains(second), let third = word(at: 2) {
                if third == "vay" {
                    return FinanceHead(operation: .totalLoanInterest, headCount: 3, allowsMonthlyDeposit: false, requiresMonthlyDeposit: false)
                }
                if ["trả", "tra"].contains(third),
                   let fourth = word(at: 3), ["góp", "gop"].contains(fourth) {
                    return FinanceHead(operation: .totalLoanInterest, headCount: 4, allowsMonthlyDeposit: false, requiresMonthlyDeposit: false)
                }
            }
            if ["trả", "tra"].contains(second), let third = word(at: 2) {
                if third == "vay" {
                    return FinanceHead(operation: .totalLoanRepayment, headCount: 3, allowsMonthlyDeposit: false, requiresMonthlyDeposit: false)
                }
                if ["trả", "tra"].contains(third),
                   let fourth = word(at: 3), ["góp", "gop"].contains(fourth) {
                    return FinanceHead(operation: .totalLoanRepayment, headCount: 4, allowsMonthlyDeposit: false, requiresMonthlyDeposit: false)
                }
                if ["góp", "gop"].contains(third) {
                    return FinanceHead(operation: .totalLoanRepayment, headCount: 3, allowsMonthlyDeposit: false, requiresMonthlyDeposit: false)
                }
            }
        }
        return nil
    }

    private mutating func tryParseMonthlyDepositQualifier() -> Bool {
        if let slash = current, slash.grammarText == "/",
           let period = peek(1), period.isWord,
           Self.financeSingularMonthWords.contains(Self.normalizedFinanceWord(period.spelling)) {
            lexemes[cursor].highlight = .operator
            lexemes[cursor + 1].highlight = .unit
            cursor += 2
            return true
        }
        if let first = current, first.isWord,
           ["mỗi", "moi"].contains(Self.normalizedFinanceWord(first.spelling)),
           let period = peek(1), period.isWord,
           Self.financeSingularMonthWords.contains(Self.normalizedFinanceWord(period.spelling)) {
            lexemes[cursor].highlight = .keyword
            lexemes[cursor + 1].highlight = .unit
            cursor += 2
            return true
        }
        return false
    }

    private mutating func tryParseCompoundingPeriod(depth: Int) -> ParsedTerm? {
        guard let first = current, first.isWord,
              ["kỳ", "ky"].contains(Self.normalizedFinanceWord(first.spelling)),
              let second = peek(1), second.isWord,
              ["hạn", "han"].contains(Self.normalizedFinanceWord(second.spelling)) else {
            return nil
        }
        return tryParseFinanceTerm(depth: depth, requireKyHan: true)
    }

    private mutating func markIncompleteFinanceIfNeeded(firstWord: String, startIndex: Int) {
        guard Self.financeSingleWordHeads.contains(firstWord), startIndex == contentStart, assignedName == nil,
              let nextToken = peek(1) else { return }
        if isNumber(nextToken) || nextToken.spelling == "₫" || nextToken.grammarText == "(" {
            isIncompleteFinance = true
        }
    }

    private func isAtFinanceBoundary() -> Bool {
        guard let token = current else { return true }
        if token.grammarText == ")" || token.grammarText == "(" { return true }
        if token.highlight == .operator { return true }
        return ["in", "to", "as", "x", "X", "plus", "minus", "mod", "modulo"].contains(token.grammarText)
    }

    private mutating func parseFinancePrincipal(depth: Int, diagnostic: inout Diagnostic?) -> Expression? {
        guard let token = current else { return nil }
        let signToken: ParserLexeme?
        if ["+", "-", "−"].contains(token.grammarText) {
            signToken = token
            cursor += 1
        } else {
            signToken = nil
        }

        guard let body = parseFinancePrincipalBody(depth: depth, diagnostic: &diagnostic) else { return nil }
        if let sign = signToken {
            let operation: UnaryOperator = sign.grammarText == "+" ? .plus : .minus
            return spanning(.unary(operation, operand: body), from: sign.range, through: body.range)
        }
        return body
    }

    private mutating func parseFinancePrincipalBody(depth: Int, diagnostic: inout Diagnostic?) -> Expression? {
        guard let token = current else { return nil }
        switch token.kind {
        case .word where token.spelling == "₫" && peek(1).map({ isNumber($0) || isInvalidAmount($0) }) == true:
            lexemes[cursor].highlight = .currency
            cursor += 1
            let amount = parseFinanceNumericToken(diagnostic: &diagnostic, scaleContext: .financePrincipal)
            let scaled = parseFinanceScaleSuffix(of: amount, hasLeadingCurrency: true)
            return spanning(.money(scaled, currencyCode: "VND"), from: token.range, through: scaled.range)
        case .number:
            let parsed = parseNumberWithScale(context: .financePrincipal)
            return parseFinanceAmountSuffix(of: parsed)
        case .invalid where token.startsWithAmount:
            let amount = parseFinanceNumericToken(diagnostic: &diagnostic)
            return parseFinanceAmountSuffix(of: amount)
        case .punctuation where token.grammarText == "(":
            guard let group = parseParenthesizedExpression(depth: depth) else { return nil }
            return parseFinanceAmountSuffix(of: group)
        case .word:
            if token.grammarText == "prev" {
                cursor += 1
                return Expression(kind: .previous, range: token.range)
            }
            if LineReference.target(of: token.spelling) != nil {
                cursor += 1
                return Expression(kind: .variable(token.spelling), range: token.range)
            }
            let normalized = Self.normalizedFinanceWord(token.spelling)
            guard isIdentifier(token), !Self.financeReservedWords.contains(normalized) else { return nil }
            cursor += 1
            return Expression(kind: .variable(token.spelling), range: token.range)
        default:
            return nil
        }
    }

    private func isInvalidAmount(_ token: ParserLexeme) -> Bool {
        if case .invalid = token.kind, token.startsWithAmount { return true }
        return false
    }

    private mutating func parseFinanceNumericToken(
        diagnostic: inout Diagnostic?,
        scaleContext: VietnameseAmountContext = .ordinary
    ) -> Expression {
        if let token = current, isNumber(token) {
            return parseNumberWithScale(context: scaleContext).expression
        }
        let token = lexemes[cursor]
        if case let .invalid(reason) = token.kind, diagnostic == nil {
            diagnostic = Diagnostic(message: reason, range: token.range)
        }
        cursor += 1
        return Expression(kind: .number(0, scale: .unscaled), range: token.range)
    }

    /// Reads optional explicit currency/ticker after a numeric finance principal that may already have
    /// consumed a Vietnamese scale (`tr`, `triệu`, `tỷ`, `tỉ`, `nghìn`, `ngàn`, `củ`, `cành`, shorthand, or `rưỡi`).
    private mutating func parseFinanceAmountSuffix(of parsed: ParsedNumber) -> Expression {
        let base = parsed.expression
        if parsed.usedVietnameseScale {
            if let currencyToken = current, currencyToken.isWord,
               let explicitCode = Self.currencyCode(for: currencyToken.spelling) {
                lexemes[cursor].highlight = .currency
                cursor += 1
                return spanning(.money(base, currencyCode: explicitCode), from: base.range, through: currencyToken.range)
            }
            for scaleIndex in parsed.vietnameseScaleIndices {
                lexemes[scaleIndex].highlight = .currency
            }
            return Expression(kind: .money(base, currencyCode: "VND"), range: base.range)
        }
        return parseFinanceAmountSuffix(of: base)
    }

    /// Reads optional Vietnamese finance scale (`tr`, `triệu`, `tỷ`, `tỉ`, `nghìn`, `ngàn`, `củ`, `cành`)
    /// and/or explicit currency/ticker following an unscaled, invalid, or parenthesized principal.
    private mutating func parseFinanceAmountSuffix(of base: Expression) -> Expression {
        if let token = current, case let .ticker(ticker) = token.kind {
            cursor += 1
            let share = Expression(kind: .stock(ticker), range: token.range)
            return spanning(.binary(.multiply, left: base, right: share), from: base.range, through: token.range)
        }

        let isAlreadyScaled: Bool
        if case let .number(_, scale) = base.kind {
            isAlreadyScaled = scale != .unscaled
        } else {
            isAlreadyScaled = false
        }

        if !isAlreadyScaled, let scaleToken = current, scaleToken.isWord,
           let scale = Self.vietnameseScale(for: scaleToken.spelling) {
            let scaleIndex = cursor
            cursor += 1
            let scaled = applyFinanceScale(base, scale: scale, through: scaleToken.range)

            if let currencyToken = current, currencyToken.isWord,
               let explicitCode = Self.currencyCode(for: currencyToken.spelling) {
                lexemes[scaleIndex].highlight = .number
                lexemes[cursor].highlight = .currency
                cursor += 1
                return spanning(.money(scaled, currencyCode: explicitCode), from: base.range, through: currencyToken.range)
            }

            // Vietnamese scale units without another explicit currency denote VND in finance phrases.
            lexemes[scaleIndex].highlight = .currency
            return spanning(.money(scaled, currencyCode: "VND"), from: base.range, through: scaleToken.range)
        }

        if let currencyToken = current, currencyToken.isWord,
           let explicitCode = Self.currencyCode(for: currencyToken.spelling) {
            lexemes[cursor].highlight = .currency
            cursor += 1
            return spanning(.money(base, currencyCode: explicitCode), from: base.range, through: currencyToken.range)
        }

        return base
    }

    private mutating func parseFinanceScaleSuffix(of base: Expression, hasLeadingCurrency: Bool) -> Expression {
        if case let .number(_, scale) = base.kind, scale != .unscaled { return base }
        guard let scaleToken = current, scaleToken.isWord,
              let scale = Self.vietnameseScale(for: scaleToken.spelling) else {
            return base
        }
        lexemes[cursor].highlight = hasLeadingCurrency ? .number : .currency
        cursor += 1
        return applyFinanceScale(base, scale: scale, through: scaleToken.range)
    }

    private func applyFinanceScale(_ base: Expression, scale: NumberScale, through endRange: SourceRange) -> Expression {
        if case let .number(amount, .unscaled) = base.kind {
            return spanning(.number(amount, scale: scale), from: base.range, through: endRange)
        }
        let factor = Expression(kind: .number(scale.multiplier, scale: .unscaled), range: endRange)
        return spanning(.binary(.multiply, left: base, right: factor), from: base.range, through: endRange)
    }

    /// True when the token at `index` can begin the next slot after a finance principal
    /// (currency, monthly deposit qualifier, rate, or term).
    func isValidFinancePrincipalFollower(at index: Int) -> Bool {
        guard index < codeEnd else { return false }
        let token = lexemes[index]
        let nextToken = index + 1 < codeEnd ? lexemes[index + 1] : nil

        if token.isTicker { return true }
        if token.isWord, Self.currencyCode(for: token.spelling) != nil { return true }

        if token.grammarText == "/", let period = nextToken, period.isWord,
           Self.financeSingularMonthWords.contains(Self.normalizedFinanceWord(period.spelling)) {
            return true
        }
        if token.isWord, ["mỗi", "moi"].contains(Self.normalizedFinanceWord(token.spelling)),
           let period = nextToken, period.isWord,
           Self.financeSingularMonthWords.contains(Self.normalizedFinanceWord(period.spelling)) {
            return true
        }

        if token.isWord {
            let normalized = Self.normalizedFinanceWord(token.spelling)
            if normalized == "lãi" || normalized == "lai" || normalized == "trong" {
                return true
            }
            if (normalized == "kỳ" || normalized == "ky"),
               let second = nextToken, second.isWord,
               ["hạn", "han"].contains(Self.normalizedFinanceWord(second.spelling)) {
                return true
            }
            if LineReference.target(of: token.spelling) != nil {
                return true
            }
        }

        if token.grammarText == "(" { return true }

        var valueIndex = index
        if ["+", "-", "−"].contains(token.grammarText) {
            valueIndex += 1
        }
        guard valueIndex < codeEnd else { return false }
        let valueToken = lexemes[valueIndex]
        if valueToken.grammarText == "(" { return true }
        guard isNumber(valueToken) || isInvalidAmount(valueToken) else { return false }
        let afterValue = valueIndex + 1 < codeEnd ? lexemes[valueIndex + 1] : nil
        if afterValue?.grammarText == "%" { return true }
        if let unit = afterValue, unit.isWord, Self.financeTermUnit(for: unit.spelling) != nil {
            return true
        }
        return false
    }

    private mutating func tryParseFinanceRate(depth: Int) -> ParsedRate? {
        let savedCursor = cursor
        let savedLexemes = lexemes

        func fail() -> ParsedRate? {
            cursor = savedCursor
            lexemes = savedLexemes
            return nil
        }

        // Optional rate lead-in: `lãi suất` or `lãi`.
        if let word = current, word.isWord, ["lãi", "lai"].contains(Self.normalizedFinanceWord(word.spelling)) {
            lexemes[cursor].highlight = .keyword
            cursor += 1
            if let second = current, second.isWord, ["suất", "suat"].contains(Self.normalizedFinanceWord(second.spelling)) {
                lexemes[cursor].highlight = .keyword
                cursor += 1
            }
        }

        guard let token = current else { return fail() }

        // A `lineN` reference is accepted as a rate only when it is not immediately followed by a term unit.
        if token.isWord, LineReference.target(of: token.spelling) != nil {
            if let following = peek(1), following.isWord, Self.financeTermUnit(for: following.spelling) != nil {
                return fail()
            }
            cursor += 1
            return (Expression(kind: .variable(token.spelling), range: token.range), nil)
        }

        let signToken: ParserLexeme?
        if ["+", "-", "−"].contains(token.grammarText) {
            signToken = token
            cursor += 1
        } else {
            signToken = nil
        }

        var diagnostic: Diagnostic?
        let rateValue: Expression
        if let currentToken = current, isNumber(currentToken) || isInvalidAmount(currentToken) {
            rateValue = parseFinanceNumericToken(diagnostic: &diagnostic)
        } else if current?.grammarText == "(", let group = parseParenthesizedExpression(depth: depth) {
            rateValue = group
        } else {
            return fail()
        }

        let signedRateValue: Expression
        if let sign = signToken {
            let operation: UnaryOperator = sign.grammarText == "+" ? .plus : .minus
            signedRateValue = spanning(.unary(operation, operand: rateValue), from: sign.range, through: rateValue.range)
        } else {
            signedRateValue = rateValue
        }

        guard let percent = current, percent.grammarText == "%" else { return fail() }
        cursor += 1
        let rateExpression = spanning(.percentage(signedRateValue), from: signedRateValue.range, through: percent.range)

        // Optional explicit period qualifier right after `%`: `/năm` is accepted; `/tháng` is explicitly rejected.
        if let slash = current, slash.grammarText == "/",
           let period = peek(1), period.isWord {
            let normalizedPeriod = Self.normalizedFinanceWord(period.spelling)
            if Self.financeAnnualQualifierWords.contains(normalizedPeriod) {
                lexemes[cursor].highlight = .operator
                lexemes[cursor + 1].highlight = .unit
                cursor += 2
            } else if Self.financeNonAnnualQualifierWords.contains(normalizedPeriod) {
                lexemes[cursor].highlight = .operator
                lexemes[cursor + 1].highlight = .unit
                let range = SourceRange(location: slash.range.location, length: period.end - slash.range.location)
                cursor += 2
                if diagnostic == nil {
                    diagnostic = Diagnostic(message: "Only annual interest rates are supported", range: range)
                }
            }
        }

        return (rateExpression, diagnostic)
    }

    private mutating func tryParseFinanceTerm(depth: Int, requireKyHan: Bool = false) -> ParsedTerm? {
        let savedCursor = cursor
        let savedLexemes = lexemes

        func fail() -> ParsedTerm? {
            cursor = savedCursor
            lexemes = savedLexemes
            return nil
        }

        // Optional term lead-in: `trong` or `kỳ hạn` (or required `kỳ hạn` for compounding periods).
        var sawKyHan = false
        if let word = current, word.isWord {
            let normalized = Self.normalizedFinanceWord(word.spelling)
            if !requireKyHan, normalized == "trong" {
                lexemes[cursor].highlight = .keyword
                cursor += 1
            } else if (normalized == "kỳ" || normalized == "ky"),
                      let second = peek(1), second.isWord,
                      ["hạn", "han"].contains(Self.normalizedFinanceWord(second.spelling)) {
                lexemes[cursor].highlight = .keyword
                lexemes[cursor + 1].highlight = .keyword
                cursor += 2
                sawKyHan = true
            }
        }
        if requireKyHan && !sawKyHan { return fail() }

        guard let token = current else { return fail() }
        let signToken: ParserLexeme?
        if ["+", "-", "−"].contains(token.grammarText) {
            signToken = token
            cursor += 1
        } else {
            signToken = nil
        }

        var diagnostic: Diagnostic?
        let termValue: Expression
        if let currentToken = current, isNumber(currentToken) || isInvalidAmount(currentToken) {
            termValue = parseFinanceNumericToken(diagnostic: &diagnostic)
        } else if current?.grammarText == "(", let group = parseParenthesizedExpression(depth: depth) {
            termValue = group
        } else if let currentToken = current, currentToken.isWord, LineReference.target(of: currentToken.spelling) != nil {
            cursor += 1
            termValue = Expression(kind: .variable(currentToken.spelling), range: currentToken.range)
        } else {
            return fail()
        }

        guard let unitToken = current, unitToken.isWord,
              let unit = Self.financeTermUnit(for: unitToken.spelling) else {
            return fail()
        }
        lexemes[cursor].highlight = .unit
        cursor += 1

        let signedTerm: Expression
        if let sign = signToken {
            let operation: UnaryOperator = sign.grammarText == "+" ? .plus : .minus
            signedTerm = spanning(.unary(operation, operand: termValue), from: sign.range, through: termValue.range)
        } else {
            signedTerm = termValue
        }

        return (signedTerm, unit, diagnostic)
    }

    private mutating func parseParenthesizedExpression(depth: Int) -> Expression? {
        guard let opening = current, opening.grammarText == "(" else { return nil }
        let savedCursor = cursor
        let savedLexemes = lexemes
        cursor += 1
        guard let inner = try? parseExpression(minimum: 1, depth: depth + 1),
              let closing = current, closing.grammarText == ")" else {
            cursor = savedCursor
            lexemes = savedLexemes
            return nil
        }
        cursor += 1
        return spanning(inner.kind, from: opening.range, through: closing.range)
    }

    private static func normalizedFinanceWord(_ spelling: String) -> String {
        normalizedVietnameseWord(spelling)
    }

    private static func financeTermUnit(for spelling: String) -> FinanceTermUnit? {
        let normalized = normalizedFinanceWord(spelling)
        if financeMonthWords.contains(normalized) { return .months }
        if financeYearWords.contains(normalized) { return .years }
        return nil
    }
}
