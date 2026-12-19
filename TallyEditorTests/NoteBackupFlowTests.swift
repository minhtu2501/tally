import AppKit
import SwiftUI
import XCTest

/// Smoke-tests the real Settings and Restore views, `BackupRestoreModel` state transitions,
/// unreadable-library protection, and `TallyWorkspace` integration using disposable directories.
@MainActor
final class NoteBackupFlowTests: XCTestCase {
    private var root: URL!
    private var backupFolder: URL!
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "NoteBackupFlowTests-\(UUID().uuidString)")
        backupFolder = root.appending(path: "Backups", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: backupFolder, withIntermediateDirectories: true)
        suite = "NoteBackupFlowTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    func testSettingsViewRendersAcrossBackupStatesAndThemes() async throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(note, to: "Synthetic Trip")
        workspace.library.edit(note, text: "hotel = 120 USD\n2 x hotel")

        // General tab and Backups tab in default opt-out state.
        let generalHost = NSHostingView(rootView: TallySettings(workspace: workspace, initialTab: .general))
        generalHost.layoutSubtreeIfNeeded()
        XCTAssertEqual(generalHost.fittingSize.width, 480, accuracy: 2)
        XCTAssertGreaterThan(generalHost.fittingSize.height, 300)
        XCTAssertLessThan(generalHost.fittingSize.height, 680, "General settings tab should stay compact")

        let defaultHost = NSHostingView(rootView: TallySettings(workspace: workspace, initialTab: .backups))
        defaultHost.layoutSubtreeIfNeeded()
        XCTAssertEqual(defaultHost.fittingSize.width, 480, accuracy: 2)
        XCTAssertGreaterThan(defaultHost.fittingSize.height, 180)
        XCTAssertLessThan(defaultHost.fittingSize.height, 680, "Backups settings tab should stay compact")

        // Configured and succeeded state across themes.
        try workspace.backups.chooseFolder(backupFolder)
        workspace.backups.setEnabled(true)
        let backedUp = await workspace.backups.backupNow()
        XCTAssertTrue(backedUp)

        for theme in ColorTheme.allCases {
            workspace.preferences.colorTheme = theme
            let themedHost = NSHostingView(rootView: TallySettings(workspace: workspace, initialTab: .backups))
            themedHost.layoutSubtreeIfNeeded()
            XCTAssertGreaterThan(themedHost.fittingSize.height, 180)
            XCTAssertLessThan(themedHost.fittingSize.height, 680)
        }

        // Failure state keeps layout bounded and shows status.
        try FileManager.default.removeItem(at: backupFolder)
        let failed = await workspace.backups.backupNow()
        XCTAssertFalse(failed)
        let errorHost = NSHostingView(rootView: TallySettings(workspace: workspace, initialTab: .backups))
        errorHost.layoutSubtreeIfNeeded()
        XCTAssertLessThan(errorHost.fittingSize.height, 680)
    }

    func testRestoreFlowModelAndSheetHandleAllStatesSafely() async throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        let original = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(original, to: "Synthetic Budget")
        workspace.library.edit(original, text: "rent = 1200\nfood = 300\ntotal")

        // 1. No folder selected.
        let model = BackupRestoreModel(backups: workspace.backups)
        await model.loadFolderSnapshots()
        XCTAssertEqual(model.folderState, .noFolder)
        XCTAssertNil(model.restoreSelected())

        // 2. Empty folder selected.
        try workspace.backups.chooseFolder(backupFolder)
        await model.loadFolderSnapshots()
        XCTAssertEqual(model.folderState, .loaded([]))

        // 3. Create a backup, then modify the live note.
        let ok = await workspace.backups.backupNow()
        XCTAssertTrue(ok)
        workspace.library.edit(original, text: "rent = 1400\nupdated live note")

        await model.loadFolderSnapshots()
        guard case .loaded(let entries) = model.folderState else {
            return XCTFail("Expected loaded snapshots, got \(model.folderState)")
        }
        XCTAssertEqual(entries.count, 1)

        // Wait for auto-inspection of the newest snapshot to finish.
        await waitUntilReady(model)
        let validated = try XCTUnwrap(model.validatedSnapshot)
        XCTAssertEqual(validated.notes.count, 1)
        XCTAssertEqual(validated.notes[0].text, "rent = 1200\nfood = 300\ntotal")

        // Render the real restore sheet view in the populated/ready state.
        let sheetHost = NSHostingView(rootView: BackupRestoreSheet(workspace: workspace))
        sheetHost.layoutSubtreeIfNeeded()
        XCTAssertEqual(sheetHost.fittingSize.width, 470, accuracy: 2)
        XCTAssertGreaterThan(sheetHost.fittingSize.height, 180)

        // 4. Selecting a corrupt snapshot blocks restore and leaves notes untouched.
        let corruptURL = root.appending(path: "corrupt.json")
        try Data("not json".utf8).write(to: corruptURL)
        model.selectSnapshot(at: corruptURL)
        await waitUntilInvalid(model)
        XCTAssertNil(model.restoreSelected())
        XCTAssertEqual(workspace.library.notes.count, 1)

        // 5. Re-select valid snapshot and restore copies.
        model.selectSnapshot(at: entries[0].url)
        await waitUntilReady(model)
        let restored = try XCTUnwrap(model.restoreSelected())
        XCTAssertEqual(restored.count, 1)
        XCTAssertEqual(restored[0].title, "Synthetic Budget (Restored)")
        XCTAssertEqual(restored[0].text, "rent = 1200\nfood = 300\ntotal")
        XCTAssertEqual(original.text, "rent = 1400\nupdated live note")

        // 6. Unavailable folder surfaces error state in restore model.
        try FileManager.default.removeItem(at: backupFolder)
        await model.loadFolderSnapshots()
        if case .unavailable = model.folderState {
            // Expected.
        } else {
            XCTFail("Expected unavailable state, got \(model.folderState)")
        }
    }

    func testClearFolderDisablesBackupsAndUnreadableLibraryRefusesToOverwriteBackups() async throws {
        // Place a regular file where Notes directory would be so NoteLibrary fails to read its folder.
        let blockingFile = root.appending(path: "Notes")
        try Data("not a directory".utf8).write(to: blockingFile)

        let unreadableLibrary = NoteLibrary(root: root, defaults: defaults) { url in
            try FileManager.default.removeItem(at: url)
        }
        XCTAssertNotNil(unreadableLibrary.folderError)
        XCTAssertTrue(unreadableLibrary.notes.isEmpty)

        // Seed an existing known-good snapshot in the backup folder.
        let goodRecord = NoteBackupRecord(version: 1, id: UUID(), created: .now, title: "Saved", text: "1 + 1")
        let seeded = try NoteBackupStore().writeSnapshot(
            notes: [goodRecord], createdAt: .now, appVersion: "1.2.1", to: backupFolder
        )

        let preferences = TallyPreferences(defaults: defaults)
        let controller = NoteBackupController(library: unreadableLibrary, preferences: preferences)
        try controller.chooseFolder(backupFolder)
        controller.setEnabled(true)

        let succeeded = await controller.backupNow()
        XCTAssertFalse(succeeded)
        XCTAssertNotNil(controller.lastFailureMessage)
        XCTAssertTrue(FileManager.default.fileExists(atPath: seeded.url.path), "Existing good backup must be preserved")

        controller.clearFolder()
        XCTAssertFalse(controller.isEnabled)
        XCTAssertFalse(controller.hasFolder)
        XCTAssertNil(controller.folderPath)
    }

    private func waitUntilReady(_ model: BackupRestoreModel, file: StaticString = #filePath, line: UInt = #line) async {
        let deadline = Date.now.addingTimeInterval(5)
        while Date.now < deadline {
            if model.validatedSnapshot != nil { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Timed out waiting for snapshot validation", file: file, line: line)
    }

    private func waitUntilInvalid(_ model: BackupRestoreModel, file: StaticString = #filePath, line: UInt = #line) async {
        let deadline = Date.now.addingTimeInterval(5)
        while Date.now < deadline {
            if case .invalid = model.selection { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Timed out waiting for invalid snapshot state", file: file, line: line)
    }
}
