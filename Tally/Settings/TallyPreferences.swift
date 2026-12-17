import AppKit
import Observation

@MainActor
@Observable
final class TallyPreferences {
    enum EditorFont: String, CaseIterable, Identifiable {
        case mono, system, reader

        var id: Self { self }
        var title: String {
            switch self {
            case .mono: "Monospaced"
            case .system: "System Sans"
            case .reader: "System Serif"
            }
        }

        func font(size: CGFloat) -> NSFont {
            switch self {
            case .mono: .monospacedSystemFont(ofSize: size, weight: .regular)
            case .system: .systemFont(ofSize: size)
            case .reader:
                NSFont.systemFont(ofSize: size).fontDescriptor.withDesign(.serif)
                    .flatMap { NSFont(descriptor: $0, size: size) } ?? .systemFont(ofSize: size)
            }
        }
    }

    enum NumberStyle: String, CaseIterable, Identifiable {
        case system, english, german, french

        var id: Self { self }
        var title: String {
            switch self {
            case .system: "System"
            case .english: "1,234.56"
            case .german: "1.234,56"
            case .french: "1 234,56"
            }
        }

        var locale: Locale? {
            switch self {
            case .system: nil
            case .english: Locale(identifier: "en_US")
            case .german: Locale(identifier: "de_DE")
            case .french: Locale(identifier: "fr_FR")
            }
        }
    }

    static let fontSizes = 11...32
    static let precisions = 0...12
    static let currencies = Locale.Currency.isoCurrencies.map(\.identifier).sorted()

    private let defaults: UserDefaults
    private var storedFontSize: Int
    private var storedPrecision: Int
    private var storedCurrency: String

    var fontFamily: EditorFont {
        didSet { defaults.set(fontFamily.rawValue, forKey: "editorFont") }
    }
    var fontSize: Int {
        get { storedFontSize }
        set {
            storedFontSize = min(max(newValue, Self.fontSizes.lowerBound), Self.fontSizes.upperBound)
            defaults.set(storedFontSize, forKey: "editorFontSize")
        }
    }
    var numberStyle: NumberStyle {
        didSet { defaults.set(numberStyle.rawValue, forKey: "numberStyle") }
    }
    var precision: Int {
        get { storedPrecision }
        set {
            storedPrecision = min(max(newValue, Self.precisions.lowerBound), Self.precisions.upperBound)
            defaults.set(storedPrecision, forKey: "decimalPrecision")
        }
    }
    var currency: String {
        get { storedCurrency }
        set {
            guard Self.currencies.contains(newValue) else { return }
            storedCurrency = newValue
            defaults.set(newValue, forKey: "defaultCurrency")
        }
    }
    var hotKey: GlobalShortcut? {
        didSet { defaults.set(hotKey.flatMap { try? JSONEncoder().encode($0) }, forKey: "windowHotKey") }
    }

    var font: NSFont { fontFamily.font(size: CGFloat(fontSize)) }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        fontFamily = defaults.string(forKey: "editorFont").flatMap(EditorFont.init(rawValue:)) ?? .mono
        let size = defaults.object(forKey: "editorFontSize") as? Int ?? 15
        storedFontSize = Self.fontSizes.contains(size) ? size : 15
        numberStyle = defaults.string(forKey: "numberStyle").flatMap(NumberStyle.init(rawValue:)) ?? .system
        let precision = defaults.object(forKey: "decimalPrecision") as? Int ?? 6
        storedPrecision = Self.precisions.contains(precision) ? precision : 6
        let code = defaults.string(forKey: "defaultCurrency") ?? "USD"
        storedCurrency = Self.currencies.contains(code) ? code : "USD"
        hotKey = defaults.data(forKey: "windowHotKey").flatMap { try? JSONDecoder().decode(GlobalShortcut.self, from: $0) }
    }
}
