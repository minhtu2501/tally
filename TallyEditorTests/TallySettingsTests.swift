import AppKit
import SwiftUI
import XCTest

@MainActor
final class TallySettingsTests: XCTestCase {
    private var root: URL!
    private var backupFolder: URL!
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "TallySettingsTests-\(UUID().uuidString)")
        backupFolder = root.appending(path: "Backups", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: backupFolder, withIntermediateDirectories: true)
        suite = "TallySettingsTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    func testSettingsUsesStableTitleAndCompactTextSegmentedControlWithoutToolbar() throws {
        let workspace = makeWorkspace(theme: .amber)

        let (generalWindow, generalRoot) = hostSettings(workspace: workspace, initialTab: .general)
        defer { generalWindow.close() }

        XCTAssertEqual(generalWindow.title, "Settings", "Settings window title should stay stable as 'Settings'")
        XCTAssertTrue(generalWindow.toolbar == nil || generalWindow.toolbar?.items.isEmpty == true, "Settings should not install an icon preference toolbar")

        let segmented = try XCTUnwrap(findFirst(NSSegmentedControl.self, in: generalRoot), "Settings should use a native segmented control")
        XCTAssertEqual(segmented.segmentCount, 2)
        XCTAssertEqual(segmented.label(forSegment: 0), "General")
        XCTAssertEqual(segmented.label(forSegment: 1), "Backups")
        XCTAssertNil(segmented.image(forSegment: 0), "Segmented control should be text-only")
        XCTAssertNil(segmented.image(forSegment: 1), "Segmented control should be text-only")
        XCTAssertNil(segmented.selectedSegmentBezelColor, "Segmented control should keep native track styling on custom themes")
        XCTAssertEqual(segmented.selectedSegment, 0)

        let segmentedFrame = segmented.convert(segmented.bounds, to: nil)
        XCTAssertEqual(segmentedFrame.midX, generalWindow.contentLayoutRect.midX, accuracy: 8, "Segmented control should be centered")
        XCTAssertLessThan(segmentedFrame.width, 260, "Segmented control should be compact, not full-width")

        let (backupsWindow, backupsRoot) = hostSettings(workspace: workspace, initialTab: .backups)
        defer { backupsWindow.close() }

        XCTAssertEqual(backupsWindow.title, "Settings", "Settings window title should remain 'Settings' on Backups")
        let backupsSegmented = try XCTUnwrap(findFirst(NSSegmentedControl.self, in: backupsRoot))
        XCTAssertEqual(backupsSegmented.selectedSegment, 1)
    }

    func testSettingsOmitsRedundantGeneralAndBackupsHeadingsWhileKeepingGroupNames() {
        let generalHeadings = TallySettings.groupHeadings(for: .general)
        XCTAssertNil(generalHeadings.first ?? "unexpected", "First General group should omit a repetitive 'General' heading")
        XCTAssertFalse(generalHeadings.compactMap { $0 }.contains("General"))
        XCTAssertEqual(generalHeadings.compactMap { $0 }, ["Editor", "Results", "Shortcut"])

        let backupsHeadings = TallySettings.groupHeadings(for: .backups)
        XCTAssertFalse(backupsHeadings.compactMap { $0 }.contains("Backups"))
        XCTAssertEqual(backupsHeadings.compactMap { $0 }, ["Automatic Backups", "Snapshots & Recovery"])

        let workspace = makeWorkspace(theme: .amber)
        let (generalWindow, generalRoot) = hostSettings(workspace: workspace, initialTab: .general)
        defer { generalWindow.close() }
        // Confirm no extra NSTextField heading repeats "General" below the segmented control.
        let generalTextFields = findAll(NSTextField.self, in: generalRoot).map(\.stringValue)
        XCTAssertFalse(generalTextFields.contains("General"))

        let (backupsWindow, backupsRoot) = hostSettings(workspace: workspace, initialTab: .backups)
        defer { backupsWindow.close() }
        let backupsTextFields = findAll(NSTextField.self, in: backupsRoot).map(\.stringValue)
        XCTAssertFalse(backupsTextFields.contains("Backups"))
    }

    func testGeneralControlsUseConsistentNativePopupsAndRightAlignment() throws {
        let workspace = makeWorkspace(theme: .amber)
        let (window, rootView) = hostSettings(workspace: workspace, initialTab: .general)
        defer { window.close() }

        let popups = findAll(NSPopUpButton.self, in: rootView)
        XCTAssertEqual(popups.count, 5, "Expected 5 native popup pickers on General (Appearance, Color Theme, Font, Number Format, Default Currency)")

        let firstBezel = try XCTUnwrap(popups.first?.bezelStyle)
        let firstBordered = try XCTUnwrap(popups.first?.isBordered)
        let firstSize = try XCTUnwrap(popups.first?.controlSize)
        let maxXs = popups.map { $0.convert($0.bounds, to: nil).maxX }
        let referenceMaxX = try XCTUnwrap(maxXs.first)

        for popup in popups {
            XCTAssertEqual(popup.bezelStyle, firstBezel, "All popup controls including Font should share one bezel style")
            XCTAssertEqual(popup.isBordered, firstBordered, "All popup controls including Font should share bordered state")
            XCTAssertEqual(popup.controlSize, firstSize, "All popup controls including Font should share control size")
            let frame = popup.convert(popup.bounds, to: nil)
            XCTAssertEqual(frame.maxX, referenceMaxX, accuracy: 2.5, "Popup '\(popup.title)' should align on the right edge")
        }

        let steppers = findAll(NSStepper.self, in: rootView)
        XCTAssertEqual(steppers.count, 2, "Expected Font Size and Maximum Decimal Places steppers")
        for stepper in steppers {
            let frame = stepper.convert(stepper.bounds, to: nil)
            XCTAssertEqual(frame.maxX, referenceMaxX, accuracy: 3.0, "Steppers should align neatly with popup controls on the right")
        }
    }

    func testWindowTitlebarMatchesActiveThemeAndUpdatesOnThemeChange() {
        let workspace = makeWorkspace(theme: .amber)
        let (window, _) = hostSettings(workspace: workspace, initialTab: .general)
        defer { window.close() }

        XCTAssertTrue(window.titlebarAppearsTransparent, "Themed Settings window should let theme background flow into titlebar")
        XCTAssertEqual(window.backgroundColor, ColorTheme.amber.palette.windowBackground)

        workspace.preferences.colorTheme = .standard
        pumpRunLoop()
        XCTAssertFalse(window.titlebarAppearsTransparent, "Default theme should use standard macOS titlebar chrome")

        workspace.preferences.colorTheme = .ocean
        pumpRunLoop()
        XCTAssertTrue(window.titlebarAppearsTransparent)
        XCTAssertEqual(window.backgroundColor, ColorTheme.ocean.palette.windowBackground)
    }

    func testSettingsPanesAreCompactAndHandleSwitchingAndLongBackupErrorStates() async throws {
        let workspace = makeWorkspace(theme: .amber)
        let (window, rootView) = hostSettings(workspace: workspace, initialTab: .general)
        defer { window.close() }

        let generalHeight = rootView.fittingSize.height
        XCTAssertEqual(rootView.fittingSize.width, 480, accuracy: 2)
        XCTAssertGreaterThan(generalHeight, 320)
        XCTAssertLessThan(generalHeight, 500, "Compact General pane should remove excess vertical whitespace (was ~567pt)")

        // Switch via the real segmented control to Backups.
        let segmented = try XCTUnwrap(findFirst(NSSegmentedControl.self, in: rootView))
        segmented.selectedSegment = 1
        segmented.sendAction(segmented.action, to: segmented.target)
        pumpRunLoop()

        XCTAssertEqual(window.title, "Settings", "Switching to Backups must keep stable 'Settings' title")
        XCTAssertEqual(segmented.selectedSegment, 1)
        XCTAssertTrue(findAll(NSPopUpButton.self, in: rootView).isEmpty, "Backups pane should replace General popup controls")
        XCTAssertFalse(findAll(NSSwitch.self, in: rootView).isEmpty, "Backups pane should display the automatic backups switch")
        let backupsDefaultHeight = rootView.fittingSize.height
        XCTAssertGreaterThan(backupsDefaultHeight, 180)
        XCTAssertLessThan(backupsDefaultHeight, 360, "Default Backups pane should stay compact without wasted blank space")

        // Configure long folder name + failure error message and ensure layout expands cleanly without clipping or overflow.
        let longFolder = root.appending(
            path: "Very Long Synthetic Cloud Drive Backup Destination Folder Name For Tally Notepads",
            directoryHint: .isDirectory
        )
        try FileManager.default.createDirectory(at: longFolder, withIntermediateDirectories: true)
        try workspace.backups.chooseFolder(longFolder)
        workspace.backups.setEnabled(true)
        workspace.preferences.backupLastSuccessDate = Date(timeIntervalSince1970: 1766100000)
        workspace.preferences.backupLastSuccessCount = 3
        workspace.preferences.backupLastFailureMessage = "Couldn’t write to the backup folder because the volume is read-only or unavailable right now."
        pumpRunLoop()

        let backupsErrorHeight = rootView.fittingSize.height
        XCTAssertEqual(rootView.fittingSize.width, 480, accuracy: 2, "Long folder/error text must not widen the Settings window")
        XCTAssertGreaterThan(backupsErrorHeight, backupsDefaultHeight, "Error/path rows should expand cleanly rather than clip")
        XCTAssertLessThan(backupsErrorHeight, 460)
    }

    // MARK: - Helpers

    private func makeWorkspace(theme: ColorTheme) -> TallyWorkspace {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        workspace.preferences.colorTheme = theme
        workspace.preferences.appearance = .light
        return workspace
    }

    private func hostSettings(workspace: TallyWorkspace, initialTab: TallySettings.Tab) -> (NSWindow, NSView) {
        let controller = NSHostingController(rootView: TallySettings(workspace: workspace, initialTab: initialTab))
        controller.sceneBridgingOptions = [.toolbars, .title]
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 500),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentViewController = controller
        window.layoutIfNeeded()
        pumpRunLoop()
        controller.view.layoutSubtreeIfNeeded()
        let size = controller.view.fittingSize
        window.setContentSize(size)
        window.layoutIfNeeded()
        pumpRunLoop()
        controller.view.layoutSubtreeIfNeeded()
        return (window, controller.view)
    }

    private func pumpRunLoop() {
        RunLoop.main.run(until: .now.addingTimeInterval(0.05))
    }

    private func findFirst<V: NSView>(_ type: V.Type, in view: NSView) -> V? {
        if let match = view as? V { return match }
        for sub in view.subviews {
            if let match = findFirst(type, in: sub) { return match }
        }
        return nil
    }

    private func findAll<V: NSView>(_ type: V.Type, in view: NSView) -> [V] {
        var result: [V] = []
        if let match = view as? V { result.append(match) }
        for sub in view.subviews {
            result.append(contentsOf: findAll(type, in: sub))
        }
        return result
    }
}
