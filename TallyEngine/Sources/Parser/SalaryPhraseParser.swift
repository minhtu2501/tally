import Foundation

/// Which way a salary phrase works: from the gross to what the employee takes home, or back.
public enum SalaryDirection: Equatable, Sendable {
    /// `lương gross 30tr`: the value is the net salary.
    case grossToNet
    /// `lương net 25tr`, `lương thực nhận 25tr`: the value is the gross salary that pays that net.
    case netToGross
}

/// `lương gross 30tr 2 người phụ thuộc vùng 2`, as written.
public struct SalaryPhrase: Equatable, Sendable {
    public let direction: SalaryDirection
    /// The monthly gross or net salary, in dong.
    public let amount: Expression
    public let dependants: Int
    /// `vùng 1` to `vùng 4`, or nil when the line names no region.
    public let region: Int?
    /// A dependant count or a region that can't be, as in `vùng 5`. The phrase reads as if it were right, so the
    /// line is what it would be then; the mistake is reported when the line is worked out.
    public let mistake: Diagnostic?

    public init(direction: SalaryDirection, amount: Expression, dependants: Int = 0, region: Int? = nil,
                mistake: Diagnostic? = nil) {
        self.direction = direction
        self.amount = amount
        self.dependants = dependants
        self.region = region
        self.mistake = mistake
    }
}

extension LineExpressionParser {
    private static let salaryHeadWords: Set<String> = ["lương", "luong"]
    private static let salaryDependantWords: Set<String> = ["phụ", "phu"]
    private static let salaryDependantSecondWords: Set<String> = ["thuộc", "thuoc"]
    private static let salaryPersonWords: Set<String> = ["người", "nguoi"]
    private static let salaryRegionWords: Set<String> = ["vùng", "vung"]
    private static let salaryRomanRegions: [String: Int] = ["i": 1, "ii": 2, "iii": 3, "iv": 4]
    /// Words of the phrase itself, never an amount held in a variable.
    private static let salaryReservedWords: Set<String> = [
        "phụ", "phu", "thuộc", "thuoc", "người", "nguoi", "vùng", "vung",
    ]

    /// Reads `lương gross <amount> [<n> [người] phụ thuộc] [vùng <1–4>]`, or `lương net` / `lương thực nhận`
    /// in place of `lương gross`. Leaves the parser exactly as it was, so the line reads as it did before salary
    /// phrases, unless the whole phrase is there and what follows it can follow an amount.
    mutating func tryParseSalaryExpression(depth: Int) -> Expression? {
        guard let first = current, first.isWord,
              Self.salaryHeadWords.contains(Self.normalizedVietnameseWord(first.spelling)) else { return nil }
        // Everything a nested parse may have changed, flags included, so a phrase that isn't one leaves no trace.
        let saved = self

        func restore() -> Expression? {
            self = saved
            return nil
        }

        func word(at offset: Int) -> String? {
            guard let token = peek(offset), token.isWord else { return nil }
            return Self.normalizedVietnameseWord(token.spelling)
        }

        let direction: SalaryDirection
        let headCount: Int
        switch word(at: 1) {
        case "gross":
            (direction, headCount) = (.grossToNet, 2)
        case "net":
            (direction, headCount) = (.netToGross, 2)
        case "thực", "thuc":
            guard let third = word(at: 2), ["nhận", "nhan"].contains(third) else { return nil }
            (direction, headCount) = (.netToGross, 3)
        default:
            return nil
        }
        for offset in 0..<headCount { lexemes[cursor + offset].highlight = .keyword }
        cursor += headCount

        guard let amount = parseSalaryAmount(depth: depth + 1) else { return restore() }

        var diagnostic: Diagnostic?
        var dependants = 0
        if let count = current, isNumber(count), let length = salaryDependantWordCount(at: cursor + 1) {
            if case let .number(value, .unscaled) = count.kind, value >= 0, value <= 99, value == Decimal(NSDecimalNumber(decimal: value).intValue) {
                dependants = NSDecimalNumber(decimal: value).intValue
            } else {
                diagnostic = Diagnostic(message: "The number of dependants must be a whole number from 0 to 99", range: count.range)
            }
            for offset in 1...length { lexemes[cursor + offset].highlight = .keyword }
            cursor += 1 + length
        }

        var region: Int?
        if let regionWord = current, regionWord.isWord,
           Self.salaryRegionWords.contains(Self.normalizedVietnameseWord(regionWord.spelling)),
           let value = peek(1) {
            let roman = value.isWord ? Self.salaryRomanRegions[value.grammarText] : nil
            if case let .number(number, .unscaled) = value.kind, [1, 2, 3, 4].contains(number) {
                region = NSDecimalNumber(decimal: number).intValue
            } else if let roman {
                region = roman
            } else if isNumber(value) {
                if diagnostic == nil {
                    diagnostic = Diagnostic(message: "The region must be vùng 1, 2, 3 or 4", range: value.range)
                }
            } else {
                return restore()
            }
            lexemes[cursor].highlight = .keyword
            lexemes[cursor + 1].highlight = .number
            cursor += 2
        }

        guard isAtSalaryBoundary() else { return restore() }
        let phrase = SalaryPhrase(direction: direction, amount: amount, dependants: dependants, region: region,
                                  mistake: diagnostic)
        return spanning(.salary(phrase), from: first.range, through: lexemes[cursor - 1].range)
    }

    /// `phụ thuộc` or `người phụ thuộc` starting at `index`: how many words, or nil.
    private func salaryDependantWordCount(at index: Int) -> Int? {
        func word(_ index: Int) -> String? {
            guard index < codeEnd, lexemes[index].isWord else { return nil }
            return Self.normalizedVietnameseWord(lexemes[index].spelling)
        }
        var index = index
        var count = 0
        if let person = word(index), Self.salaryPersonWords.contains(person) {
            index += 1
            count += 1
        }
        guard let first = word(index), Self.salaryDependantWords.contains(first),
              let second = word(index + 1), Self.salaryDependantSecondWords.contains(second) else { return nil }
        return count + 2
    }

    /// The amount after `lương gross`: `30tr`, `30 triệu`, `30000000`, `₫30tr`, a variable, `prev`, `line3` or
    /// a calculation in parentheses. A Vietnamese scale makes it dong, as in finance phrases.
    private mutating func parseSalaryAmount(depth: Int) -> Expression? {
        guard let token = current else { return nil }
        switch token.kind {
        case .number:
            let parsed = parseNumberWithScale(context: .salaryAmount)
            for index in parsed.vietnameseScaleIndices { lexemes[index].highlight = .currency }
            let amount = parseSalaryCurrency(after: parsed.expression)
            // As in finance phrases, `30tr` and `30 triệu` are dong; `30000000` stays a number.
            if parsed.usedVietnameseScale, amount == parsed.expression {
                return Expression(kind: .money(amount, currencyCode: "VND"), range: amount.range)
            }
            return amount
        case .word where token.spelling == "₫" && peek(1).map(isNumber) == true:
            lexemes[cursor].highlight = .currency
            cursor += 1
            let parsed = parseNumberWithScale(context: .salaryAmount)
            for index in parsed.vietnameseScaleIndices { lexemes[index].highlight = .currency }
            return spanning(.money(parsed.expression, currencyCode: "VND"), from: token.range, through: parsed.expression.range)
        case .punctuation where token.grammarText == "(":
            let saved = self
            cursor += 1
            guard let inner = try? parseExpression(minimum: 1, depth: depth + 1),
                  let closing = current, closing.grammarText == ")" else {
                self = saved
                return nil
            }
            cursor += 1
            return parseSalaryCurrency(after: spanning(inner.kind, from: token.range, through: closing.range))
        case .word:
            if token.grammarText == "prev" {
                cursor += 1
                return Expression(kind: .previous, range: token.range)
            }
            guard isIdentifier(token), !Self.salaryReservedWords.contains(Self.normalizedVietnameseWord(token.spelling)) else {
                return nil
            }
            cursor += 1
            return Expression(kind: .variable(token.spelling), range: token.range)
        default:
            return nil
        }
    }

    /// `30tr vnd`, `30.000.000 ₫`: a currency written after the amount. Any other currency is an error later.
    private mutating func parseSalaryCurrency(after amount: Expression) -> Expression {
        guard let token = current, token.isWord, let code = Self.currencyCode(for: token.spelling) else { return amount }
        lexemes[cursor].highlight = .currency
        cursor += 1
        return spanning(.money(amount, currencyCode: code), from: amount.range, through: token.range)
    }

    /// Whether a Vietnamese scale such as `tr` after a salary amount is one: the phrase or the line goes on as it can.
    func isValidSalaryAmountFollower(at index: Int) -> Bool {
        guard index < codeEnd else { return true }
        let token = lexemes[index]
        if isNumber(token), salaryDependantWordCount(at: index + 1) != nil { return true }
        if token.isWord, Self.salaryRegionWords.contains(Self.normalizedVietnameseWord(token.spelling)) { return true }
        return isValidOrdinaryVietnameseScaleFollower(at: index)
    }

    /// The phrase ends the line, or an operator or a conversion goes on from its value.
    private func isAtSalaryBoundary() -> Bool {
        guard let token = current else { return true }
        if token.grammarText == ")" { return true }
        if token.highlight == .operator {
            if token.grammarText == "%" { return canStartModuloOperand(peek(1)) }
            return token.grammarText != "="
        }
        return ["in", "to", "as", "x", "plus", "minus", "mod", "modulo", "sang"].contains(token.grammarText)
    }
}
