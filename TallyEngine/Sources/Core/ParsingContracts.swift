import Foundation

public struct Token: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case number, date, identifier, keyword, unit, currency, timeZone
        case `operator`, delimiter, comment, header, invalid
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

    public init(kind: Kind, tokens: [Token] = [], fallsBackToText: Bool = false) {
        self.kind = kind
        self.tokens = tokens
        self.fallsBackToText = fallsBackToText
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
        case date(DateExpression)
        case conversion(Expression, to: ConversionTarget)
    }

    public let kind: Kind
    public let range: SourceRange

    public init(kind: Kind, range: SourceRange) {
        self.kind = kind
        self.range = range
    }
}

public enum NumberScale: Equatable, Sendable {
    case unscaled, thousand, million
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
