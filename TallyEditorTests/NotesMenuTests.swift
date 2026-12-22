import AppKit
import SwiftUI
import XCTest

/// The notes dropdown that replaced the main window's sidebar.
/// Every library here lives in a temporary folder with its own defaults suite.
@MainActor
final class NotesMenuTests: XCTestCase {
    private var root: URL!
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "NotesMenuTests-\(UUID().uuidString)")
        suite = "NotesMenuTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    func testListsMostRecentFirstAndChecksTheCurrentNote() {
        let now = Date.now
        let (a, b, c) = (UUID(), UUID(), UUID())
        let model = NotesMenuModel(notes: [
            (a, "Budget", now.addingTimeInterval(-300)),
            (b, "Trip", now),
            (c, "Groceries", now.addingTimeInterval(-60)),
        ], selectedID: a)

        XCTAssertEqual(model.entries.map(\.title), ["Trip", "Groceries", "Budget"])
        XCTAssertEqual(model.entries.filter(\.isCurrent).map(\.id), [a])
        XCTAssertFalse(model.showsSearch)
    }

    func testSearchAppearsForManyNotesAndFiltersTitles() {
        let few = (0..<NotesMenuModel.searchThreshold - 1).map { (UUID(), "Note \($0)", Date.now) }
        XCTAssertFalse(NotesMenuModel(notes: few, selectedID: nil).showsSearch)

        let many = few + [(UUID(), "Chi tiêu tháng 3", Date.now)]
        XCTAssertTrue(NotesMenuModel(notes: many, selectedID: nil).showsSearch)
        XCTAssertEqual(NotesMenuModel(notes: many, selectedID: nil, query: " THÁNG ").entries.map(\.title), ["Chi tiêu tháng 3"])
        XCTAssertTrue(NotesMenuModel(notes: many, selectedID: nil, query: "zzz").entries.isEmpty)
    }

    func testSwitchingAndCreatingNotesUpdateTheMenu() throws {
        let library = NoteLibrary(root: root, defaults: defaults)
        let first = try XCTUnwrap(library.selected)
        let second = library.create()
        XCTAssertEqual(NotesMenuModel(library: library).entries.first { $0.isCurrent }?.id, second.id)

        library.edit(first, text: "2 + 3")
        library.select(first.id)
        let afterEdit = NotesMenuModel(library: library)
        XCTAssertEqual(afterEdit.entries.map(\.id), [first.id, second.id], "The edited note moves to the top")
        XCTAssertEqual(afterEdit.entries.first { $0.isCurrent }?.id, first.id)

        let third = library.create()
        let afterCreate = NotesMenuModel(library: library)
        XCTAssertEqual(afterCreate.entries.first?.id, third.id, "A new note is the most recent")
        XCTAssertEqual(afterCreate.entries.filter(\.isCurrent).map(\.id), [third.id])
        XCTAssertEqual(afterCreate.entries.map(\.title).sorted(), ["Untitled", "Untitled 2", "Untitled 3"])
    }

    func testRestoredNotesKeepTheirRecentOrder() throws {
        let library = NoteLibrary(root: root, defaults: defaults)
        let older = try XCTUnwrap(library.selected)
        let newer = library.create()
        let folder = root.appending(path: "Notes")
        try FileManager.default.setAttributes(
            [.modificationDate: Date.now.addingTimeInterval(-3600)], ofItemAtPath: folder.appending(path: "\(newer.id).json").path
        )
        try FileManager.default.setAttributes(
            [.modificationDate: Date.now.addingTimeInterval(-60)], ofItemAtPath: folder.appending(path: "\(older.id).json").path
        )

        let restored = NoteLibrary(root: root, defaults: defaults)
        XCTAssertEqual(NotesMenuModel(library: restored).entries.map(\.id), [older.id, newer.id])
    }

    func testToolbarButtonTruncatesLongTitles() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        workspace.library.rename(try XCTUnwrap(workspace.library.selected), to: String(repeating: "Very long notepad title ", count: 10))
        let host = NSHostingView(rootView: NotesMenuButton(workspace: workspace) { _ in })
        XCTAssertGreaterThan(host.fittingSize.width, 60)
        XCTAssertLessThan(host.fittingSize.width, 300, "The title is capped so the toolbar keeps room for the editor")
    }

    func testMainWindowUsesTheNotesDropdownInsteadOfASidebar() throws {
        let source = try String(
            contentsOf: URL(filePath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().appending(path: "Tally/App/TallyWindow.swift"),
            encoding: .utf8
        )
        XCTAssertFalse(source.contains("NavigationSplitView"))
        XCTAssertFalse(source.contains(".listStyle(.sidebar)"))
        XCTAssertTrue(source.contains("NotesMenuButton("))
    }
}
