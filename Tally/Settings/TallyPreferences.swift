import AppKit
import Observation
import TallyEngine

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

    enum Appearance: String, CaseIterable, Identifiable {
        case system, light, dark

        var id: Self { self }
        var title: String {
            switch self {
            case .system: "System"
            case .light: "Light"
            case .dark: "Dark"
            }
        }

        /// The app-wide override; nil follows macOS, including later changes.
        var nsAppearance: NSAppearance? {
            switch self {
            case .system: nil
            case .light: NSAppearance(named: .aqua)
            case .dark: NSAppearance(named: .darkAqua)
            }
        }
    }

    private static func storedWidth(_ key: String, in defaults: UserDefaults) -> Double? {
        (defaults.object(forKey: key) as? Double).flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
    }

    static let fontSizes = 11...32
    static let precisions = 0...12
    static let currencies = Locale.Currency.isoCurrencies.map(\.identifier).sorted()

    private let defaults: UserDefaults
    private var storedFontSize: Int
    private var storedPrecision: Int
    private var storedCurrency: String

    var appearance: Appearance {
        didSet { defaults.set(appearance.rawValue, forKey: "appearance") }
    }
    var colorTheme: ColorTheme {
        didSet { defaults.set(colorTheme.rawValue, forKey: "colorTheme") }
    }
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
    /// Results column widths the user dragged to; nil is the default. The quick panel is much narrower
    /// than the full window, so it remembers its own.
    var resultsWidth: Double? {
        didSet { defaults.set(resultsWidth, forKey: "resultsWidth") }
    }
    var quickResultsWidth: Double? {
        didSet { defaults.set(quickResultsWidth, forKey: "quickResultsWidth") }
    }
    var hotKey: GlobalShortcut? {
        didSet { defaults.set(hotKey.flatMap { try? JSONEncoder().encode($0) }, forKey: "windowHotKey") }
    }
    var backupEnabled: Bool {
        didSet { defaults.set(backupEnabled as Any?, forKey: "backupEnabled") }
    }
    var backupFolderBookmark: Data? {
        didSet { defaults.set(backupFolderBookmark, forKey: "backupFolderBookmark") }
    }
    var backupFolderPath: String? {
        didSet { defaults.set(backupFolderPath, forKey: "backupFolderPath") }
    }
    var backupLastSuccessDate: Date? {
        didSet { defaults.set(backupLastSuccessDate, forKey: "backupLastSuccessDate") }
    }
    var backupLastSuccessCount: Int? {
        didSet { defaults.set(backupLastSuccessCount, forKey: "backupLastSuccessCount") }
    }
    var backupLastFailureDate: Date? {
        didSet { defaults.set(backupLastFailureDate, forKey: "backupLastFailureDate") }
    }
    var backupLastFailureMessage: String? {
        didSet { defaults.set(backupLastFailureMessage, forKey: "backupLastFailureMessage") }
    }
    var automaticallyCheckForUpdates: Bool {
        didSet { defaults.set(automaticallyCheckForUpdates, forKey: "automaticallyCheckForUpdates") }
    }
    var lastUpdateCheckDate: Date? {
        didSet { defaults.set(lastUpdateCheckDate, forKey: "lastUpdateCheckDate") }
    }
    var skippedUpdateVersion: String? {
        didSet { defaults.set(skippedUpdateVersion, forKey: "skippedUpdateVersion") }
    }

    /// The owner's account as typed in Settings → Transfers. It stays in these preferences: never in a note, a
    /// backup or a log, and no request sends it.
    var transferBankBIN: String? {
        didSet {
            defaults.set(transferBankBIN, forKey: "transferBankBIN")
            if transferBankBIN != oldValue { addsTransferCodes = false }
        }
    }
    var transferAccountNumber: String {
        didSet {
            defaults.set(transferAccountNumber, forKey: "transferAccountNumber")
            turnOffIncompleteTransferCodes()
        }
    }
    var transferHolderName: String {
        didSet { defaults.set(transferHolderName, forKey: "transferHolderName") }
    }
    var transferTag: String {
        didSet {
            defaults.set(transferTag, forKey: "transferTag")
            turnOffIncompleteTransferCodes()
        }
    }
    /// The switch. Choosing another bank, or an account number or tag that becomes empty or invalid, turns it off
    /// until the user turns it on again. Changing one valid detail to another at the same bank keeps it on.
    var addsTransferCodes: Bool {
        didSet {
            defaults.set(addsTransferCodes, forKey: "addsTransferCodes")
            turnOffIncompleteTransferCodes()
        }
    }

    private func turnOffIncompleteTransferCodes() {
        if addsTransferCodes, transferAccount == nil { addsTransferCodes = false }
    }

    /// Nil until the bank, account number and tag are filled in and valid.
    var transferAccount: TransferAccount? {
        TransferAccount(bankBIN: transferBankBIN, number: transferAccountNumber, holder: transferHolderName, tag: transferTag)
    }

    var font: NSFont { fontFamily.font(size: CGFloat(fontSize)) }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        appearance = defaults.string(forKey: "appearance").flatMap(Appearance.init(rawValue:)) ?? .system
        colorTheme = defaults.string(forKey: "colorTheme").flatMap(ColorTheme.init(rawValue:)) ?? .standard
        fontFamily = defaults.string(forKey: "editorFont").flatMap(EditorFont.init(rawValue:)) ?? .mono
        let size = defaults.object(forKey: "editorFontSize") as? Int ?? 15
        storedFontSize = Self.fontSizes.contains(size) ? size : 15
        numberStyle = defaults.string(forKey: "numberStyle").flatMap(NumberStyle.init(rawValue:)) ?? .system
        let precision = defaults.object(forKey: "decimalPrecision") as? Int ?? 6
        storedPrecision = Self.precisions.contains(precision) ? precision : 6
        let code = defaults.string(forKey: "defaultCurrency") ?? "USD"
        storedCurrency = Self.currencies.contains(code) ? code : "USD"
        resultsWidth = Self.storedWidth("resultsWidth", in: defaults)
        quickResultsWidth = Self.storedWidth("quickResultsWidth", in: defaults)
        hotKey = defaults.data(forKey: "windowHotKey").flatMap { try? JSONDecoder().decode(GlobalShortcut.self, from: $0) }
        backupEnabled = defaults.object(forKey: "backupEnabled") as? Bool ?? false
        backupFolderBookmark = defaults.data(forKey: "backupFolderBookmark")
        backupFolderPath = defaults.string(forKey: "backupFolderPath")
        backupLastSuccessDate = defaults.object(forKey: "backupLastSuccessDate") as? Date
        backupLastSuccessCount = defaults.object(forKey: "backupLastSuccessCount") as? Int
        backupLastFailureDate = defaults.object(forKey: "backupLastFailureDate") as? Date
        backupLastFailureMessage = defaults.string(forKey: "backupLastFailureMessage")
        automaticallyCheckForUpdates = defaults.object(forKey: "automaticallyCheckForUpdates") as? Bool ?? true
        lastUpdateCheckDate = defaults.object(forKey: "lastUpdateCheckDate") as? Date
        skippedUpdateVersion = defaults.string(forKey: "skippedUpdateVersion")
        transferBankBIN = defaults.string(forKey: "transferBankBIN")
            .flatMap { VietnameseBank.named(byBIN: $0) == nil ? nil : $0 }
        transferAccountNumber = defaults.string(forKey: "transferAccountNumber") ?? ""
        transferHolderName = defaults.string(forKey: "transferHolderName") ?? ""
        transferTag = defaults.string(forKey: "transferTag") ?? ""
        addsTransferCodes = defaults.object(forKey: "addsTransferCodes") as? Bool ?? false
        // The saved bank may have left the list.
        turnOffIncompleteTransferCodes()
    }
}
