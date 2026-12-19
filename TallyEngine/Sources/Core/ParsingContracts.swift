import Foundation

public struct Token: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case number, date, identifier, keyword, unit, currency, timeZone
        case `operator`, delimiter, comment, header, invalid
        /// A `#tag`, including its number sign.
        case tag
        /// `line3`, a reference to another line's result.
        case reference
    }

    public let kind: Kind
    /// Line-local UTF-16 coordinates.
    public let range: SourceRange

    public init(kind: Kind, range: SourceRange) {
        self.kind = kind
        self.range = range
    }
}

public struct Diagnostic: Error, Equatable, Sendable {
    public let message: String
    /// Line-local UTF-16 coordinates, when a specific span can be identified.
    public let range: SourceRange?

    public init(message: String, range: SourceRange? = nil) {
        self.message = message
        self.range = range
    }
}

public protocol Parser: Sendable {
    /// Classifies and tokenizes a physical line without evaluation state or providers.
    func parse(_ line: SourceLine) -> ParsedLine
}

public struct ParsedLine: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case expression(Expression)
        case assignment(name: String, expression: Expression)
        case aggregate(Aggregation)
        case blank, comment, header
        case error(Diagnostic)
    }

    public let kind: Kind
    public let tokens: [Token]
    /// When true, an evaluation failure presents the line as plain note text (no result, no error).
    /// Set for `Label: …` lines and numbers with note shorthand such as `150tr`.
    public let fallsBackToText: Bool
    /// The tokens to show instead when the line falls back to text.
    public let textTokens: [Token]
    /// The line's `#tags` as `TagName` keys, each listed once.
    public let tags: [String]
    /// The line calculates with a tag total, so it never counts toward another total.
    public let usesTagTotal: Bool
    /// The line starts with `#` and is more than a tag total, as in `#food total / 2`. It stays a
    /// heading unless it calculates.
    public let isHeadingWithoutResult: Bool
    /// The name in `name = expression`, even when the expression has an error.
    public let assignedName: String?
    /// Words such as `line3` in the calculation. An assigned variable with that name still wins.
    public let references: [LineReference]

    public init(
        kind: Kind, tokens: [Token] = [], fallsBackToText: Bool = false, textTokens: [Token] = [],
        tags: [String] = [], usesTagTotal: Bool = false, isHeadingWithoutResult: Bool = false,
        assignedName: String? = nil, references: [LineReference] = []
    ) {
        self.kind = kind
        self.tokens = tokens
        self.fallsBackToText = fallsBackToText
        self.textTokens = textTokens
        self.tags = tags
        self.usesTagTotal = usesTagTotal
        self.isHeadingWithoutResult = isHeadingWithoutResult
        self.assignedName = assignedName
        self.references = references
    }
}

public enum Aggregation: Equatable, Sendable {
    case sum, total, average
}

/// An AST node and its line-local UTF-16 span.
public struct Expression: Equatable, Sendable {
    public indirect enum Kind: Equatable, Sendable {
        case number(Decimal, scale: NumberScale)
        case variable(String)
        case previous
        case unary(UnaryOperator, operand: Expression)
        case binary(BinaryOperator, left: Expression, right: Expression)
        case percentage(Expression)
        /// Both percentOf and percentChange consume the fractional value of the percentage node.
        case percentOf(percent: Expression, base: Expression)
        case percentChange(base: Expression, percent: Expression, direction: PercentChange)
        /// Evaluates to Value.percentage(part / whole). A zero whole produces a line diagnostic.
        case percentRatio(part: Expression, whole: Expression)
        case quantity(Expression, unit: String)
        case money(Expression, currencyCode: String)
        /// The price of one share. `100 $FPT` multiplies it.
        case stock(StockTicker)
        case date(DateExpression)
        case conversion(Expression, to: ConversionTarget)
        /// `#tag total`: aggregates the tagged lines above. `tag` is a `TagName` key.
        case tagTotal(Aggregation, tag: String)
        /// Vietnamese finance phrases (loan payments, total loan cost, simple/compound interest, savings).
        case finance(
            FinanceOperation,
            principal: Expression,
            annualRate: Expression,
            term: Expression,
            termUnit: FinanceTermUnit,
            compoundingPeriod: FinanceCompoundingPeriod? = nil
        )
    }

    public let kind: Kind
    public let range: SourceRange

    public init(kind: Kind, range: SourceRange) {
        self.kind = kind
        self.range = range
    }
}

public enum NumberScale: Equatable, Sendable {
    case unscaled, thousand, million, billion
}

public enum UnaryOperator: Equatable, Sendable {
    case plus, minus
}

public enum BinaryOperator: Equatable, Sendable {
    case add, subtract, multiply, divide, power, modulo
}

public enum PercentChange: Equatable, Sendable {
    case increase, decrease
}

public enum ConversionTarget: Equatable, Sendable {
    case unit(String)
    case currency(String)
    case timeZone(String)
    /// Resolves an ambiguous destination using the operand's value type.
    case symbol(String)
}

public enum DateExpression: Equatable, Sendable {
    case now, today, tomorrow, yesterday
    /// The original date text and an optional explicit zone for date resolution.
    case literal(String, timeZone: String?)
}

public enum FinanceOperation: Equatable, Sendable {
    /// Fixed equal end-of-month installment covering principal and interest.
    case monthlyLoanPayment
    /// Standalone simple interest over the term (`P * r * n / 12`).
    case simpleInterest
    /// Savings deposit final balance (principal plus compounded interest).
    case savingsBalance
    /// Standalone compound interest over the term.
    case compoundInterest
    /// Regular monthly saving final balance with monthly compounding (`PMT * ((1 + i)^n - 1) / i`).
    case regularMonthlySaving
    /// Total loan interest over the whole term (`monthlyPayment * months - principal`).
    case totalLoanInterest
    /// Total loan amount repaid over the whole term (`monthlyPayment * months`).
    case totalLoanRepayment
}

public struct FinanceCompoundingPeriod: Equatable, Sendable {
    public let amount: Expression
    public let unit: FinanceTermUnit

    public init(amount: Expression, unit: FinanceTermUnit) {
        self.amount = amount
        self.unit = unit
    }
}

public enum FinanceTermUnit: Equatable, Sendable {
    case months, years
}
