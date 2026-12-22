import AppKit
import SwiftUI
import Vision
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

    func testSettingsUsesStableTitleAndCompactFiveTabTextSegmentedControlWithoutToolbar() throws {
        let workspace = makeWorkspace(theme: .amber)

        let (generalWindow, generalRoot) = hostSettings(workspace: workspace, initialTab: .general)
        defer { generalWindow.close() }

        XCTAssertEqual(generalWindow.title, "Settings", "Settings window title should stay stable as 'Settings'")
        XCTAssertTrue(generalWindow.toolbar == nil || generalWindow.toolbar?.items.isEmpty == true, "Settings should not install an icon preference toolbar")

        let segmented = try XCTUnwrap(findFirst(NSSegmentedControl.self, in: generalRoot), "Settings should use a native segmented control")
        XCTAssertEqual(segmented.segmentCount, 5)
        let expectedTitles = ["General", "Editor", "Transfers", "Backups", "Updates"]
        for (index, title) in expectedTitles.enumerated() {
            XCTAssertEqual(segmented.label(forSegment: index), title)
            XCTAssertNil(segmented.image(forSegment: index), "Segmented control should be text-only")
        }
        XCTAssertNil(segmented.selectedSegmentBezelColor, "Segmented control should keep native track styling on custom themes")
        XCTAssertEqual(segmented.selectedSegment, 0)

        let segmentedFrame = segmented.convert(segmented.bounds, to: nil)
        XCTAssertEqual(segmentedFrame.midX, generalWindow.contentLayoutRect.midX, accuracy: 8, "Segmented control should be centered")
        XCTAssertLessThan(segmentedFrame.width, 420, "Segmented control should stay compact, not full-width")

        for (index, tab) in TallySettings.Tab.allCases.enumerated() {
            let (tabWindow, tabRoot) = hostSettings(workspace: workspace, initialTab: tab)
            defer { tabWindow.close() }
            XCTAssertEqual(tabWindow.title, "Settings", "Settings window title should remain 'Settings' on \(tab.title)")
            let tabSegmented = try XCTUnwrap(findFirst(NSSegmentedControl.self, in: tabRoot))
            XCTAssertEqual(tabSegmented.selectedSegment, index)
        }
    }

    func testSettingsGroupHeadingsMatchFiveTabStructure() throws {
        let generalHeadings = TallySettings.groupHeadings(for: .general)
        XCTAssertNil(generalHeadings.first ?? "unexpected", "First General group should omit a repetitive 'General' heading")
        XCTAssertFalse(generalHeadings.compactMap { $0 }.contains("General"))
        XCTAssertEqual(generalHeadings.compactMap { $0 }, ["Shortcut"])

        let editorHeadings = TallySettings.groupHeadings(for: .editor)
        XCTAssertEqual(editorHeadings.compactMap { $0 }, ["Editor", "Results"])

        XCTAssertEqual(TallySettings.groupHeadings(for: .transfers), ["Your Bank Account", "Note Images"])

        let backupsHeadings = TallySettings.groupHeadings(for: .backups)
        XCTAssertFalse(backupsHeadings.compactMap { $0 }.contains("Backups"))
        XCTAssertEqual(backupsHeadings.compactMap { $0 }, ["Automatic Backups", "Snapshots & Recovery"])

        let updatesHeadings = TallySettings.groupHeadings(for: .updates)
        XCTAssertFalse(updatesHeadings.compactMap { $0 }.contains("Updates"))
        XCTAssertEqual(updatesHeadings.compactMap { $0 }, ["Automatic Checks", "Software Update"])

        // SwiftUI draws Text itself, so the words on the pane are read from what is drawn, not from NSTextFields.
        let workspace = makeWorkspace(theme: .amber)
        for appearance in Self.appearances {
            let (generalWindow, generalRoot) = hostSettings(workspace: workspace, initialTab: .general, appearance: appearance)
            defer { generalWindow.close() }
            let generalText = try PaneCapture(of: generalRoot).lines.map(\.string)
            XCTAssertTrue(generalText.contains("Shortcut"), "\(appearance.rawValue): the General pane should show its Shortcut heading: \(generalText)")
            XCTAssertFalse(generalText.contains("General"), "\(appearance.rawValue)")

            let (backupsWindow, backupsRoot) = hostSettings(workspace: workspace, initialTab: .backups, appearance: appearance)
            defer { backupsWindow.close() }
            let backupsText = try PaneCapture(of: backupsRoot).lines.map(\.string)
            XCTAssertTrue(backupsText.contains("Automatic Backups"), "\(appearance.rawValue): the Backups pane should show its headings: \(backupsText)")
            XCTAssertFalse(backupsText.contains("Backups"), "\(appearance.rawValue)")
        }
    }

    func testGeneralAndEditorControlsAreReachableWithConsistentNativePopupsAndRightAlignment() throws {
        let workspace = makeWorkspace(theme: .amber)
        for appearance in Self.appearances {
            try checkGeneralAndEditorControls(workspace: workspace, appearance: appearance)
        }
    }

    private func checkGeneralAndEditorControls(workspace: TallyWorkspace, appearance: NSAppearance.Name) throws {
        let mode = appearance.rawValue

        // General tab: Appearance + Color Theme popups, plus Shortcut controls.
        let (generalWindow, generalRoot) = hostSettings(workspace: workspace, initialTab: .general, appearance: appearance)
        defer { generalWindow.close() }

        // Editor tab: Font, Number Format, Default Currency popups + Font Size and Maximum Decimal Places steppers.
        let (editorWindow, editorRoot) = hostSettings(workspace: workspace, initialTab: .editor, appearance: appearance)
        defer { editorWindow.close() }
        let steppers = findAll(NSStepper.self, in: editorRoot)
        XCTAssertEqual(steppers.count, 2, "\(mode): expected Font Size and Maximum Decimal Places steppers on Editor")

        let referenceMaxX: CGFloat
        let generalPopups = findAll(NSPopUpButton.self, in: generalRoot)
        if !generalPopups.isEmpty || !Self.drawsMenuPickersItself {
            // Up to macOS 26 SwiftUI hosts each menu picker in an NSPopUpButton.
            XCTAssertEqual(generalPopups.count, 2, "\(mode): expected Appearance and Color Theme popup pickers on General")
            XCTAssertEqual(generalPopups.map(\.title), ["Light", "Amber"], mode)
            try assertConsistentRightAlignedPopups(generalPopups)

            let editorPopups = findAll(NSPopUpButton.self, in: editorRoot)
            XCTAssertEqual(editorPopups.count, 3, "\(mode): expected Font, Number Format, and Default Currency popup pickers on Editor")
            XCTAssertEqual(editorPopups.map(\.title), ["Monospaced", "System", "USD"], mode)
            referenceMaxX = try assertConsistentRightAlignedPopups(editorPopups)
        } else {
            // macOS 27 draws menu pickers and buttons itself; AppKit keeps only the view that draws each one's
            // keyboard focus ring. So check what the user sees: each control, the row label beside it, what it shows.
            //
            // What this path can't check: that a control is a picker rather than a button that looks like one, and
            // that it is enabled. SwiftUI builds the accessibility nodes that say so only for an outside assistive
            // client (in this process `accessibilityChildren()` of the hosting view lists AppKit-backed controls
            // only, even after AXEnhancedUserInterface), and clicking a drawn picker opens a modal glass menu
            // window rather than an NSMenu, which needs the window on screen and can't be dismissed reliably.
            let general = try drawnControls(in: generalRoot, leadingIconRows: ["Color Theme": ColorTheme.amber.swatch.size.width])
            XCTAssertEqual(general.map(\.rowLabel), ["Appearance", "Color Theme", "Show or Hide Full Window"],
                           "\(mode): expected Appearance and Color Theme popup pickers on General, then the Shortcut button")
            XCTAssertEqual(general.map(\.title), ["Light", "Amber", "Record…"], mode)
            try assertConsistentRightAligned(Array(general.prefix(2)), mode)

            let editor = try drawnControls(in: editorRoot)
            XCTAssertEqual(editor.map(\.rowLabel), ["Font", "Number Format", "Default Currency"],
                           "\(mode): expected Font, Number Format, and Default Currency popup pickers on Editor")
            XCTAssertEqual(editor.map(\.title), ["Monospaced", "System", "USD"], mode)
            referenceMaxX = try assertConsistentRightAligned(editor, mode)
        }

        for stepper in steppers {
            let frame = stepper.convert(stepper.bounds, to: nil)
            XCTAssertEqual(frame.maxX, referenceMaxX, accuracy: 3.0, "\(mode): steppers should align neatly with popup controls on the right")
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

    func testSettingsWindowResizesToFitAllTabsWithNoScrollingOrWastedSpace() async throws {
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
        selectSegment(3, on: segmented, window: window, rootView: rootView)
        XCTAssertEqual(window.title, "Settings")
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
        selectSegment(4, on: segmented, window: window, rootView: rootView)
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
        XCTAssertEqual(segmented.selectedSegment, 4, "showUpdates() should land on the Updates tab")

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

    /// From macOS 27 SwiftUI draws a menu picker itself instead of hosting an NSPopUpButton.
    private static var drawsMenuPickersItself: Bool {
        ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0))
    }

    /// Settings checks that read the drawn pane run in both, because Vision reads some of it differently in each.
    private static let appearances: [NSAppearance.Name] = [.aqua, .darkAqua]

    /// A control SwiftUI draws itself, as the user sees it: where it is, what it shows, and the label at the start of its row.
    private struct DrawnControl {
        var frame: CGRect
        var title: String
        var rowLabel: String
    }

    /// The keyboard-focusable controls SwiftUI draws itself in `root`, top to bottom. Each one leaves SwiftUI's
    /// `_FocusRingView` in the AppKit tree, sized to the control; its title and row label are read from the drawn pane.
    /// If SwiftUI stops leaving that view, this finds nothing and the caller's expectations fail rather than pass.
    ///
    /// `leadingIconRows` names rows whose control starts with an image of the given width, such as the Color Theme
    /// swatch, which Vision reads as a letter in Light. That control's title is read from just the part between the
    /// image and the control's trailing chevron.
    private func drawnControls(in root: NSView, leadingIconRows: [String: CGFloat] = [:]) throws -> [DrawnControl] {
        func focusRings(in view: NSView) -> [CGRect] {
            if view is NSControl { return [] }
            if NSStringFromClass(type(of: view)).hasSuffix("_FocusRingView") { return [view.convert(view.bounds, to: nil)] }
            return view.subviews.flatMap(focusRings)
        }
        let pane = try PaneCapture(of: root)
        return try focusRings(in: root).sorted { $0.maxY > $1.maxY }.map { frame in
            let rowStart = pane.lines.filter { $0.frame.maxX < frame.minX && $0.frame.midY >= frame.minY && $0.frame.midY <= frame.maxY }
                .min { $0.frame.minX < $1.frame.minX }
            let rowLabel = rowStart?.string ?? ""
            var inside = pane.lines.filter { frame.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
            if let iconWidth = leadingIconRows[rowLabel] {
                let runs = pane.inkRuns(in: frame)
                XCTAssertGreaterThanOrEqual(runs.count, 3, "\(rowLabel): expected an image, a title and a chevron, found \(runs)")
                guard runs.count >= 3 else { return DrawnControl(frame: frame, title: "", rowLabel: rowLabel) }
                XCTAssertEqual(runs[0].width, iconWidth, accuracy: 3, "\(rowLabel): the control should start with its \(iconWidth) pt image")
                let titleArea = CGRect(x: runs[1].minX - 2, y: frame.minY, width: runs[runs.count - 2].maxX + 2 - (runs[1].minX - 2), height: frame.height)
                inside = try pane.lines(in: titleArea)
            }
            return DrawnControl(frame: frame, title: inside.map(\.string).joined(separator: " "), rowLabel: rowLabel)
        }
    }

    @discardableResult
    private func assertConsistentRightAligned(_ controls: [DrawnControl], _ mode: String) throws -> CGFloat {
        let reference = try XCTUnwrap(controls.first)
        for control in controls {
            XCTAssertEqual(control.frame.height, reference.frame.height, accuracy: 0.5, "\(mode): '\(control.title)' should share one control size")
            XCTAssertEqual(control.frame.maxX, reference.frame.maxX, accuracy: 2.5, "\(mode): '\(control.title)' should align on the right edge")
        }
        return reference.frame.maxX
    }

    /// The Settings pane under the section picker as drawn, and the lines of text Vision reads in it.
    /// Frames are in window coordinates.
    private struct PaneCapture {
        let root: NSView
        let bitmap: NSBitmapImageRep
        let lines: [(string: String, frame: CGRect)]

        init(of root: NSView) throws {
            self.root = root
            let sectionPicker = try XCTUnwrap(Self.findSegmented(in: root))
            let paneTop = sectionPicker.convert(sectionPicker.bounds, to: nil).minY
            bitmap = try XCTUnwrap(root.bitmapImageRepForCachingDisplay(in: root.bounds))
            root.cacheDisplay(in: root.bounds, to: bitmap)
            lines = try Self.recognize(in: try XCTUnwrap(bitmap.cgImage), covering: root.bounds, of: root)
                .filter { $0.frame.maxY < paneTop }
        }

        /// The lines read in just `rect`, so nothing drawn beside it joins them.
        func lines(in rect: CGRect) throws -> [(string: String, frame: CGRect)] {
            let area = root.convert(rect, from: nil)
            let crop = try XCTUnwrap(bitmap.cgImage?.cropping(to: pixelRect(area)))
            return try Self.recognize(in: crop, covering: area, of: root)
        }

        /// The stretches, left to right, of columns inside the control at `rect` (window coordinates) where something
        /// differs from the control's own fill, split at gaps of at least 3 pt. Frames are in window coordinates.
        func inkRuns(in rect: CGRect) -> [CGRect] {
            let area = root.convert(rect, from: nil)
            let pixels = pixelRect(area)
            let scale = CGFloat(bitmap.pixelsWide) / root.bounds.width
            let inset = Int(4 * scale), gap = Int(3 * scale)
            let rows = Int(pixels.minY + pixels.height * 0.25)..<Int(pixels.minY + pixels.height * 0.75)
            guard let fill = bitmap.colorAt(x: Int(pixels.minX) + inset, y: Int(pixels.midY))?.usingColorSpace(.sRGB) else { return [] }
            func isInk(_ x: Int) -> Bool {
                rows.contains { y in
                    guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
                    return max(abs(c.redComponent - fill.redComponent), abs(c.greenComponent - fill.greenComponent),
                               abs(c.blueComponent - fill.blueComponent)) > 0.2
                }
            }
            var runs: [ClosedRange<Int>] = []
            for x in Int(pixels.minX) + inset..<Int(pixels.maxX) - inset where isInk(x) {
                if let last = runs.last, x - last.upperBound <= gap { runs[runs.count - 1] = last.lowerBound...x } else { runs.append(x...x) }
            }
            return runs.map { run in
                root.convert(CGRect(x: CGFloat(run.lowerBound) / scale, y: area.minY,
                                    width: CGFloat(run.upperBound - run.lowerBound + 1) / scale, height: area.height), to: nil)
            }
        }

        /// `area` (root coordinates) in the bitmap's pixels, whose origin is the top left.
        private func pixelRect(_ area: CGRect) -> CGRect {
            let scale = CGFloat(bitmap.pixelsWide) / root.bounds.width
            let top = root.isFlipped ? area.minY : root.bounds.height - area.maxY
            return CGRect(x: area.minX * scale, y: top * scale, width: area.width * scale, height: area.height * scale).integral
        }

        private static func recognize(in image: CGImage, covering area: CGRect, of root: NSView) throws -> [(string: String, frame: CGRect)] {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            try VNImageRequestHandler(cgImage: image).perform([request])
            return (request.results ?? []).compactMap { line in
                guard let string = line.topCandidates(1).first?.string else { return nil }
                let box = line.boundingBox  // normalized to `area`, origin at the bottom left
                var frame = CGRect(x: area.minX + box.minX * area.width, y: 0, width: box.width * area.width, height: box.height * area.height)
                frame.origin.y = root.isFlipped ? area.maxY - box.maxY * area.height : area.minY + box.minY * area.height
                return (string.replacingOccurrences(of: "...", with: "…"), root.convert(frame, to: nil))
            }
        }

        private static func findSegmented(in view: NSView) -> NSSegmentedControl? {
            (view as? NSSegmentedControl) ?? view.subviews.lazy.compactMap(findSegmented).first
        }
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

    /// The window takes `appearance` itself, so the result doesn't depend on this Mac's Light or Dark mode.
    private func hostSettings(
        workspace: TallyWorkspace, initialTab: TallySettings.Tab, appearance: NSAppearance.Name = .aqua
    ) -> (NSWindow, NSView) {
        let controller = NSHostingController(rootView: TallySettings(workspace: workspace, initialTab: initialTab))
        controller.sceneBridgingOptions = [.toolbars, .title]
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 400),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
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
