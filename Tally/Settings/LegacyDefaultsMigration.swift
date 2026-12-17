import Foundation

/// Copies settings saved under Tally's pre-1.0 bundle identifier into the current defaults, once.
///
/// Tally stores preferences in UserDefaults, which macOS keys by bundle identifier. Notes and exchange
/// rates live in `~/Library/Application Support/Tally/`, which doesn't depend on the identifier, so
/// only preferences (font, number format, decimals, default currency, shortcut, selected note,
/// window state) need to move.
enum LegacyDefaultsMigration {
    static let legacyBundleIdentifier = "local.tally.Tally"
    static let completedKey = "legacyDefaultsMigrated"

    /// Migrates the legacy domain into `UserDefaults.standard` unless this build still uses it.
    static func migrateStandardDefaults(bundleIdentifier: String? = Bundle.main.bundleIdentifier) {
        guard let bundleIdentifier, bundleIdentifier != legacyBundleIdentifier else { return }
        let defaults = UserDefaults.standard
        migrate(legacy: defaults.persistentDomain(forName: legacyBundleIdentifier), into: defaults)
    }

    /// Copies each legacy value whose key isn't already set, then records that migration ran.
    /// Returns the keys that were copied. Runs at most once per defaults domain; the legacy
    /// domain is left untouched so an older build keeps working.
    @discardableResult
    static func migrate(legacy: [String: Any]?, into defaults: UserDefaults) -> [String] {
        guard !defaults.bool(forKey: completedKey) else { return [] }
        var copied: [String] = []
        for (key, value) in legacy ?? [:] where key != completedKey && defaults.object(forKey: key) == nil {
            defaults.set(value, forKey: key)
            copied.append(key)
        }
        defaults.set(true, forKey: completedKey)
        return copied.sorted()
    }
}
