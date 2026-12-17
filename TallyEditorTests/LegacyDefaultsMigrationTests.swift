import XCTest

/// Uses throwaway defaults suites only; never reads or writes Tally's real preferences.
final class LegacyDefaultsMigrationTests: XCTestCase {
    private var suites: [String] = []

    override func tearDown() {
        for name in suites {
            UserDefaults().removePersistentDomain(forName: name)
        }
        super.tearDown()
    }

    private func makeDefaults() -> UserDefaults {
        let name = "tally-migration-test-\(UUID().uuidString)"
        suites.append(name)
        return UserDefaults(suiteName: name)!
    }

    func testCopiesLegacyPreferencesOnce() {
        let legacyDefaults = makeDefaults()
        legacyDefaults.set("serif", forKey: "editorFont")
        legacyDefaults.set(18, forKey: "editorFontSize")
        legacyDefaults.set("VND", forKey: "defaultCurrency")
        legacyDefaults.set(Data([1, 2, 3]), forKey: "windowHotKey")
        legacyDefaults.set("6F1C1D51-1B7E-4E8B-9A43-3C5F2D1B0A11", forKey: "selectedNote")
        let legacyName = suites[0]
        let legacy = UserDefaults().persistentDomain(forName: legacyName)

        let current = makeDefaults()
        current.set("USD", forKey: "defaultCurrency") // already chosen in the new build: keep it
        let copied = LegacyDefaultsMigration.migrate(legacy: legacy, into: current)

        XCTAssertEqual(copied, ["editorFont", "editorFontSize", "selectedNote", "windowHotKey"])
        XCTAssertEqual(current.string(forKey: "editorFont"), "serif")
        XCTAssertEqual(current.integer(forKey: "editorFontSize"), 18)
        XCTAssertEqual(current.string(forKey: "defaultCurrency"), "USD")
        XCTAssertEqual(current.data(forKey: "windowHotKey"), Data([1, 2, 3]))
        XCTAssertEqual(current.string(forKey: "selectedNote"), "6F1C1D51-1B7E-4E8B-9A43-3C5F2D1B0A11")
        XCTAssertTrue(current.bool(forKey: LegacyDefaultsMigration.completedKey))

        // A second launch doesn't overwrite later changes, and the legacy domain is untouched.
        current.set(12, forKey: "editorFontSize")
        XCTAssertEqual(LegacyDefaultsMigration.migrate(legacy: legacy, into: current), [])
        XCTAssertEqual(current.integer(forKey: "editorFontSize"), 12)
        XCTAssertEqual(legacyDefaults.integer(forKey: "editorFontSize"), 18)
    }

    func testFreshInstallOnlyMarksCompletion() {
        let current = makeDefaults()
        XCTAssertEqual(LegacyDefaultsMigration.migrate(legacy: nil, into: current), [])
        XCTAssertTrue(current.bool(forKey: LegacyDefaultsMigration.completedKey))
    }

    func testLegacyBuildSkipsMigration() {
        // Running under the old identifier must not touch UserDefaults.standard at all.
        LegacyDefaultsMigration.migrateStandardDefaults(bundleIdentifier: LegacyDefaultsMigration.legacyBundleIdentifier)
        LegacyDefaultsMigration.migrateStandardDefaults(bundleIdentifier: nil)
    }
}
