import Foundation

extension NumberScale {
    var exponent: Int {
        switch self {
        case .unscaled: return 0
        case .thousand: return 3
        case .million: return 6
        case .billion: return 9
        }
    }

    var multiplier: Decimal {
        switch self {
        case .unscaled: return 1
        case .thousand: return 1_000
        case .million: return 1_000_000
        case .billion: return 1_000_000_000
        }
    }
}

extension LineExpressionParser {
    enum VietnameseAmountContext {
        case ordinary
        case financePrincipal
        case salaryAmount
    }

    struct ParsedNumber {
        let expression: Expression
        /// True when a Vietnamese scale unit (`tr`, `triệu`, `tỷ`, `tỉ`, `nghìn`, `ngàn`, `củ`, `cành`)
        /// was consumed. Finance phrases use this to default to VND unless another currency follows.
        let usedVietnameseScale: Bool
        /// Token indices of the Vietnamese scale unit words, so finance phrases can highlight them as `.currency`.
        let vietnameseScaleIndices: [Int]
    }

    private static let decimalLocale = Locale(identifier: "en_US_POSIX")
    private static let halfFraction = Decimal(string: "0.5", locale: Locale(identifier: "en_US_POSIX"))!

    private static let vietnameseThousandWords: Set<String> = [
        "nghìn", "nghin", "ngàn", "ngan", "cành", "canh",
    ]
    private static let vietnameseMillionWords: Set<String> = [
        "tr", "triệu", "trieu", "củ", "cu",
    ]
    private static let vietnameseBillionWords: Set<String> = [
        "tỷ", "tỉ", "ty", "ti",
    ]
    private static let vietnameseHalfWords: Set<String> = [
        "rưỡi", "ruoi",
    ]

    static func normalizedVietnameseWord(_ spelling: String) -> String {
        spelling.precomposedStringWithCanonicalMapping.lowercased().precomposedStringWithCanonicalMapping
    }

    static func vietnameseScale(for spelling: String) -> NumberScale? {
        vietnameseScale(forNormalized: normalizedVietnameseWord(spelling))
    }

    private static func vietnameseScale(forNormalized normalized: String) -> NumberScale? {
        if vietnameseThousandWords.contains(normalized) { return .thousand }
        if vietnameseMillionWords.contains(normalized) { return .million }
        if vietnameseBillionWords.contains(normalized) { return .billion }
        return nil
    }

    private static func isVietnameseHalfWord(_ spelling: String) -> Bool {
        vietnameseHalfWords.contains(normalizedVietnameseWord(spelling))
    }

    /// Splits a glued scale+digits word such as `tr2`, `tr250`, `tỷ2`, `củ5`, or `cành5`.
    private static func splitVietnameseScaleWithDigits(_ spelling: String) -> (scale: NumberScale, trailingDigits: String)? {
        let normalized = normalizedVietnameseWord(spelling)
        guard let firstDigit = normalized.firstIndex(where: isAsciiDigit) else { return nil }
        let prefix = String(normalized[..<firstDigit])
        let suffix = String(normalized[firstDigit...])
        guard !suffix.isEmpty, isPureAsciiDigits(suffix),
              let scale = vietnameseScale(forNormalized: prefix),
              (1...scale.exponent).contains(suffix.count) else {
            return nil
        }
        return (scale, suffix)
    }

    private static func isAsciiDigit(_ character: Character) -> Bool {
        guard let ascii = character.asciiValue else { return false }
        return (48...57).contains(ascii)
    }

    private static func isPureAsciiDigits(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy(isAsciiDigit)
    }

    private static func trailingFraction(_ digits: String) -> Decimal? {
        guard isPureAsciiDigits(digits) else { return nil }
        return Decimal(string: "0.\(digits)", locale: decimalLocale)
    }

    /// Reads the number at the cursor plus any existing scale (`K`, `M`) or Vietnamese amount shorthand.
    mutating func parseNumberWithScale(context: VietnameseAmountContext) -> ParsedNumber {
        guard case let .number(decimal, scale) = lexemes[cursor].kind else {
            preconditionFailure("parseNumberWithScale() requires a number token")
        }
        let token = lexemes[cursor]
        cursor += 1
        if scale == .unscaled {
            if let word = current, word.isWord, let wordScale = Self.scaleWords[word.spelling] {
                lexemes[cursor].highlight = .number
                cursor += 1
                let expr = Expression(
                    kind: .number(decimal, scale: wordScale),
                    range: SourceRange(location: token.range.location, length: word.end - token.range.location)
                )
                return ParsedNumber(expression: expr, usedVietnameseScale: false, vietnameseScaleIndices: [])
            }
            if let parsed = tryParseVietnameseScale(baseToken: token, baseDecimal: decimal, context: context) {
                return parsed
            }
        }
        return ParsedNumber(
            expression: Expression(kind: .number(decimal, scale: scale), range: token.range),
            usedVietnameseScale: false,
            vietnameseScaleIndices: []
        )
    }

    private mutating func tryParseVietnameseScale(
        baseToken: ParserLexeme,
        baseDecimal: Decimal,
        context: VietnameseAmountContext
    ) -> ParsedNumber? {
        guard let unitToken = current, unitToken.isWord, unitToken.highlight == .identifier else { return nil }

        let savedCursor = cursor
        let savedLexemes = lexemes
        let baseHasDecimal = baseToken.spelling.contains(separators.decimal)

        func fail() -> ParsedNumber? {
            cursor = savedCursor
            lexemes = savedLexemes
            return nil
        }

        // 1. Glued scale + trailing digits: `1tr2`, `1tr25`, `1tr250`, `1tỷ2`, `1củ5`, `1cành5`.
        if !baseHasDecimal, let (scale, trailingDigits) = Self.splitVietnameseScaleWithDigits(unitToken.spelling) {
            let unitIndex = cursor
            lexemes[unitIndex].highlight = .number
            cursor += 1
            guard isValidVietnameseScaleFollower(at: cursor, context: context),
                  let fraction = Self.trailingFraction(trailingDigits) else {
                return fail()
            }
            let combined = baseDecimal + fraction
            let range = SourceRange(location: baseToken.range.location, length: unitToken.end - baseToken.range.location)
            return ParsedNumber(
                expression: Expression(kind: .number(combined, scale: scale), range: range),
                usedVietnameseScale: true,
                vietnameseScaleIndices: [unitIndex]
            )
        }

        // 2. Pure Vietnamese scale unit word: `tr`, `triệu`, `tỷ`, `tỉ`, `nghìn`, `ngàn`, `củ`, `cành`.
        guard let scale = Self.vietnameseScale(for: unitToken.spelling) else { return nil }
        let unitIndex = cursor
        lexemes[unitIndex].highlight = .number
        cursor += 1
        var scaleIndices = [unitIndex]
        var lastEnd = unitToken.end

        if !baseHasDecimal {
            // 2a. `rưỡi` / `ruoi` adds half of this unit: `2 triệu rưỡi`, `1 tỷ rưỡi`, `4 củ rưỡi`.
            if let halfToken = current, halfToken.isWord, halfToken.highlight == .identifier,
               Self.isVietnameseHalfWord(halfToken.spelling) {
                lexemes[cursor].highlight = .number
                lastEnd = halfToken.end
                cursor += 1
                guard isValidVietnameseScaleFollower(at: cursor, context: context) else { return fail() }
                let combined = baseDecimal + Self.halfFraction
                let range = SourceRange(location: baseToken.range.location, length: lastEnd - baseToken.range.location)
                return ParsedNumber(
                    expression: Expression(kind: .number(combined, scale: scale), range: range),
                    usedVietnameseScale: true,
                    vietnameseScaleIndices: scaleIndices
                )
            }

            // 2b. Additive spoken form with strictly decreasing scales: `1 tỷ 200 triệu`, `2tr 500K`.
            var additiveTotal: Decimal?
            var currentScale = scale
            var lastSubWasVietnamese = false
            var lastSubHasDecimal = false
            while let sub = peekAdditiveSubComponent(smallerThan: currentScale) {
                let componentValue = DecimalArithmetic.multiply(sub.amount, sub.scale.multiplier)
                guard !componentValue.isNaN, componentValue >= 0, componentValue < currentScale.multiplier else { break }
                let baseTotal = additiveTotal ?? DecimalArithmetic.multiply(baseDecimal, scale.multiplier)
                let nextTotal = baseTotal + componentValue
                guard !baseTotal.isNaN, !nextTotal.isNaN else { break }
                additiveTotal = nextTotal
                lexemes[cursor].highlight = .number
                if let subUnitIndex = sub.unitTokenIndex {
                    lexemes[subUnitIndex].highlight = .number
                    if sub.isVietnameseScale {
                        scaleIndices.append(subUnitIndex)
                    }
                    lastEnd = lexemes[subUnitIndex].end
                    cursor = subUnitIndex + 1
                } else {
                    lastEnd = lexemes[cursor].end
                    cursor += 1
                }
                currentScale = sub.scale
                lastSubWasVietnamese = sub.isVietnameseScale
                lastSubHasDecimal = sub.hasDecimal
            }

            if var total = additiveTotal {
                if lastSubWasVietnamese, !lastSubHasDecimal,
                   let halfToken = current, halfToken.isWord, halfToken.highlight == .identifier,
                   Self.isVietnameseHalfWord(halfToken.spelling) {
                    let halfValue = DecimalArithmetic.multiply(Self.halfFraction, currentScale.multiplier)
                    let withHalf = total + halfValue
                    if !halfValue.isNaN, !withHalf.isNaN {
                        total = withHalf
                        lexemes[cursor].highlight = .number
                        lastEnd = halfToken.end
                        cursor += 1
                    }
                }
                guard isValidVietnameseScaleFollower(at: cursor, context: context) else { return fail() }
                let range = SourceRange(location: baseToken.range.location, length: lastEnd - baseToken.range.location)
                return ParsedNumber(
                    expression: Expression(kind: .number(total, scale: .unscaled), range: range),
                    usedVietnameseScale: true,
                    vietnameseScaleIndices: scaleIndices
                )
            }

            // 2c. Spaced trailing-digit shorthand: `1 tỷ 2`, `2 tỷ 35`, `1tr 250`, `1 củ 2`.
            if let digitToken = current,
               case .number(_, .unscaled) = digitToken.kind,
               Self.isPureAsciiDigits(digitToken.spelling),
               (1...scale.exponent).contains(digitToken.spelling.count),
               isValidVietnameseScaleFollower(at: cursor + 1, context: context),
               let fraction = Self.trailingFraction(digitToken.spelling) {
                lexemes[cursor].highlight = .number
                lastEnd = digitToken.end
                cursor += 1
                let combined = baseDecimal + fraction
                let range = SourceRange(location: baseToken.range.location, length: lastEnd - baseToken.range.location)
                return ParsedNumber(
                    expression: Expression(kind: .number(combined, scale: scale), range: range),
                    usedVietnameseScale: true,
                    vietnameseScaleIndices: scaleIndices
                )
            }
        }

        // 2d. Plain scaled unit: `2tr`, `2 triệu`, `1,5tr`, `3 tỷ`, `18 củ`, `500 cành`.
        guard isValidVietnameseScaleFollower(at: cursor, context: context) else { return fail() }
        let range = SourceRange(location: baseToken.range.location, length: lastEnd - baseToken.range.location)
        return ParsedNumber(
            expression: Expression(kind: .number(baseDecimal, scale: scale), range: range),
            usedVietnameseScale: true,
            vietnameseScaleIndices: scaleIndices
        )
    }

    private struct AdditiveSubComponent {
        let amount: Decimal
        let scale: NumberScale
        let unitTokenIndex: Int?
        let isVietnameseScale: Bool
        let hasDecimal: Bool
    }

    private func peekAdditiveSubComponent(smallerThan currentScale: NumberScale) -> AdditiveSubComponent? {
        guard let numToken = current, case let .number(amount, lexedScale) = numToken.kind else { return nil }
        let hasDecimal = numToken.spelling.contains(separators.decimal)
        if lexedScale != .unscaled {
            guard lexedScale.exponent < currentScale.exponent else { return nil }
            return AdditiveSubComponent(
                amount: amount,
                scale: lexedScale,
                unitTokenIndex: nil,
                isVietnameseScale: false,
                hasDecimal: hasDecimal
            )
        }
        guard let nextWord = peek(1), nextWord.isWord, nextWord.highlight == .identifier else { return nil }
        if let existingScale = Self.scaleWords[nextWord.spelling], existingScale.exponent < currentScale.exponent {
            return AdditiveSubComponent(
                amount: amount,
                scale: existingScale,
                unitTokenIndex: cursor + 1,
                isVietnameseScale: false,
                hasDecimal: hasDecimal
            )
        }
        if let vnScale = Self.vietnameseScale(for: nextWord.spelling), vnScale.exponent < currentScale.exponent {
            return AdditiveSubComponent(
                amount: amount,
                scale: vnScale,
                unitTokenIndex: cursor + 1,
                isVietnameseScale: true,
                hasDecimal: hasDecimal
            )
        }
        return nil
    }

    private func isValidVietnameseScaleFollower(at index: Int, context: VietnameseAmountContext) -> Bool {
        switch context {
        case .ordinary:
            return isValidOrdinaryVietnameseScaleFollower(at: index)
        case .financePrincipal:
            return isValidFinancePrincipalFollower(at: index)
        case .salaryAmount:
            return isValidSalaryAmountFollower(at: index)
        }
    }

    /// A Vietnamese unit word counts as a scale in an ordinary expression only when what follows is:
    /// - end of line, a `#tag`, or a comment (`index >= codeEnd`),
    /// - a closing parenthesis `)`,
    /// - an inline parenthetical label `(word+)`,
    /// - a binary/infix operator (`+`, `-`, `−`, `*`, `×`, `/`, `÷`, `^`, `plus`, `minus`, `mod`, `modulo`,
    ///   `%` when starting modulo, or `x`/`X` when followed by an operand),
    /// - `as` (for `as a % of`),
    /// - `to` / `in` when followed by a currency (e.g. `₫2tr to USD`),
    /// - an explicit currency (`vnd`, `VND`, `₫`, `USD`, `EUR`, coins, ...) or stock ticker (`$FPT`).
    func isValidOrdinaryVietnameseScaleFollower(at index: Int) -> Bool {
        guard index < codeEnd else { return true }
        let token = lexemes[index]
        let nextToken = index + 1 < codeEnd ? lexemes[index + 1] : nil

        if token.grammarText == ")" { return true }
        if inlineLabelEnd(at: index) != nil { return true }

        if token.highlight == .operator {
            if token.grammarText == "=" { return false }
            if token.grammarText == "%" { return canStartModuloOperand(nextToken) }
            return true
        }
        if (token.grammarText == "x" || token.grammarText == "X"), canStartOperand(nextToken) {
            return true
        }
        if token.grammarText == "as" {
            return true
        }
        if (token.grammarText == "to" || token.grammarText == "in"),
           let destination = nextToken, destination.isWord, Self.currencyCode(for: destination.spelling) != nil {
            return true
        }
        // `50tr sang chỉ vàng`
        if ["to", "in", "sang"].contains(token.grammarText), goldPhrase(at: index + 1, needsWeight: goldNeedsWeight) != nil {
            return true
        }
        if token.isTicker { return true }
        if token.isWord, Self.currencyCode(for: token.spelling) != nil { return true }

        return false
    }
}
