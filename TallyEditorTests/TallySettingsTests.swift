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

    func testSettingsUsesStableTitleAndCompactFourTabTextSegmentedControlWithoutToolbar() throws {
        let workspace = makeWorkspace(theme: .amber)

        let (generalWindow, generalRoot) = hostSettings(workspace: workspace, initialTab: .general)
        defer { generalWindow.close() }

        XCTAssertEqual(generalWindow.title, "Settings", "Settings window title should stay stable as 'Settings'")
        XCTAssertTrue(generalWindow.toolbar == nil || generalWindow.toolbar?.items.isEmpty == true, "Settings should not install an icon preference toolbar")

        let segmented = try XCTUnwrap(findFirst(NSSegmentedControl.self, in: generalRoot), "Settings should use a native segmented control")
        XCTAssertEqual(segmented.segmentCount, 4)
        let expectedTitles = ["General", "Editor", "Backups", "Updates"]
        for (index, title) in expectedTitles.enumerated() {
            XCTAssertEqual(segmented.label(forSegment: index), title)
            XCTAssertNil(segmented.image(forSegment: index), "Segmented control should be text-only")
        }
        XCTAssertNil(segmented.selectedSegmentBezelColor, "Segmented control should keep native track styling on custom themes")
        XCTAssertEqual(segmented.selectedSegment, 0)

        let segmentedFrame = segmented.convert(segmented.bounds, to: nil)
        XCTAssertEqual(segmentedFrame.midX, generalWindow.contentLayoutRect.midX, accuracy: 8, "Segmented control should be centered")
        XCTAssertLessThan(segmentedFrame.width, 380, "Segmented control should stay compact, not full-width")

        for (index, tab) in TallySettings.Tab.allCases.enumerated() {
            let (tabWindow, tabRoot) = hostSettings(workspace: workspace, initialTab: tab)
            defer { tabWindow.close() }
            XCTAssertEqual(tabWindow.title, "Settings", "Settings window title should remain 'Settings' on \(tab.title)")
            let tabSegmented = try XCTUnwrap(findFirst(NSSegmentedControl.self, in: tabRoot))
            XCTAssertEqual(tabSegmented.selectedSegment, index)
        }
    }

    func testSettingsGroupHeadingsMatchFourTabStructure() {
        let generalHeadings = TallySettings.groupHeadings(for: .general)
        XCTAssertNil(generalHeadings.first ?? "unexpected", "First General group should omit a repetitive 'General' heading")
        XCTAssertFalse(generalHeadings.compactMap { $0 }.contains("General"))
        XCTAssertEqual(generalHeadings.compactMap { $0 }, ["Shortcut"])

        let editorHeadings = TallySettings.groupHeadings(for: .editor)
        XCTAssertEqual(editorHeadings.compactMap { $0 }, ["Editor", "Results"])

        let backupsHeadings = TallySettings.groupHeadings(for: .backups)
        XCTAssertFalse(backupsHeadings.compactMap { $0 }.contains("Backups"))
        XCTAssertEqual(backupsHeadings.compactMap { $0 }, ["Automatic Backups", "Snapshots & Recovery"])

        let updatesHeadings = TallySettings.groupHeadings(for: .updates)
        XCTAssertFalse(updatesHeadings.compactMap { $0 }.contains("Updates"))
        XCTAssertEqual(updatesHeadings.compactMap { $0 }, ["Automatic Checks", "Software Update"])

        let workspace = makeWorkspace(theme: .amber)
        let (generalWindow, generalRoot) = hostSettings(workspace: workspace, initialTab: .general)
        defer { generalWindow.close() }
        let generalTextFields = findAll(NSTextField.self, in: generalRoot).map(\.stringValue)
        XCTAssertFalse(generalTextFields.contains("General"))

        let (backupsWindow, backupsRoot) = hostSettings(workspace: workspace, initialTab: .backups)
        defer { backupsWindow.close() }
        let backupsTextFields = findAll(NSTextField.self, in: backupsRoot).map(\.stringValue)
        XCTAssertFalse(backupsTextFields.contains("Backups"))
    }

    func testGeneralAndEditorControlsAreReachableWithConsistentNativePopupsAndRightAlignment() throws {
        let workspace = makeWorkspace(theme: .amber)

        // General tab: Appearance + Color Theme popups, plus Shortcut controls.
        let (generalWindow, generalRoot) = hostSettings(workspace: workspace, initialTab: .general)
        defer { generalWindow.close() }

        let generalPopups = findAll(NSPopUpButton.self, in: generalRoot)
        XCTAssertEqual(generalPopups.count, 2, "Expected Appearance and Color Theme popup pickers on General")
        XCTAssertEqual(generalPopups.map(\.title), ["Light", "Amber"])
        try assertConsistentRightAlignedPopups(generalPopups)

        // Editor tab: Font, Number Format, Default Currency popups + Font Size and Maximum Decimal Places steppers.
        let (editorWindow, editorRoot) = hostSettings(workspace: workspace, initialTab: .editor)
        defer { editorWindow.close() }

        let editorPopups = findAll(NSPopUpButton.self, in: editorRoot)
        XCTAssertEqual(editorPopups.count, 3, "Expected Font, Number Format, and Default Currency popup pickers on Editor")
        XCTAssertEqual(editorPopups.map(\.title), ["Monospaced", "System", "USD"])
        let referenceMaxX = try assertConsistentRightAlignedPopups(editorPopups)

        let steppers = findAll(NSStepper.self, in: editorRoot)
        XCTAssertEqual(steppers.count, 2, "Expected Font Size and Maximum Decimal Places steppers on Editor")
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

    func testSettingsWindowResizesToFitAllFourTabsWithNoScrollingOrWastedSpace() async throws {
        let workspace = makeWorkspace(theme: .amber)
        let (window, rootView) = hostSettings(workspace: workspace, initialTab: .general)
        defer { window.close() }

        let segmented = try XCTUnwrap(findFirst(NSSegmentedControl.self, in: rootView))
        XCTAssertTrue(findAll(NSScrollView.self, in: rootView).isEmpty, "Settings should not scroll")

        let generalHeight = rootView.fittingSize.height
        XCTAssertEqual(rootView.fittingSize.width, 480, accuracy: 2)
        XCTAssertGreaterThan(generalHeight, 170)
        XCTAssertLessThan(generalHeight, 290, "General tab (Appearance, Color Theme, Shortcut) should be compact")
        XCTAssertEqual(window.contentLayoutRect.height, generalHeight, accuracy: 4)

        // Switch to Editor (taller than General).
        selectSegment(1, on: segmented, window: window, rootView: rootView)
        XCTAssertEqual(window.title, "Settings")
        XCTAssertTrue(findAll(NSScrollView.self, in: rootView).isEmpty)
        let editorHeight = rootView.fittingSize.height
        XCTAssertEqual(rootView.fittingSize.width, 480, accuracy: 2)
        XCTAssertGreaterThan(editorHeight, generalHeight, "Editor tab (Editor + Results) should grow to fit its two groups")
        XCTAssertLessThan(editorHeight, 380)
        XCTAssertEqual(window.contentLayoutRect.height, editorHeight, accuracy: 4, "Window should resize to fit Editor tab")

        // Switch back to General and confirm window shrinks cleanly without empty space below.
        selectSegment(0, on: segmented, window: window, rootView: rootView)
        XCTAssertEqual(rootView.fittingSize.height, generalHeight, accuracy: 2)
        XCTAssertEqual(window.contentLayoutRect.height, generalHeight, accuracy: 4, "Window must shrink back to fit shorter General tab")

        // Switch to Backups and verify long folder + error states expand cleanly.
        selectSegment(2, on: segmented, window: window, rootView: rootView)
        XCTAssertEqual(window.title, "Settings")
        XCTAssertTrue(findAll(NSPopUpButton.self, in: rootView).isEmpty)
        XCTAssertFalse(findAll(NSSwitch.self, in: rootView).isEmpty, "Backups pane should display the automatic backups switch")
        let backupsDefaultHeight = rootView.fittingSize.height
        XCTAssertGreaterThan(backupsDefaultHeight, 180)
        XCTAssertLessThan(backupsDefaultHeight, 360)
        XCTAssertEqual(window.contentLayoutRect.height, backupsDefaultHeight, accuracy: 4)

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
        rootView.layoutSubtreeIfNeeded()

        let backupsErrorHeight = rootView.fittingSize.height
        XCTAssertEqual(rootView.fittingSize.width, 480, accuracy: 2, "Long folder/error text must not widen the Settings window")
        XCTAssertGreaterThan(backupsErrorHeight, backupsDefaultHeight, "Error/path rows should expand cleanly rather than clip")
        XCTAssertLessThan(backupsErrorHeight, 460)

        // Switch to Updates.
        selectSegment(3, on: segmented, window: window, rootView: rootView)
        XCTAssertEqual(window.title, "Settings")
        XCTAssertTrue(findAll(NSScrollView.self, in: rootView).isEmpty)
        let updatesHeight = rootView.fittingSize.height
        XCTAssertEqual(rootView.fittingSize.width, 480, accuracy: 2)
        XCTAssertGreaterThan(updatesHeight, 180)
        XCTAssertLessThan(updatesHeight, 360)
        XCTAssertEqual(window.contentLayoutRect.height, updatesHeight, accuracy: 4)
    }

    func testUpdatesTabDefaultsOnShowsStatesAndUpdateEntryPointsLandOnUpdatesTab() async throws {
        let release = AppUpdateRelease(
            version: try XCTUnwrap(AppVersion("1.4.0")),
            tagName: "v1.4.0",
            releasePageURL: URL(string: "https://github.com/minhtu2501/tally/releases/tag/v1.4.0")!,
            dmgURL: URL(string: "https://github.com/minhtu2501/tally/releases/download/v1.4.0/Tally-1.4.0.dmg")!,
            checksumURL: URL(string: "https://github.com/minhtu2501/tally/releases/download/v1.4.0/Tally-1.4.0.dmg.sha256")!,
            dmgFileName: "Tally-1.4.0.dmg",
            checksumFileName: "Tally-1.4.0.dmg.sha256"
        )
        let env = UpdateInstallEnvironment(
            runningAppURL: { URL(fileURLWithPath: "/tmp/FakeTally.app") },
            currentVersion: { AppVersion("1.3.0")! },
            expectedBundleIdentifier: AppUpdateConfiguration.expectedBundleIdentifier,
            expectedAppName: AppUpdateConfiguration.expectedAppName,
            temporaryRoot: { FileManager.default.temporaryDirectory },
            checkEligibility: { _ in .eligible },
            moveItem: { _, _ in },
            runCommand: { _, _ in CommandResult(status: 0, stdout: "", stderr: "") },
            relaunch: { _, _ in },
            currentPID: { 1 }
        )
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false) { prefs, prepare in
            AppUpdateController(
                preferences: prefs,
                currentVersion: AppVersion("1.3.0"),
                releaseSource: StaticReleaseSource(result: .success(release)),
                installer: AppUpdateInstaller(environment: env),
                prepareForRelaunch: prepare,
                terminate: {},
                openURL: { _ in }
            )
        }
        let controller = workspace.updates
        XCTAssertTrue(workspace.preferences.automaticallyCheckForUpdates, "Automatic update checks should be enabled by default")
        workspace.preferences.colorTheme = .standard
        workspace.preferences.appearance = .light

        // Opening via update entry point lands on the Updates tab.
        workspace.showUpdates()
        XCTAssertEqual(workspace.requestedSettingsTab, .updates)

        let (window, rootView) = hostSettings(workspace: workspace, initialTab: .general)
        defer { window.close() }

        let segmented = try XCTUnwrap(findFirst(NSSegmentedControl.self, in: rootView))
        XCTAssertEqual(segmented.selectedSegment, 3, "showUpdates() should land on the Updates tab")

        let switches = findAll(NSSwitch.self, in: rootView)
        XCTAssertEqual(switches.count, 1, "Updates pane should show the automatic updates switch")
        let updateSwitch = try XCTUnwrap(switches.first)
        XCTAssertEqual(updateSwitch.state, .on, "Automatic updates switch should default to on")

        let initialHeight = rootView.fittingSize.height
        XCTAssertEqual(rootView.fittingSize.width, 480, accuracy: 2)

        await controller.checkManually()
        pumpRunLoop()
        rootView.layoutSubtreeIfNeeded()
        window.layoutIfNeeded()
        pumpRunLoop()

        XCTAssertEqual(controller.state, .available(release, eligibility: .eligible, wasSkipped: false))
        XCTAssertNotNil(controller.lastCheckDate, "Manual check should record the last check timestamp")
        XCTAssertEqual(rootView.fittingSize.width, 480, accuracy: 2, "Update available card must not widen Settings")
        XCTAssertGreaterThan(rootView.fittingSize.height, initialHeight, "Update available card should expand cleanly")
        XCTAssertLessThan(rootView.fittingSize.height, 400, "Updates tab should stay compact")

        // Toggling the real NSSwitch disables automatic checks in preferences.
        updateSwitch.state = .off
        updateSwitch.sendAction(updateSwitch.action, to: updateSwitch.target)
        pumpRunLoop()
        XCTAssertFalse(workspace.updates.automaticallyChecks)
        XCTAssertFalse(workspace.preferences.automaticallyCheckForUpdates)
    }

    // MARK: - Helpers

    @discardableResult
    private func assertConsistentRightAlignedPopups(_ popups: [NSPopUpButton]) throws -> CGFloat {
        let firstBezel = try XCTUnwrap(popups.first?.bezelStyle)
        let firstBordered = try XCTUnwrap(popups.first?.isBordered)
        let firstSize = try XCTUnwrap(popups.first?.controlSize)
        let maxXs = popups.map { $0.convert($0.bounds, to: nil).maxX }
        let referenceMaxX = try XCTUnwrap(maxXs.first)

        for popup in popups {
            XCTAssertEqual(popup.bezelStyle, firstBezel, "All popup controls should share one bezel style")
            XCTAssertEqual(popup.isBordered, firstBordered, "All popup controls should share bordered state")
            XCTAssertEqual(popup.controlSize, firstSize, "All popup controls should share control size")
            let frame = popup.convert(popup.bounds, to: nil)
            XCTAssertEqual(frame.maxX, referenceMaxX, accuracy: 2.5, "Popup '\(popup.title)' should align on the right edge")
        }
        return referenceMaxX
    }

    private func selectSegment(_ segment: Int, on segmented: NSSegmentedControl, window: NSWindow, rootView: NSView) {
        segmented.selectedSegment = segment
        segmented.sendAction(segmented.action, to: segmented.target)
        pumpRunLoop()
        rootView.layoutSubtreeIfNeeded()
        window.layoutIfNeeded()
        pumpRunLoop()
        rootView.layoutSubtreeIfNeeded()
    }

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
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 400),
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
