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

    /// macOS 27 creates the app's workspace once NSApplication is already running, after it posted
    /// willFinishLaunching; the stored choice must still apply before the first window appears.
    func testStoredChoiceAppliesWhenTheWorkspaceIsCreatedAfterLaunchBegan() throws {
        let app = NSApplication.shared
        let before = app.appearance
        defer { app.appearance = before }
        let root = FileManager.default.temporaryDirectory.appending(path: "AppearancePreferenceTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }

        for (choice, expected) in [(TallyPreferences.Appearance.light, NSAppearance.Name.aqua), (.dark, .darkAqua)] {
            defaults.set(choice.rawValue, forKey: "appearance")
            app.appearance = nil
            _ = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
            XCTAssertEqual(app.appearance?.name, expected, "\(choice)")
        }
        defaults.set(TallyPreferences.Appearance.system.rawValue, forKey: "appearance")
        app.appearance = NSAppearance(named: .darkAqua)
        _ = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        XCTAssertNil(app.appearance, "System follows macOS")
    }

    func testMapsToNSAppearance() {
        XCTAssertNil(TallyPreferences.Appearance.system.nsAppearance)
        XCTAssertEqual(TallyPreferences.Appearance.light.nsAppearance?.name, .aqua)
        XCTAssertEqual(TallyPreferences.Appearance.dark.nsAppearance?.name, .darkAqua)
    }
}
