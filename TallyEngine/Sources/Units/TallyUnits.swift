import Foundation

public struct TallyUnits: UnitProviding {
    public init() {}

    public func unit(for symbol: String) -> Unit? {
        let symbol = symbol.trimmingCharacters(in: .whitespacesAndNewlines)
        return (Self.symbols[symbol] ?? Self.aliases[symbol.lowercased()])?.unit
    }

    public func convert(_ amount: Decimal, from source: Unit, to destination: Unit) throws -> Decimal {
        guard let from = Self.definition(of: source), let to = Self.definition(of: destination) else {
            throw Diagnostic(message: "Unknown unit")
        }
        guard source.dimension == destination.dimension else {
            throw Diagnostic(message: "Cannot convert \(source.symbol) to \(destination.symbol)")
        }
        guard !amount.isNaN else {
            throw Diagnostic(message: "Invalid amount")
        }
        guard source != destination else { return amount }

        let result: Decimal
        if source.dimension == .temperature {
            let kelvinOffset = Decimal(27315) / 100
            let celsius: Decimal
            switch source.symbol {
            case "°F": celsius = Self.scaled(amount - 32, by: 5, over: 9)
            case "K": celsius = amount - kelvinOffset
            default: celsius = amount
            }
            switch destination.symbol {
            case "°F": result = Self.scaled(celsius, by: 9, over: 5) + 32
            case "K": result = celsius + kelvinOffset
            default: result = celsius
            }
        } else {
            result = Self.scaled(amount, by: from.factor, over: to.factor)
        }
        guard !result.isNaN else {
            throw Diagnostic(message: "Unit conversion is outside the supported numeric range")
        }
        return result
    }

    private static func scaled(_ amount: Decimal, by numerator: Decimal, over denominator: Decimal) -> Decimal {
        if numerator == denominator { return amount }

        // Preserve exact factors where possible and avoid an out-of-range intermediate.
        let intermediate = DecimalArithmetic.multiply(amount, numerator)
        if intermediate.isNaN || (intermediate == 0 && amount != 0) {
            return DecimalArithmetic.multiply(amount, numerator / denominator)
        }
        return DecimalArithmetic.divide(intermediate, denominator)
    }

    private struct Definition: Sendable {
        let unit: Unit
        let factor: Decimal
        let aliases: [String]

        init(_ symbol: String, _ dimension: UnitDimension, _ factor: Decimal, _ aliases: [String]) {
            self.unit = Unit(symbol: symbol, dimension: dimension)
            self.factor = factor
            self.aliases = aliases
        }
    }

    private static let definitions: [Definition] = [
        // Factors are relative to meters, grams, liters, seconds, and bits.
        .init("mm", .length, Decimal(1) / 1_000, ["mm", "millimeter", "millimeters", "millimetre", "millimetres"]),
        .init("cm", .length, Decimal(1) / 100, ["cm", "centimeter", "centimeters", "centimetre", "centimetres"]),
        .init("m", .length, 1, ["m", "meter", "meters", "metre", "metres"]),
        .init("km", .length, 1_000, ["km", "kilometer", "kilometers", "kilometre", "kilometres"]),
        .init("in", .length, Decimal(254) / 10_000, ["in", "inch", "inches"]),
        .init("ft", .length, Decimal(3048) / 10_000, ["ft", "foot", "feet"]),
        .init("yd", .length, Decimal(9144) / 10_000, ["yd", "yard", "yards"]),
        .init("mi", .length, Decimal(1609344) / 1_000, ["mi", "mile", "miles"]),
        .init("mg", .mass, Decimal(1) / 1_000, ["mg", "milligram", "milligrams"]),
        .init("g", .mass, 1, ["g", "gram", "grams"]),
        .init("kg", .mass, 1_000, ["kg", "kilogram", "kilograms"]),
        .init("t", .mass, 1_000_000, ["t", "tonne", "tonnes", "metric ton", "metric tons"]),
        .init("oz", .mass, Decimal(28349523125) / 1_000_000_000, ["oz", "ounce", "ounces"]),
        .init("lb", .mass, Decimal(45359237) / 100_000, ["lb", "lbs", "pound", "pounds"]),
        .init("mL", .volume, Decimal(1) / 1_000, ["ml", "milliliter", "milliliters", "millilitre", "millilitres"]),
        .init("L", .volume, 1, ["l", "liter", "liters", "litre", "litres"]),
        .init("tsp", .volume, Decimal(3785411784) / 768_000_000_000, ["tsp", "teaspoon", "teaspoons"]),
        .init("tbsp", .volume, Decimal(3785411784) / 256_000_000_000, ["tbsp", "tablespoon", "tablespoons"]),
        .init("fl oz", .volume, Decimal(3785411784) / 128_000_000_000, ["fl oz", "fluid ounce", "fluid ounces"]),
        .init("cup", .volume, Decimal(3785411784) / 16_000_000_000, ["cup", "cups"]),
        .init("pt", .volume, Decimal(3785411784) / 8_000_000_000, ["pt", "pint", "pints"]),
        .init("qt", .volume, Decimal(3785411784) / 4_000_000_000, ["qt", "quart", "quarts"]),
        .init("gal", .volume, Decimal(3785411784) / 1_000_000_000, ["gal", "gallon", "gallons"]),
        .init("°C", .temperature, 1, ["°c", "c", "celsius", "degree celsius", "degrees celsius"]),
        .init("°F", .temperature, 1, ["°f", "f", "fahrenheit", "degree fahrenheit", "degrees fahrenheit"]),
        .init("K", .temperature, 1, ["k", "°k", "kelvin", "kelvins"]),
        .init("ms", .time, Decimal(1) / 1_000, ["ms", "millisecond", "milliseconds"]),
        .init("s", .time, 1, ["s", "sec", "secs", "second", "seconds"]),
        .init("min", .time, 60, ["min", "mins", "minute", "minutes"]),
        .init("h", .time, 3_600, ["h", "hr", "hrs", "hour", "hours"]),
        .init("d", .time, 86_400, ["d", "day", "days"]),
        .init("wk", .time, 604_800, ["w", "wk", "wks", "week", "weeks"]),
        .init("b", .data, 1, ["bit", "bits"]),
        .init("kb", .data, 1_000, ["kilobit", "kilobits"]),
        .init("Mb", .data, 1_000_000, ["megabit", "megabits"]),
        .init("Gb", .data, 1_000_000_000, ["gigabit", "gigabits"]),
        .init("Tb", .data, 1_000_000_000_000, ["terabit", "terabits"]),
        .init("B", .data, 8, ["byte", "bytes"]),
        .init("KB", .data, 8_000, ["kilobyte", "kilobytes"]),
        .init("MB", .data, 8_000_000, ["megabyte", "megabytes"]),
        .init("GB", .data, 8_000_000_000, ["gigabyte", "gigabytes"]),
        .init("TB", .data, 8_000_000_000_000, ["terabyte", "terabytes"]),
        .init("KiB", .data, 8_192, ["kibibyte", "kibibytes"]),
        .init("MiB", .data, 8_388_608, ["mebibyte", "mebibytes"]),
        .init("GiB", .data, 8_589_934_592, ["gibibyte", "gibibytes"]),
        .init("TiB", .data, 8_796_093_022_208, ["tebibyte", "tebibytes"]),
    ]

    private static func definition(of unit: Unit) -> Definition? {
        guard let definition = symbols[unit.symbol] ?? goldWeights[unit.symbol], definition.unit == unit else { return nil }
        return definition
    }

    /// The result of `50tr sang chỉ vàng` converts to other weights, as `prev to g`. These words are never
    /// read as units on their own, so `3 cây bút` stays a note.
    private static let goldWeights = Dictionary(uniqueKeysWithValues: GoldWeight.allCases.map {
        ($0.rawValue, Definition($0.rawValue, .mass, $0.grams, []))
    })

    private static let symbols = Dictionary(uniqueKeysWithValues: definitions.map { ($0.unit.symbol, $0) })

    private static let aliases = Dictionary(uniqueKeysWithValues: definitions.flatMap { definition in
        definition.aliases.map { ($0, definition) }
    })
}
