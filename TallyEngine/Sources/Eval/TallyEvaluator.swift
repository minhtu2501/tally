import Foundation

public struct TallyEvaluator: Evaluator {
    private let parser: any Parser

    public init(parser: any Parser) {
        self.parser = parser
    }

    public func evaluate(_ document: String, context: EvaluationContext) throws -> [LineResult] {
        try Task.checkCancellation()
        var pass = EvaluationPass(context: context, now: context.clock.now)
        let lines = SourceLine.split(document)
        var results: [LineResult] = []
        results.reserveCapacity(lines.count)
        for line in lines {
            try Task.checkCancellation()
            let parsed = parser.parse(line)
            let kind = try pass.evaluate(parsed.kind, on: line)
            if case .error = kind, parsed.fallsBackToText {
                results.append(LineResult(line: line, kind: .comment))
            } else {
                results.append(LineResult(line: line, kind: kind, tokens: parsed.tokens))
            }
        }
        try Task.checkCancellation()
        return results
    }
}

private struct EvaluationPass {
    private enum ArithmeticError: Error {
        case divisionByZero
    }

    let context: EvaluationContext
    let now: Date
    private var variables: [String: Value] = [:]
    private var previous: Value?
    private var section = Section()

    init(context: EvaluationContext, now: Date) {
        self.context = context
        self.now = now
    }

    mutating func evaluate(_ kind: ParsedLine.Kind, on line: SourceLine) throws -> LineResult.Kind {
        let lineRange = SourceRange(location: 0, length: line.text.utf16.count)
        do {
            switch kind {
            case .blank:
                section = Section()
                return .blank
            case .comment:
                return .comment
            case .header:
                return .header
            case .error(let diagnostic):
                return .error(diagnostic)
            case .expression(let expression):
                let value = try evaluate(expression)
                try record(value)
                return .value(value)
            case .assignment(let name, let expression):
                let value = try evaluate(expression)
                try record(value)
                variables[name] = value
                return .value(value)
            case .aggregate(let aggregation):
                let value = try aggregate(aggregation)
                previous = value
                return .value(value)
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return .error(diagnostic(for: error, range: lineRange))
        }
    }

    private func evaluate(_ expression: Expression) throws -> Value {
        try Task.checkCancellation()
        do {
            return try checked(resolve(expression))
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw diagnostic(for: error, range: expression.range)
        }
    }

    private func resolve(_ expression: Expression) throws -> Value {
        switch expression.kind {
        case .number(let amount, let scale):
            switch scale {
            case .unscaled: return .number(amount)
            case .thousand: return .number(DecimalArithmetic.multiply(amount, 1_000))
            case .million: return .number(DecimalArithmetic.multiply(amount, 1_000_000))
            }
        case .variable(let name):
            guard let value = variables[name] else { throw Diagnostic(message: "Unknown variable \(name)") }
            return value
        case .previous:
            guard let previous else { throw Diagnostic(message: "No previous value") }
            return previous
        case .unary(let operation, let operand):
            let value = try evaluate(operand)
            return try scale(value) { operation == .minus ? -$0 : $0 }
        case .binary(let operation, let left, let right):
            return try combine(operation, evaluate(left), evaluate(right))
        case .percentage(let operand):
            return try .percentage(DecimalArithmetic.divide(number(evaluate(operand)), 100))
        case .percentOf(let percent, let base):
            let ratio = try fraction(evaluate(percent))
            return try scale(evaluate(base)) { DecimalArithmetic.multiply($0, ratio) }
        case .percentChange(let base, let percent, let direction):
            let ratio = try fraction(evaluate(percent))
            let factor = direction == .increase ? 1 + ratio : 1 - ratio
            return try scale(evaluate(base)) { DecimalArithmetic.multiply($0, factor) }
        case .percentRatio(let part, let whole):
            let numerator = try evaluate(part)
            let denominator = try evaluate(whole)
            do {
                return try .percentage(number(combine(.divide, numerator, denominator)))
            } catch ArithmeticError.divisionByZero {
                throw Diagnostic(message: "Division by zero", range: whole.range)
            }
        case .quantity(let operand, let symbol):
            let amount = try number(evaluate(operand))
            guard let unit = context.units.unit(for: symbol) else {
                throw Diagnostic(message: "Unknown unit \(symbol)")
            }
            return .quantity(amount, unit: unit)
        case .money(let operand, let code):
            return try .money(number(evaluate(operand)), currencyCode: currencyCode(code))
        case .date(let expression):
            return try .date(context.dates.resolve(expression, now: now, timeZones: context.timeZones))
        case .conversion(let operand, let target):
            return try convert(evaluate(operand), to: target)
        }
    }

    private func combine(_ operation: BinaryOperator, _ left: Value, _ right: Value) throws -> Value {
        switch (left, right) {
        case (.number(let lhs), .number(let rhs)):
            return try .number(calculate(operation, lhs, rhs))
        case (.percentage(let lhs), .percentage(let rhs)):
            switch operation {
            case .add, .subtract:
                return try .percentage(calculate(operation, lhs, rhs))
            case .multiply, .divide:
                return try .number(calculate(operation, lhs, rhs))
            default:
                break
            }
        case (.quantity(let lhs, let unit), .quantity(let rhs, let other)) where unit.dimension == other.dimension:
            switch operation {
            case .add, .subtract, .divide:
                let converted = unit == other ? rhs : try context.units.convert(rhs, from: other, to: unit)
                let amount = try calculate(operation, lhs, converted)
                return operation == .divide ? .number(amount) : .quantity(amount, unit: unit)
            default:
                break
            }
        case (.money(let lhs, let code), .money(let rhs, let other)) where code == other:
            switch operation {
            case .add, .subtract, .divide:
                let amount = try calculate(operation, lhs, rhs)
                return operation == .divide ? .number(amount) : .money(amount, currencyCode: code)
            default:
                break
            }
        case (.date(let date), .quantity(let amount, let unit)) where unit.dimension == .time:
            switch operation {
            case .add: return try .date(context.dates.adding(amount, unit: unit, to: date, units: context.units))
            case .subtract: return try .date(context.dates.adding(-amount, unit: unit, to: date, units: context.units))
            default: break
            }
        case (.quantity(let amount, let unit), .date(let date)) where unit.dimension == .time && operation == .add:
            return try .date(context.dates.adding(amount, unit: unit, to: date, units: context.units))
        case (.date(let end), .date(let start)) where operation == .subtract:
            guard let seconds = context.units.unit(for: "s"), seconds.dimension == .time else {
                throw Diagnostic(message: "Seconds are unavailable")
            }
            return .quantity(context.dates.seconds(from: start, to: end), unit: seconds)
        case (.number(let amount), .percentage(let ratio)) where operation == .divide:
            return try .number(calculate(.divide, amount, ratio))
        case (.number(let amount), _) where operation == .multiply:
            if case .percentage(let ratio) = right { return .number(DecimalArithmetic.multiply(amount, ratio)) }
            return try scale(right) { DecimalArithmetic.multiply($0, amount) }
        case (_, .number(let amount)) where operation == .multiply || operation == .divide:
            if operation == .multiply, case .percentage(let ratio) = left { return .number(DecimalArithmetic.multiply(ratio, amount)) }
            return try scale(left) { try calculate(operation, $0, amount) }
        default:
            break
        }
        throw Diagnostic(message: "Incompatible values for this operation")
    }

    private func calculate(_ operation: BinaryOperator, _ lhs: Decimal, _ rhs: Decimal) throws -> Decimal {
        switch operation {
        case .add: return lhs + rhs
        case .subtract: return lhs - rhs
        case .multiply: return DecimalArithmetic.multiply(lhs, rhs)
        case .divide:
            guard rhs != 0 else { throw ArithmeticError.divisionByZero }
            return DecimalArithmetic.divide(lhs, rhs)
        case .power:
            return try power(lhs, rhs)
        case .modulo:
            guard rhs != 0 else { throw Diagnostic(message: "Modulo by zero") }
            return DecimalArithmetic.remainder(lhs, rhs)
        }
    }

    private func power(_ base: Decimal, _ exponent: Decimal) throws -> Decimal {
        if exponent == 0 || base == 1 { return 1 }
        if base == 0 {
            guard exponent > 0 else { throw Diagnostic(message: "Division by zero") }
            return 0
        }

        if let integer = Int(NSDecimalNumber(decimal: exponent).stringValue) {
            var remaining = integer.magnitude
            var factor = integer < 0 ? DecimalArithmetic.divide(1, base) : base
            var result = Decimal(1)
            while remaining != 0 {
                if remaining.isMultiple(of: 2) == false { result = DecimalArithmetic.multiply(result, factor) }
                remaining /= 2
                if remaining != 0 { factor = DecimalArithmetic.multiply(factor, factor) }
            }
            return result
        }

        let result = Foundation.pow(
            NSDecimalNumber(decimal: base).doubleValue,
            NSDecimalNumber(decimal: exponent).doubleValue
        )
        guard result.isFinite, let value = Decimal(string: String(result), locale: Locale(identifier: "en_US_POSIX")) else {
            throw Diagnostic(message: "Power is undefined or outside the supported numeric range")
        }
        return value
    }

    private func convert(_ value: Value, to target: ConversionTarget) throws -> Value {
        switch (value, target) {
        case (.quantity(let amount, let source), .unit(let symbol)),
             (.quantity(let amount, let source), .symbol(let symbol)):
            guard let destination = context.units.unit(for: symbol) else {
                throw Diagnostic(message: "Unknown unit \(symbol)")
            }
            return try .quantity(context.units.convert(amount, from: source, to: destination), unit: destination)
        case (.money(let amount, let source), .currency(let code)),
             (.money(let amount, let source), .symbol(let code)):
            let destination = try currencyCode(code)
            if source == destination { return value }
            guard let rate = context.exchangeRates.rate(from: source, to: destination),
                  !rate.multiplier.isNaN, rate.multiplier > 0 else {
                throw Diagnostic(message: "No exchange rate from \(source) to \(destination)")
            }
            return .money(DecimalArithmetic.multiply(amount, rate.multiplier), currencyCode: destination)
        case (.date(let date), .timeZone(let identifier)),
             (.date(let date), .symbol(let identifier)):
            guard let zone = context.timeZones.timeZone(for: identifier) else {
                throw Diagnostic(message: "Unknown time zone \(identifier)")
            }
            return .date(ZonedDate(instant: date.instant, timeZone: zone))
        default:
            throw Diagnostic(message: "Incompatible conversion")
        }
    }

    private func currencyCode(_ code: String) throws -> String {
        let normalized = code.uppercased()
        guard Self.currencyCodes.contains(normalized) else {
            throw Diagnostic(message: "Unknown currency \(code)")
        }
        return normalized
    }

    private static let currencyCodes = Set(Locale.Currency.isoCurrencies.map(\.identifier))

    private func number(_ value: Value) throws -> Decimal {
        guard case .number(let amount) = value else { throw Diagnostic(message: "Expected a number") }
        return amount
    }

    private func fraction(_ value: Value) throws -> Decimal {
        guard case .percentage(let amount) = value else { throw Diagnostic(message: "Expected a percentage") }
        return amount
    }

    private func scale(_ value: Value, _ transform: (Decimal) throws -> Decimal) throws -> Value {
        switch value {
        case .number(let amount): return try .number(transform(amount))
        case .percentage(let fraction): return try .percentage(transform(fraction))
        case .quantity(let amount, let unit): return try .quantity(transform(amount), unit: unit)
        case .money(let amount, let code): return try .money(transform(amount), currencyCode: code)
        case .date: throw Diagnostic(message: "A date cannot be scaled")
        }
    }

    private func checked(_ value: Value) throws -> Value {
        let valid: Bool
        switch value {
        case .number(let amount), .percentage(let amount), .quantity(let amount, _), .money(let amount, _):
            valid = !amount.isNaN
        case .date(let date):
            valid = date.instant.timeIntervalSinceReferenceDate.isFinite
        }
        guard valid else { throw Diagnostic(message: "Result is outside the supported range") }
        return value
    }

    private func diagnostic(for error: any Error, range: SourceRange) -> Diagnostic {
        if let diagnostic = error as? Diagnostic {
            return Diagnostic(message: diagnostic.message, range: diagnostic.range ?? range)
        }
        if case ArithmeticError.divisionByZero = error {
            return Diagnostic(message: "Division by zero", range: range)
        }
        return Diagnostic(message: error.localizedDescription, range: range)
    }

    private struct Section {
        var sum: Value?
        var count = 0
        var failure: String?
    }

    private mutating func record(_ value: Value) throws {
        // Aggregate results never enter the running total, even though they can update prev.
        if section.failure == nil {
            do {
                if let sum = section.sum {
                    section.sum = try checked(combine(.add, sum, value))
                } else {
                    section.sum = try scale(value) { $0 }
                }
                section.count += 1
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                section.failure = "Cannot aggregate this section: \(diagnostic(for: error, range: .init(location: 0, length: 0)).message)"
            }
        }
        previous = value
    }

    private func aggregate(_ aggregation: Aggregation) throws -> Value {
        if let failure = section.failure { throw Diagnostic(message: failure) }
        guard let sum = section.sum else { throw Diagnostic(message: "No values in this section") }
        if aggregation == .average {
            return try checked(scale(sum) { DecimalArithmetic.divide($0, Decimal(section.count)) })
        }
        return sum
    }
}
