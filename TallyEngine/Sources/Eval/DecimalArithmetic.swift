import Foundation

enum DecimalArithmetic {
    static func multiply(_ lhs: Decimal, _ rhs: Decimal) -> Decimal {
        guard !lhs.isNaN, !rhs.isNaN else { return .nan }
        let exponent = lhs.exponent + rhs.exponent
        guard exponent < Int(Int8.min) else { return lhs * rhs }
        guard lhs != 0, rhs != 0 else { return 0 }

        // Foundation can wrap an underflowing product's exponent. Normalize
        // the significands first, then use the range-checked scaling API.
        let significand = lhs.significand * rhs.significand
        return scaled(lhs.sign == rhs.sign ? significand : -significand, by: exponent)
    }

    static func divide(_ lhs: Decimal, _ rhs: Decimal) -> Decimal {
        guard !lhs.isNaN, !rhs.isNaN, rhs != 0 else { return .nan }
        let quotient = lhs / rhs
        if !quotient.isNaN { return quotient }

        // Dividing the normalized significands first can avoid Foundation's
        // intermediate underflow when the final quotient fits in Decimal.
        let significand = lhs.significand / rhs.significand
        return scaled(lhs.sign == rhs.sign ? significand : -significand, by: lhs.exponent - rhs.exponent)
    }

    private static func scaled(_ amount: Decimal, by exponent: Int) -> Decimal {
        var significand = amount
        var result = Decimal()
        let status = NSDecimalMultiplyByPowerOf10(&result, &significand, Int16(exponent), .plain)
        switch status {
        case .noError, .lossOfPrecision: return result
        default: return .nan
        }
    }

    static func remainder(_ lhs: Decimal, _ rhs: Decimal) -> Decimal {
        guard !lhs.isNaN, !rhs.isNaN, rhs != 0 else { return .nan }
        var remainder = lhs.magnitude
        let divisor = rhs.magnitude
        guard remainder >= divisor else { return lhs }

        // Decimal long division avoids rounding an enormous quotient before
        // computing its remainder. Each place needs at most nine subtractions.
        var divisors = [divisor]
        var place = divisor
        while true {
            let next = place * 10
            if next.isNaN || next <= place || next > remainder { break }
            divisors.append(next)
            place = next
        }
        for place in divisors.reversed() {
            while remainder >= place {
                let reduced = remainder - place
                guard !reduced.isNaN, reduced < remainder else { return .nan }
                remainder = reduced
            }
        }
        return lhs.sign == .minus ? -remainder : remainder
    }
}
