import AppKit
import XCTest

/// Uses throwaway defaults suites only; never reads or writes Tally's real preferences.
@MainActor
final class AppearancePreferenceTests: XCTestCase {
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        suite = "AppearancePreferenceTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    func testDefaultsToSystem() {
        XCTAssertEqual(TallyPreferences(defaults: defaults).appearance, .system)
    }

    func testPersistsEachChoice() {
        for choice in [TallyPreferences.Appearance.dark, .light, .system] {
            TallyPreferences(defaults: defaults).appearance = choice
            XCTAssertEqual(defaults.string(forKey: "appearance"), choice.rawValue)
            XCTAssertEqual(TallyPreferences(defaults: defaults).appearance, choice)
        }
    }

    func testUnknownStoredValueFallsBackToSystem() {
        defaults.set("solarized", forKey: "appearance")
        XCTAssertEqual(TallyPreferences(defaults: defaults).appearance, .system)
        defaults.set(7, forKey: "appearance")
        XCTAssertEqual(TallyPreferences(defaults: defaults).appearance, .system)
    }

    func testMapsToNSAppearance() {
        XCTAssertNil(TallyPreferences.Appearance.system.nsAppearance)
        XCTAssertEqual(TallyPreferences.Appearance.light.nsAppearance?.name, .aqua)
        XCTAssertEqual(TallyPreferences.Appearance.dark.nsAppearance?.name, .darkAqua)
    }
}
