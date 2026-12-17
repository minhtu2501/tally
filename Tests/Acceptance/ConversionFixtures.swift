import TallyEngine

extension AcceptanceFixtures {
    static let conversions: [AcceptanceFixture] = [
        .init("length-literal", "5 km", .quantity(5, destination: "km", dimension: .length)),
        .init("kilometers-to-meters", "2 km to m", .quantity(2_000, destination: "m", dimension: .length)),
        .init("meters-to-kilometers", "750 m in km", .quantity(
            fixtureDecimal("0.75"), destination: "km", dimension: .length
        )),
        .init("meters-to-centimeters", "1.25 m to cm", .quantity(125, destination: "cm", dimension: .length)),
        .init("millimeters-to-centimeters", "25 mm to cm", .quantity(
            fixtureDecimal("2.5"), destination: "cm", dimension: .length
        )),
        .init("kilometers-to-miles", "5 km in miles", .quantity(
            fixtureDecimal("3.106855961"), destination: "miles", dimension: .length,
            accuracy: fixtureDecimal("0.000001")
        )),
        .init("miles-to-kilometers", "1 mi to km", .quantity(
            fixtureDecimal("1.609344"), destination: "km", dimension: .length,
            accuracy: fixtureDecimal("0.000001")
        )),
        .init("feet-to-centimeters", "1 ft to cm", .quantity(
            fixtureDecimal("30.48"), destination: "cm", dimension: .length,
            accuracy: fixtureDecimal("0.000001")
        )),
        .init("zero-length-conversion", "0 km to m", .quantity(0, destination: "m", dimension: .length)),
        .init("mass-literal", "2 kg", .quantity(2, destination: "kg", dimension: .mass)),
        .init("kilograms-to-grams", "2.5 kg to g", .quantity(2_500, destination: "g", dimension: .mass)),
        .init("grams-to-kilograms", "250 g to kg", .quantity(
            fixtureDecimal("0.25"), destination: "kg", dimension: .mass
        )),
        .init("milligrams-to-grams", "125 mg in g", .quantity(
            fixtureDecimal("0.125"), destination: "g", dimension: .mass
        )),
        .init("pounds-to-grams", "1 lb to g", .quantity(
            fixtureDecimal("453.59237"), destination: "g", dimension: .mass,
            accuracy: fixtureDecimal("0.000001")
        )),
        .init("volume-literal", "3 L", .quantity(3, destination: "L", dimension: .volume)),
        .init("liters-to-milliliters", "1.75 L to mL", .quantity(1_750, destination: "mL", dimension: .volume)),
        .init("milliliters-to-liters", "625 mL in L", .quantity(
            fixtureDecimal("0.625"), destination: "L", dimension: .volume
        )),
        .init("temperature-literal", "25 °C", .quantity(25, destination: "°C", dimension: .temperature)),
        .init("celsius-freezing-to-fahrenheit", "0 °C to °F", .quantity(32, destination: "°F", dimension: .temperature)),
        .init("celsius-boiling-to-fahrenheit", "100 °C to °F", .quantity(
            212, destination: "°F", dimension: .temperature, accuracy: fixtureDecimal("0.000001")
        )),
        .init("fahrenheit-freezing-to-celsius", "32 °F in °C", .quantity(0, destination: "°C", dimension: .temperature)),
        .init("fahrenheit-boiling-to-celsius", "212 °F to °C", .quantity(
            100, destination: "°C", dimension: .temperature, accuracy: fixtureDecimal("0.000001")
        )),
        .init("celsius-fahrenheit-intersection", "-40 °C to °F", .quantity(
            -40, destination: "°F", dimension: .temperature, accuracy: fixtureDecimal("0.000001")
        )),
        // `K` after a number means thousand, so Kelvin amounts are written `kelvin` or `°K`.
        .init("kelvin-to-celsius", "273.15 kelvin to °C", .quantity(0, destination: "°C", dimension: .temperature)),
        .init("degree-kelvin-to-celsius", "273.15 °K to °C", .quantity(0, destination: "°C", dimension: .temperature)),
        .init("kelvin-literal", "300 kelvin", .quantity(300, destination: "K", dimension: .temperature)),
        .init("celsius-to-kelvin", "0 °C to K", .quantity(
            fixtureDecimal("273.15"), destination: "K", dimension: .temperature
        )),
        .init("time-literal", "2 hours", .quantity(2, destination: "hours", dimension: .time)),
        .init("hours-to-minutes", "1.5 hours to minutes", .quantity(90, destination: "minutes", dimension: .time)),
        .init("minutes-to-seconds", "2 minutes in seconds", .quantity(120, destination: "seconds", dimension: .time)),
        .init("seconds-to-minutes", "90 seconds to minutes", .quantity(
            fixtureDecimal("1.5"), destination: "minutes", dimension: .time
        )),
        .init("days-to-hours", "1 day to hours", .quantity(24, destination: "hours", dimension: .time)),
        .init("weeks-to-days", "2 weeks to days", .quantity(14, destination: "days", dimension: .time)),
        .init("data-literal", "2 MB", .quantity(2, destination: "MB", dimension: .data)),
        .init("gigabytes-to-megabytes", "3 GB to MB", .quantity(3_000, destination: "MB", dimension: .data)),
        .init("megabytes-to-gigabytes", "250 MB in GB", .quantity(
            fixtureDecimal("0.25"), destination: "GB", dimension: .data
        )),
        .init("kilobytes-to-bytes", "1.25 KB to B", .quantity(1_250, destination: "B", dimension: .data)),
        .init("same-unit-conversion", "12 kg to kg", .quantity(12, destination: "kg", dimension: .mass)),
        .init("incompatible-unit-conversion", "5 km to kg", .diagnostic),
        .init("unknown-unit-destination", "5 km to marbles", .diagnostic),
        .init("missing-conversion-destination", "3 GB to", .diagnostic),
    ]
}
