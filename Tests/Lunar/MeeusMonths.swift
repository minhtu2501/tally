import Foundation
@testable import TallyEngine

/// The lunar months worked out at run time from Meeus's formulas (Astronomical Algorithms, chapters 25 and 49) and
/// Espenak and Meeus's ΔT polynomials, by the same rules as the table. Tally used these until the table from DE440
/// replaced them; they stay here as a check on the table that shares none of its code or data. They are good to
/// about a minute, so they may disagree with the table only on months whose new moon is near midnight.
enum MeeusMonths {
    struct Month: Equatable {
        let start: Int
        let number: Int
        let isLeap: Bool
    }

    static let months: [Month] = {
        // New moon 0 is that of 2000-01-06. This range covers all of 1898 to 2102.
        let newMoons = (-1_262...1_265).map { newMoonDay($0) }
        let signs = newMoons.map(sunSign(atStartOf:))
        // The 11th month contains the solstice, when the sun enters sign 9. It can enter sign 10 in the same month.
        let eleventh = newMoons.indices.dropLast().filter { signs[$0] < 9 && signs[$0 + 1] >= 9 }
        var months: [Month] = []
        for (first, next) in zip(eleventh, eleventh.dropFirst()) {
            let leap = next - first == 13 ? (first + 1..<next).first { signs[$0] == signs[$0 + 1] } : nil
            for index in first..<next {
                let position = index - first - (leap.map { index >= $0 } == true ? 1 : 0)
                months.append(Month(start: newMoons[index], number: (position + 10) % 12 + 1, isLeap: index == leap))
            }
        }
        return months
    }()

    /// The Julian day at the start of 2001-01-01, UTC.
    private static let epoch = 2_451_910.5
    private static let vietnam = 7.0 / 24

    private static func sine(_ degrees: Double) -> Double { sin(degrees * .pi / 180) }

    /// The day in Vietnam of the new moon numbered `k`.
    private static func newMoonDay(_ k: Int) -> Int {
        let instant = newMoon(Double(k))
        return Int((instant - deltaT(atJulianDay: instant) / 86_400 + vietnam - epoch).rounded(.down))
    }

    /// Which twelfth of its yearly path the sun is in when a day starts in Vietnam: 0 from the March equinox.
    private static func sunSign(atStartOf day: Int) -> Int {
        let start = Double(day) + epoch - vietnam
        return Int(sunLongitude(start + deltaT(atJulianDay: start) / 86_400) / 30)
    }

    /// Meeus, chapter 49, in dynamical time.
    private static func newMoon(_ k: Double) -> Double {
        let t = k / 1236.85, t2 = t * t, t3 = t2 * t, t4 = t3 * t
        let e = 1 - 0.002516 * t - 0.0000074 * t2
        let sun = 2.5534 + 29.10535670 * k - 0.0000014 * t2 - 0.00000011 * t3
        let moon = 201.5643 + 385.81693528 * k + 0.0107582 * t2 + 0.00001238 * t3 - 0.000000058 * t4
        let latitude = 160.7108 + 390.67050284 * k - 0.0016118 * t2 - 0.00000227 * t3 + 0.000000011 * t4
        let node = 124.7746 - 1.56375588 * k + 0.0020672 * t2 + 0.00000215 * t3

        var instant = 2_451_550.09766 + 29.530588861 * k + 0.00015437 * t2 - 0.000000150 * t3 + 0.00000000073 * t4
        for term in moonTerms {
            let eccentricity = abs(term.sun) == 1 ? e : abs(term.sun) == 2 ? e * e : 1
            instant += term.size * eccentricity * sine(term.sun * sun + term.moon * moon + term.latitude * latitude)
        }
        instant -= 0.00017 * sine(node)
        for (index, term) in planetTerms.enumerated() {
            instant += term.size * sine(term.start + term.rate * k - (index == 0 ? 0.009173 * t2 : 0))
        }
        return instant
    }

    private static let moonTerms: [(size: Double, sun: Double, moon: Double, latitude: Double)] = [
        (-0.40720, 0, 1, 0), (0.17241, 1, 0, 0), (0.01608, 0, 2, 0), (0.01039, 0, 0, 2), (0.00739, -1, 1, 0),
        (-0.00514, 1, 1, 0), (0.00208, 2, 0, 0), (-0.00111, 0, 1, -2), (-0.00057, 0, 1, 2), (0.00056, 1, 2, 0),
        (-0.00042, 0, 3, 0), (0.00042, 1, 0, 2), (0.00038, 1, 0, -2), (-0.00024, -1, 2, 0), (-0.00007, 2, 1, 0),
        (0.00004, 0, 2, -2), (0.00004, 3, 0, 0), (0.00003, 1, 1, -2), (0.00003, 0, 2, 2), (-0.00003, 1, 1, 2),
        (0.00003, -1, 1, 2), (-0.00002, -1, 1, -2), (-0.00002, 1, 3, 0), (0.00002, 0, 4, 0),
    ]

    private static let planetTerms: [(size: Double, start: Double, rate: Double)] = [
        (0.000325, 299.77, 0.107408), (0.000165, 251.88, 0.016321), (0.000164, 251.83, 26.651886),
        (0.000126, 349.42, 36.412478), (0.000110, 84.66, 18.206239), (0.000062, 141.74, 53.303771),
        (0.000060, 207.14, 2.453732), (0.000056, 154.84, 7.306860), (0.000047, 34.52, 27.261239),
        (0.000042, 207.19, 0.121824), (0.000040, 291.34, 1.844379), (0.000037, 161.72, 24.198154),
        (0.000035, 239.56, 25.513099), (0.000023, 331.55, 3.592518),
    ]

    /// Meeus, chapter 25: the apparent longitude in degrees, to about 0.01°.
    private static func sunLongitude(_ instant: Double) -> Double {
        let t = (instant - 2_451_545) / 36_525, t2 = t * t
        let anomaly = 357.52911 + 35_999.05029 * t - 0.0001537 * t2
        let center = (1.914602 - 0.004817 * t - 0.000014 * t2) * sine(anomaly)
            + (0.019993 - 0.000101 * t) * sine(2 * anomaly) + 0.000289 * sine(3 * anomaly)
        let node = 125.04 - 1934.136 * t
        let longitude = 280.46646 + 36_000.76983 * t + 0.0003032 * t2 + center - 0.00569 - 0.00478 * sine(node)
        return longitude - 360 * (longitude / 360).rounded(.down)
    }

    /// Dynamical time minus universal time, in seconds.
    private static func deltaT(atJulianDay instant: Double) -> Double {
        let year = 2000 + (instant - 2_451_544.5) / 365.2425
        func polynomial(from origin: Double, _ coefficients: Double...) -> Double {
            coefficients.reversed().reduce(0) { $0 * (year - origin) + $1 }
        }
        switch year {
        case ..<1900: return polynomial(from: 1860, 7.62, 0.5737, -0.251754, 0.01680668, -0.0004473624, 1 / 233_174)
        case ..<1920: return polynomial(from: 1900, -2.79, 1.494119, -0.0598939, 0.0061966, -0.000197)
        case ..<1941: return polynomial(from: 1920, 21.20, 0.84493, -0.076100, 0.0020936)
        case ..<1961: return polynomial(from: 1950, 29.07, 0.407, -1 / 233, 1 / 2_547)
        case ..<1986: return polynomial(from: 1975, 45.45, 1.067, -1 / 260, -1 / 718)
        case ..<2005: return polynomial(from: 2000, 63.86, 0.3345, -0.060374, 0.0017275, 0.000651814, 0.00002373599)
        case ..<2050: return polynomial(from: 2000, 62.92, 0.32217, 0.005589)
        default:
            let centuries = (year - 1820) / 100
            return -20 + 32 * centuries * centuries - 0.5628 * (2150 - year)
        }
    }
}
