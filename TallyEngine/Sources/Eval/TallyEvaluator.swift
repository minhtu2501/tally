import Foundation

public struct TallyEvaluator: Evaluator {
    private let parser: any Parser

    public init(parser: any Parser) {
        self.parser = parser
    }

    public func evaluate(_ document: String, context: EvaluationContext) throws -> [LineResult] {
        try Task.checkCancellation()
        let lines = SourceLine.split(document)
        // Parse every line first: a name assigned anywhere in the note is a variable, not a reference.
        var assignedNames: Set<String> = []
        let parsedLines = try lines.map { line in
            try Task.checkCancellation()
            let parsed = parser.parse(line)
            if let name = parsed.assignedName { assignedNames.insert(name) }
            return parsed
        }
        var pass = EvaluationPass(context: context, now: context.clock.now, assignedNames: assignedNames)
        var usage = MarketUsage()
        var results: [LineResult] = []
        results.reserveCapacity(lines.count)
        for (line, parsed) in zip(lines, parsedLines) {
            try Task.checkCancellation()
            let references = pass.references(of: parsed, on: line)
            var kind = LineResult.Kind.comment
            var emptyReason: String?
            var isText = false
            do {
                kind = try pass.evaluate(parsed, on: line)
                if case .error = kind, parsed.fallsBackToText {
                    kind = .comment
                    isText = true
                }
            } catch let empty as EmptyResult {
                isText = parsed.isHeadingWithoutResult
                if !isText { emptyReason = empty.reason }
            } catch is FallbackToText {
                kind = .comment
                isText = true
            }
            var succeeded = false
            if case .value = kind { succeeded = true }
            let isMarketDerived = usage.visit(parsed, succeeded: succeeded)
            results.append(LineResult(
                line: line, kind: kind, tokens: Self.marking(references, in: isText ? parsed.textTokens : parsed.tokens),
                emptyReason: emptyReason, references: references, isMarketDerived: isMarketDerived,
                stocks: usage.lineTickers.map(context.stocks.lookup)
            ))
            if case .value(let value) = kind { pass.lineValues.append(value) } else { pass.lineValues.append(nil) }
        }
        try Task.checkCancellation()
        return results
    }

    private static func marking(_ references: [LineReference], in tokens: [Token]) -> [Token] {
        guard !references.isEmpty else { return tokens }
        let marked = references.map { Token(kind: .reference, range: $0.range) }
        let others = tokens.filter { token in !references.contains { $0.range == token.range } }
        return (others + marked).sorted { $0.range.location < $1.range.location }
    }
}

/// Leaves a line empty instead of marking it as an error.
private struct EmptyResult: Error {
    let reason: String
}

/// Demotes a parsed finance candidate with an undefined bare word to plain note text.
private struct FallbackToText: Error {}

private struct EvaluationPass {
    private enum ArithmeticError: Error {
        case divisionByZero
    }

    let context: EvaluationContext
    let now: Date
    private let assignedNames: Set<String>
    /// The value of every line so far, for references.
    var lineValues: [Value?] = []
    private var variables: [String: Value] = [:]
    private var previous: Value?
    private var section = Section()
    /// Tagged lines so far, by tag. Unlike `section`, these span the whole note.
    private var tagged: [String: Section] = [:]

    init(context: EvaluationContext, now: Date, assignedNames: Set<String>) {
        self.context = context
        self.now = now
        self.assignedNames = assignedNames
    }

    func references(of parsed: ParsedLine, on line: SourceLine) -> [LineReference] {
        guard !parsed.references.isEmpty else { return [] }
        let text = line.text as NSString
        return parsed.references.filter { reference in
            !assignedNames.contains(text.substring(with: NSRange(location: reference.range.location, length: reference.range.length)))
        }
    }

    mutating func evaluate(_ parsed: ParsedLine, on line: SourceLine) throws -> LineResult.Kind {
        let lineRange = SourceRange(location: 0, length: line.text.utf16.count)
        do {
            switch parsed.kind {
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
                try record(value, from: parsed)
                return .value(value)
            case .assignment(let name, let expression):
                let value = try evaluate(expression)
                try record(value, from: parsed)
                variables[name] = value
                return .value(value)
            case .aggregate(let aggregation):
                let value = try aggregate(aggregation, of: section)
                previous = value
                return .value(value)
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch let empty as EmptyResult {
            throw empty
        } catch is FallbackToText {
            throw FallbackToText()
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
        } catch let empty as EmptyResult {
            throw empty
        } catch is FallbackToText {
            throw FallbackToText()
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
            case .billion: return .number(DecimalArithmetic.multiply(amount, 1_000_000_000))
            }
        case .variable(let name):
            if let value = variables[name] { return value }
            guard !assignedNames.contains(name), let target = LineReference.target(of: name) else {
                throw Diagnostic(message: "Unknown variable \(name)")
            }
            guard target > 0, target <= lineValues.count, let value = lineValues[target - 1] else {
                throw EmptyResult(reason: LineReference(target: target, range: expression.range).emptyReason(on: lineValues.count + 1))
            }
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
        case .stock(let ticker):
            guard let quote = context.stocks.lookup(ticker).quote else { throw Diagnostic(message: "No price for \(ticker)") }
            return .money(quote.price, currencyCode: quote.currencyCode)
        case .date(let expression):
            return try .date(context.dates.resolve(expression, now: now, timeZones: context.timeZones))
        case .conversion(let operand, let target):
            if let coin = CoinCatalog.bareCoin(operand, convertedTo: target), variables[coin] == nil {
                return try convert(.money(1, currencyCode: coin), to: target)
            }
            return try convert(evaluate(operand), to: target)
        case .tagTotal(let aggregation, let tag):
            guard let lines = tagged[tag] else { throw EmptyResult(reason: "No lines above are tagged #\(tag).") }
            return try aggregate(aggregation, of: lines)
        case .finance(let operation, let principalExpr, let rateExpr, let termExpr, let termUnit, let compoundingPeriod):
            return try evaluateFinance(
                operation,
                principal: principalExpr,
                annualRate: rateExpr,
                term: termExpr,
                termUnit: termUnit,
                compoundingPeriod: compoundingPeriod,
                range: expression.range
            )
        }
    }

    private func evaluateFinance(
        _ operation: FinanceOperation,
        principal principalExpr: Expression,
        annualRate rateExpr: Expression,
        term termExpr: Expression,
        termUnit: FinanceTermUnit,
        compoundingPeriod: FinanceCompoundingPeriod?,
        range: SourceRange
    ) throws -> Value {
        if case .variable(let name) = principalExpr.kind,
           variables[name] == nil,
           !assignedNames.contains(name),
           LineReference.target(of: name) == nil {
            throw FallbackToText()
        }

        let principalValue = try evaluate(principalExpr)
        let principalAmount: Decimal
        let currencyCode: String?
        switch principalValue {
        case .number(let amount):
            principalAmount = amount
            currencyCode = nil
        case .money(let amount, let code):
            principalAmount = amount
            currencyCode = code
        default:
            throw Diagnostic(message: "Principal must be a number or money amount", range: principalExpr.range)
        }

        let rateValue = try evaluate(rateExpr)
        guard case .percentage(let annualRate) = rateValue else {
            throw Diagnostic(message: "Expected a percentage for the interest rate", range: rateExpr.range)
        }

        let termValue = try evaluate(termExpr)
        guard case .number(let termAmount) = termValue else {
            throw Diagnostic(message: "Expected a number for the term", range: termExpr.range)
        }
        let months = try FinanceCalculator.wholeMonths(from: termAmount, unit: termUnit, range: termExpr.range)

        let compoundingPeriodMonths: Int?
        if let compoundingPeriod {
            let periodValue = try evaluate(compoundingPeriod.amount)
            guard case .number(let periodAmount) = periodValue else {
                throw Diagnostic(message: "Expected a number for the compounding period", range: compoundingPeriod.amount.range)
            }
            let periodMonths = try FinanceCalculator.wholeMonths(
                from: periodAmount,
                unit: compoundingPeriod.unit,
                range: compoundingPeriod.amount.range,
                subject: "Compounding period"
            )
            guard months.isMultiple(of: periodMonths) else {
                throw FallbackToText()
            }
            compoundingPeriodMonths = periodMonths
        } else {
            compoundingPeriodMonths = nil
        }

        let computed: Decimal
        switch operation {
        case .monthlyLoanPayment:
            computed = try FinanceCalculator.monthlyLoanPayment(
                principal: principalAmount,
                annualRate: annualRate,
                months: months,
                principalRange: principalExpr.range,
                rateRange: rateExpr.range,
                expressionRange: range
            )
        case .simpleInterest:
            computed = try FinanceCalculator.simpleInterest(
                principal: principalAmount,
                annualRate: annualRate,
                months: months,
                principalRange: principalExpr.range,
                rateRange: rateExpr.range,
                expressionRange: range
            )
        case .savingsBalance:
            computed = try FinanceCalculator.savingsBalance(
                principal: principalAmount,
                annualRate: annualRate,
                months: months,
                compoundingPeriodMonths: compoundingPeriodMonths,
                principalRange: principalExpr.range,
                rateRange: rateExpr.range,
                expressionRange: range
            )
        case .compoundInterest:
            computed = try FinanceCalculator.compoundInterest(
                principal: principalAmount,
                annualRate: annualRate,
                months: months,
                compoundingPeriodMonths: compoundingPeriodMonths,
                principalRange: principalExpr.range,
                rateRange: rateExpr.range,
                expressionRange: range
            )
        case .regularMonthlySaving:
            computed = try FinanceCalculator.regularMonthlySaving(
                monthlyDeposit: principalAmount,
                annualRate: annualRate,
                months: months,
                principalRange: principalExpr.range,
                rateRange: rateExpr.range,
                expressionRange: range
            )
        case .totalLoanInterest:
            computed = try FinanceCalculator.totalLoanInterest(
                principal: principalAmount,
                annualRate: annualRate,
                months: months,
                principalRange: principalExpr.range,
                rateRange: rateExpr.range,
                expressionRange: range
            )
        case .totalLoanRepayment:
            computed = try FinanceCalculator.totalLoanRepayment(
                principal: principalAmount,
                annualRate: annualRate,
                months: months,
                principalRange: principalExpr.range,
                rateRange: rateExpr.range,
                expressionRange: range
            )
        }
        return currencyCode.map { .money(computed, currencyCode: $0) } ?? .number(computed)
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
                for coin in [source, destination].compactMap(CoinCatalog.coin(for:))
                where context.exchangeRates.rate(from: coin.symbol, to: "USD") == nil {
                    throw EmptyResult(reason: coin.missingPriceReason)
                }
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
        if CoinCatalog.isCoin(code) {
            // The user's own variable hides the coin, unless it holds an amount of that coin.
            if let variable = variables[code] {
                guard case .money(_, code) = variable else { throw Diagnostic(message: "\(code) is a variable") }
            }
            return code
        }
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

    private mutating func record(_ value: Value, from line: ParsedLine) throws {
        // Aggregate results never enter a running total, even though they can update prev.
        if !line.usesTagTotal {
            section = try adding(value, to: section)
            for tag in line.tags { tagged[tag] = try adding(value, to: tagged[tag] ?? Section()) }
        }
        previous = value
    }

    private func adding(_ value: Value, to section: Section) throws -> Section {
        guard section.failure == nil else { return section }
        var section = section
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
            section.failure = diagnostic(for: error, range: .init(location: 0, length: 0)).message
        }
        return section
    }

    private func aggregate(_ aggregation: Aggregation, of section: Section) throws -> Value {
        if let failure = section.failure { throw Diagnostic(message: "Cannot aggregate this section: \(failure)") }
        guard let sum = section.sum else { throw Diagnostic(message: "No values in this section") }
        if aggregation == .average {
            return try checked(scale(sum) { DecimalArithmetic.divide($0, Decimal(section.count)) })
        }
        return sum
    }
}
