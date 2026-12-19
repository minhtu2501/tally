import Foundation

enum FinanceCalculator {
    /// 10,000 years in months: accommodates any realistic or stress-test loan while guarding extreme terms.
    static let maxTermMonths = 120_000

    static func wholeMonths(from term: Decimal, unit: FinanceTermUnit, range: SourceRange) throws -> Int {
        guard !term.isNaN else {
            throw Diagnostic(message: "Term is outside the supported range", range: range)
        }
        let monthsDecimal: Decimal
        switch unit {
        case .months:
            monthsDecimal = term
        case .years:
            monthsDecimal = DecimalArithmetic.multiply(term, 12)
        }
        guard !monthsDecimal.isNaN else {
            throw Diagnostic(message: "Term is outside the supported range", range: range)
        }
        guard monthsDecimal > 0 else {
            throw Diagnostic(message: "Term must be greater than zero", range: range)
        }

        var rounded = Decimal()
        var copy = monthsDecimal
        NSDecimalRound(&rounded, &copy, 0, .plain)
        guard rounded == monthsDecimal else {
            throw Diagnostic(message: "Term must be a whole number of months", range: range)
        }
        guard monthsDecimal <= Decimal(maxTermMonths) else {
            throw Diagnostic(message: "Term is outside the supported range", range: range)
        }
        return NSDecimalNumber(decimal: monthsDecimal).intValue
    }

    /// Fixed equal end-of-month payment covering principal and interest over `months` whole periods.
    /// Formula: `P * i / (1 - (1 + i)^(-n))` with `i = annualRate / 12`, and `P / n` when `annualRate == 0`.
    static func monthlyLoanPayment(
        principal: Decimal,
        annualRate: Decimal,
        months: Int,
        principalRange: SourceRange,
        rateRange: SourceRange,
        expressionRange: SourceRange
    ) throws -> Decimal {
        try validate(principal: principal, annualRate: annualRate, principalRange: principalRange, rateRange: rateRange)

        let nDecimal = Decimal(months)
        if annualRate == 0 {
            let payment = DecimalArithmetic.divide(principal, nDecimal)
            guard !payment.isNaN else {
                throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
            }
            return payment
        }

        let monthlyRate = DecimalArithmetic.divide(annualRate, 12)
        guard !monthlyRate.isNaN, monthlyRate > 0 else {
            throw Diagnostic(message: "Interest rate is outside the supported range", range: rateRange)
        }

        let iDouble = NSDecimalNumber(decimal: monthlyRate).doubleValue
        let payment: Decimal
        if iDouble.isFinite, iDouble > 0 {
            let logGrowth = Double(months) * Foundation.log1p(iDouble)
            if Double(months) * iDouble < 1e-40 {
                // Within 38-digit Decimal precision, 1 - (1 + i)^(-n) == n * i, so P / n is exact.
                payment = DecimalArithmetic.divide(principal, nDecimal)
            } else if logGrowth <= 0.01 {
                payment = smallRateLoanPayment(principal: principal, monthlyRate: monthlyRate, months: months)
            } else if logGrowth <= 200.0 {
                payment = standardLoanPayment(principal: principal, monthlyRate: monthlyRate, months: months)
            } else {
                // (1 + i)^(-n) < e^(-200) < 1.4e-87, well below Decimal precision, so denominator is 1.
                payment = DecimalArithmetic.multiply(principal, monthlyRate)
            }
        } else if iDouble == 0 {
            // Positive Decimal smaller than Double.leastNonzeroMagnitude (~5e-324): P / n is exact to 38 digits.
            payment = DecimalArithmetic.divide(principal, nDecimal)
        } else {
            // Very large monthlyRate where Double overflows: denominator is 1 to far beyond Decimal precision.
            payment = DecimalArithmetic.multiply(principal, monthlyRate)
        }

        guard !payment.isNaN else {
            throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
        }
        return payment
    }

    /// Standalone simple interest: `P * r * n / 12`.
    static func simpleInterest(
        principal: Decimal,
        annualRate: Decimal,
        months: Int,
        principalRange: SourceRange,
        rateRange: SourceRange,
        expressionRange: SourceRange
    ) throws -> Decimal {
        try validate(principal: principal, annualRate: annualRate, principalRange: principalRange, rateRange: rateRange)
        if annualRate == 0 { return 0 }

        let nDecimal = Decimal(months)
        let rateTimesMonths = DecimalArithmetic.multiply(annualRate, nDecimal)
        let factor: Decimal
        if !rateTimesMonths.isNaN {
            factor = DecimalArithmetic.divide(rateTimesMonths, 12)
        } else {
            factor = DecimalArithmetic.multiply(DecimalArithmetic.divide(annualRate, 12), nDecimal)
        }
        let interest = DecimalArithmetic.multiply(principal, factor)
        guard !interest.isNaN else {
            throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
        }
        return interest
    }

    private static func validate(
        principal: Decimal,
        annualRate: Decimal,
        principalRange: SourceRange,
        rateRange: SourceRange
    ) throws {
        guard !principal.isNaN else {
            throw Diagnostic(message: "Principal is outside the supported range", range: principalRange)
        }
        guard principal > 0 else {
            throw Diagnostic(message: "Principal must be greater than zero", range: principalRange)
        }
        guard !annualRate.isNaN else {
            throw Diagnostic(message: "Interest rate is outside the supported range", range: rateRange)
        }
        guard annualRate >= 0 else {
            throw Diagnostic(message: "Interest rate cannot be negative", range: rateRange)
        }
    }

    /// Cancellation-free evaluation of `P * i / (1 - (1 + i)^(-n))` when `n * ln(1 + i) <= 0.01`.
    /// Uses `1 - (1 + i)^(-n) = n * i * sum_{k>=0} (-1)^k * (n+1)...(n+k) / (k+1)! * i^k`,
    /// cancelling `i` analytically before summation so tiny rates never lose precision.
    private static func smallRateLoanPayment(principal: Decimal, monthlyRate: Decimal, months: Int) -> Decimal {
        var sum = Decimal(1)
        var term = Decimal(1)
        for k in 1...64 {
            let scaled = DecimalArithmetic.multiply(Decimal(months + k), monthlyRate)
            let ratio = DecimalArithmetic.divide(scaled, Decimal(k + 1))
            let nextTerm = -DecimalArithmetic.multiply(term, ratio)
            if nextTerm.isNaN || nextTerm == 0 { break }
            let nextSum = sum + nextTerm
            guard !nextSum.isNaN else { return .nan }
            if nextSum == sum { break }
            sum = nextSum
            term = nextTerm
        }
        let denominator = DecimalArithmetic.multiply(Decimal(months), sum)
        return DecimalArithmetic.divide(principal, denominator)
    }

    private static func standardLoanPayment(principal: Decimal, monthlyRate: Decimal, months: Int) -> Decimal {
        let base = 1 + monthlyRate
        guard !base.isNaN else { return .nan }
        let compounded = integerPower(base, exponent: months)
        guard !compounded.isNaN, compounded > 1 else { return .nan }
        let discount = DecimalArithmetic.divide(1, compounded)
        let denominator = 1 - discount
        guard !denominator.isNaN, denominator > 0 else { return .nan }
        let factor = DecimalArithmetic.divide(monthlyRate, denominator)
        return DecimalArithmetic.multiply(principal, factor)
    }

    private static func integerPower(_ base: Decimal, exponent: Int) -> Decimal {
        var remaining = exponent
        var factor = base
        var result = Decimal(1)
        while remaining > 0 {
            if !remaining.isMultiple(of: 2) {
                result = DecimalArithmetic.multiply(result, factor)
                if result.isNaN { return .nan }
            }
            remaining /= 2
            if remaining > 0 {
                factor = DecimalArithmetic.multiply(factor, factor)
                if factor.isNaN { return .nan }
            }
        }
        return result
    }
}
