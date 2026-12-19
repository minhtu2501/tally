import Foundation

enum FinanceCalculator {
    /// 10,000 years in months: accommodates any realistic or stress-test term while guarding extreme values.
    static let maxTermMonths = 120_000

    static func wholeMonths(
        from term: Decimal,
        unit: FinanceTermUnit,
        range: SourceRange,
        subject: String = "Term"
    ) throws -> Int {
        guard !term.isNaN else {
            throw Diagnostic(message: "\(subject) is outside the supported range", range: range)
        }
        let monthsDecimal: Decimal
        switch unit {
        case .months:
            monthsDecimal = term
        case .years:
            monthsDecimal = DecimalArithmetic.multiply(term, 12)
        }
        guard !monthsDecimal.isNaN else {
            throw Diagnostic(message: "\(subject) is outside the supported range", range: range)
        }
        guard monthsDecimal > 0 else {
            throw Diagnostic(message: "\(subject) must be greater than zero", range: range)
        }

        var rounded = Decimal()
        var copy = monthsDecimal
        NSDecimalRound(&rounded, &copy, 0, .plain)
        guard rounded == monthsDecimal else {
            throw Diagnostic(message: "\(subject) must be a whole number of months", range: range)
        }
        guard monthsDecimal <= Decimal(maxTermMonths) else {
            throw Diagnostic(message: "\(subject) is outside the supported range", range: range)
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

    /// Total amount repaid over the loan term: `monthlyLoanPayment * months` at full precision (`P` at `0%`).
    static func totalLoanRepayment(
        principal: Decimal,
        annualRate: Decimal,
        months: Int,
        principalRange: SourceRange,
        rateRange: SourceRange,
        expressionRange: SourceRange
    ) throws -> Decimal {
        try validate(principal: principal, annualRate: annualRate, principalRange: principalRange, rateRange: rateRange)
        if annualRate == 0 { return principal }
        let payment = try monthlyLoanPayment(
            principal: principal,
            annualRate: annualRate,
            months: months,
            principalRange: principalRange,
            rateRange: rateRange,
            expressionRange: expressionRange
        )
        let total = DecimalArithmetic.multiply(payment, Decimal(months))
        guard !total.isNaN else {
            throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
        }
        return total
    }

    /// Total interest paid over the loan term: `monthlyLoanPayment * months - principal` (`0` at `0%`).
    static func totalLoanInterest(
        principal: Decimal,
        annualRate: Decimal,
        months: Int,
        principalRange: SourceRange,
        rateRange: SourceRange,
        expressionRange: SourceRange
    ) throws -> Decimal {
        try validate(principal: principal, annualRate: annualRate, principalRange: principalRange, rateRange: rateRange)
        if annualRate == 0 { return 0 }
        let total = try totalLoanRepayment(
            principal: principal,
            annualRate: annualRate,
            months: months,
            principalRange: principalRange,
            rateRange: rateRange,
            expressionRange: expressionRange
        )
        let interest = total - principal
        guard !interest.isNaN else {
            throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
        }
        return interest < 0 ? 0 : interest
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

        let factor = simpleFactor(annualRate: annualRate, months: months)
        let interest = DecimalArithmetic.multiply(principal, factor)
        guard !interest.isNaN else {
            throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
        }
        return interest
    }

    /// Standalone compound interest.
    /// - Default (`compoundingPeriodMonths == nil`): compounds whole years at `annualRate` and adds simple
    ///   interest for remaining months (`P * ((1 + r)^y * (1 + r * m / 12) - 1)`).
    /// - With `compoundingPeriodMonths = N` (where `months % N == 0`): compounds every `N` months at
    ///   `r * N / 12` (`P * ((1 + r * N / 12)^(months / N) - 1)`).
    static func compoundInterest(
        principal: Decimal,
        annualRate: Decimal,
        months: Int,
        compoundingPeriodMonths: Int?,
        principalRange: SourceRange,
        rateRange: SourceRange,
        expressionRange: SourceRange
    ) throws -> Decimal {
        try validate(principal: principal, annualRate: annualRate, principalRange: principalRange, rateRange: rateRange)
        if annualRate == 0 { return 0 }

        let gain: Decimal
        if let periodMonths = compoundingPeriodMonths {
            let periods = months / periodMonths
            let periodRate = simpleFactor(annualRate: annualRate, months: periodMonths)
            guard !periodRate.isNaN else {
                throw Diagnostic(message: "Interest rate is outside the supported range", range: rateRange)
            }
            gain = expm1Power(rate: periodRate, periods: periods)
        } else {
            let wholeYears = months / 12
            let remainingMonths = months % 12
            let yearGain = expm1Power(rate: annualRate, periods: wholeYears)
            guard !yearGain.isNaN else {
                throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
            }
            if remainingMonths == 0 {
                gain = yearGain
            } else {
                let remainderRate = simpleFactor(annualRate: annualRate, months: remainingMonths)
                guard !remainderRate.isNaN else {
                    throw Diagnostic(message: "Interest rate is outside the supported range", range: rateRange)
                }
                let scaledYearGain = DecimalArithmetic.multiply(yearGain, 1 + remainderRate)
                gain = scaledYearGain + remainderRate
            }
        }

        guard !gain.isNaN else {
            throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
        }
        let interest = DecimalArithmetic.multiply(principal, gain)
        guard !interest.isNaN else {
            throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
        }
        return interest
    }

    /// Savings deposit final balance (`principal + compoundInterest`).
    static func savingsBalance(
        principal: Decimal,
        annualRate: Decimal,
        months: Int,
        compoundingPeriodMonths: Int?,
        principalRange: SourceRange,
        rateRange: SourceRange,
        expressionRange: SourceRange
    ) throws -> Decimal {
        let interest = try compoundInterest(
            principal: principal,
            annualRate: annualRate,
            months: months,
            compoundingPeriodMonths: compoundingPeriodMonths,
            principalRange: principalRange,
            rateRange: rateRange,
            expressionRange: expressionRange
        )
        let balance = principal + interest
        guard !balance.isNaN else {
            throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
        }
        return balance
    }

    /// Regular monthly saving final balance when `monthlyDeposit` is deposited at the end of every month
    /// and compounded monthly at `i = annualRate / 12`: `PMT * ((1 + i)^n - 1) / i`, or `PMT * n` at `0%`.
    static func regularMonthlySaving(
        monthlyDeposit: Decimal,
        annualRate: Decimal,
        months: Int,
        principalRange: SourceRange,
        rateRange: SourceRange,
        expressionRange: SourceRange
    ) throws -> Decimal {
        try validate(principal: monthlyDeposit, annualRate: annualRate, principalRange: principalRange, rateRange: rateRange)

        let nDecimal = Decimal(months)
        if annualRate == 0 || months == 1 {
            let balance = DecimalArithmetic.multiply(monthlyDeposit, nDecimal)
            guard !balance.isNaN else {
                throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
            }
            return balance
        }

        let monthlyRate = DecimalArithmetic.divide(annualRate, 12)
        guard !monthlyRate.isNaN, monthlyRate > 0 else {
            throw Diagnostic(message: "Interest rate is outside the supported range", range: rateRange)
        }

        let iDouble = NSDecimalNumber(decimal: monthlyRate).doubleValue
        let factor: Decimal
        if iDouble == 0 {
            factor = nDecimal
        } else if iDouble.isFinite, iDouble > 0, Double(months) * Foundation.log1p(iDouble) <= 0.01 {
            // Cancellation-free binomial expansion: ((1 + i)^n - 1) / i = sum_{k=0..n-1} C(n, k+1) * i^k.
            var term = Decimal(1)
            var sum = Decimal(1)
            let maxK = min(months - 1, 64)
            for k in 1...maxK {
                let scaled = DecimalArithmetic.multiply(Decimal(months - k), monthlyRate)
                let ratio = DecimalArithmetic.divide(scaled, Decimal(k + 1))
                let nextTerm = DecimalArithmetic.multiply(term, ratio)
                if nextTerm.isNaN || nextTerm == 0 { break }
                let nextSum = sum + nextTerm
                guard !nextSum.isNaN else {
                    throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
                }
                if nextSum == sum { break }
                sum = nextSum
                term = nextTerm
            }
            factor = DecimalArithmetic.multiply(nDecimal, sum)
        } else {
            let base = 1 + monthlyRate
            guard !base.isNaN else {
                throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
            }
            let compounded = integerPower(base, exponent: months)
            guard !compounded.isNaN else {
                throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
            }
            factor = DecimalArithmetic.divide(compounded - 1, monthlyRate)
        }

        guard !factor.isNaN else {
            throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
        }
        let balance = DecimalArithmetic.multiply(monthlyDeposit, factor)
        guard !balance.isNaN else {
            throw Diagnostic(message: "Result is outside the supported range", range: expressionRange)
        }
        return balance
    }

    private static func simpleFactor(annualRate: Decimal, months: Int) -> Decimal {
        let nDecimal = Decimal(months)
        let rateTimesMonths = DecimalArithmetic.multiply(annualRate, nDecimal)
        if !rateTimesMonths.isNaN {
            return DecimalArithmetic.divide(rateTimesMonths, 12)
        }
        return DecimalArithmetic.multiply(DecimalArithmetic.divide(annualRate, 12), nDecimal)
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

    /// Cancellation-free evaluation of `(1 + rate)^periods - 1`.
    private static func expm1Power(rate: Decimal, periods: Int) -> Decimal {
        guard periods > 0, rate != 0 else { return 0 }
        if periods == 1 { return rate }

        let rDouble = NSDecimalNumber(decimal: rate).doubleValue
        if rDouble == 0 {
            return DecimalArithmetic.multiply(Decimal(periods), rate)
        }
        if rDouble.isFinite, rDouble > 0, Double(periods) * Foundation.log1p(rDouble) <= 0.01 {
            // Binomial series: (1 + r)^n - 1 = sum_{k=1..n} C(n, k) * r^k.
            var term = DecimalArithmetic.multiply(Decimal(periods), rate)
            guard !term.isNaN else { return .nan }
            var sum = term
            let maxK = min(periods, 64)
            if maxK >= 2 {
                for k in 2...maxK {
                    let numerator = DecimalArithmetic.multiply(Decimal(periods - k + 1), rate)
                    let ratio = DecimalArithmetic.divide(numerator, Decimal(k))
                    let nextTerm = DecimalArithmetic.multiply(term, ratio)
                    if nextTerm.isNaN || nextTerm == 0 { break }
                    let nextSum = sum + nextTerm
                    guard !nextSum.isNaN else { return .nan }
                    if nextSum == sum { break }
                    sum = nextSum
                    term = nextTerm
                }
            }
            return sum
        }

        let base = 1 + rate
        guard !base.isNaN else { return .nan }
        let compounded = integerPower(base, exponent: periods)
        guard !compounded.isNaN else { return .nan }
        return compounded - 1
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
