import AppKit
import SwiftUI
import TallyEngine
import XCTest

/// "New from Template" in the app menu (`nil`), the notes dropdown (`.workspace`), and the
/// quick panel's notes and `…` menus (`.quick`) all call `createNote(from:on:)`.
@MainActor
final class NoteTemplateMenuTests: XCTestCase {
    private var root: URL!
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "NoteTemplateMenuTests-\(UUID().uuidString)")
        suite = "NoteTemplateMenuTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    private struct Snapshot: Equatable {
        let id: UUID, title: String, text: String, modified: Date
    }

    private func snapshot(_ library: NoteLibrary) -> [Snapshot] {
        library.notes.map { Snapshot(id: $0.id, title: $0.title, text: $0.text, modified: $0.modified) }
    }

    /// Records each template menu as it appears, and the dropdown's own close action.
    private final class Recorder {
        var menus: [NoteTemplateMenuPlace: [NoteTemplateMenuEntry]] = [:]
        var dropdownClosed = 0
    }

    /// Hosts what each menu shows: the notes dropdown's list, File → New, and the quick notepad's
    /// notes and More Actions menus. Then chooses every template from every one of them.
    func testEveryMenuListsTheTemplatesAndOpensTheChoiceInItsEditor() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        let library = workspace.library
        let first = try XCTUnwrap(library.selected)
        library.edit(first, text: "rent = 1200")
        library.rename(first, to: "Rent")

        let recorder = Recorder()
        NoteTemplateMenuProbe.didAppear = { recorder.menus[$0] = $1 }
        defer { NoteTemplateMenuProbe.didAppear = nil }
        let menus = VStack {
            NotesMenuList(workspace: workspace, theme: .standard) { action in
                if case .created = action { recorder.dropdownClosed += 1 }
            }
            NewNotepadCommands(workspace: workspace)
            QuickNotesMenuItems(workspace: workspace)
            QuickMoreActionsItems(workspace: workspace)
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 900), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: menus)
        defer { window.close() }
        waitUntil("every template menu") { recorder.menus.count == NoteTemplateMenuPlace.allCases.count }

        let expectedSurface: [NoteTemplateMenuPlace: TallyWorkspace.Surface] = [
            .notesDropdown: .workspace, .fileMenu: .workspace, .quickNotesMenu: .quick, .quickMoreActions: .quick,
        ]
        let titles = ["Chia tiền chuyến đi", "Ngân sách tháng", "So sánh khoản vay", "Tiết kiệm và lãi", "Mua vàng"]
        XCTAssertEqual(NoteTemplateMenuPlace.fileMenu.surface, nil, "File → New from Template opens the full window")
        for place in NoteTemplateMenuPlace.allCases {
            let entries = try XCTUnwrap(recorder.menus[place], "\(place)")
            XCTAssertEqual(entries.map(\.title), titles, "\(place)")
            for (entry, template) in zip(entries, NoteTemplates.all) {
                let before = snapshot(library)
                entry.choose()
                let note = try XCTUnwrap(library.selected)
                XCTAssertFalse(before.contains { $0.id == note.id }, "\(place) makes a new note")
                XCTAssertEqual(note.text, template.text)
                XCTAssertTrue(note.title.hasPrefix(template.title), note.title)
                XCTAssertEqual(snapshot(library).filter { $0.id != note.id }, before, "other notes are untouched")
                XCTAssertEqual(library.recentNotes.first?.id, note.id, "listed first in the dropdown")
                XCTAssertEqual(workspace.pendingReveal, .init(
                    noteID: note.id, range: NSRange(location: template.cursorOffset, length: 0),
                    showIndicator: false, surface: expectedSurface[place]!
                ), "\(place)")
                XCTAssertFalse(library.hasUnsavedNotes)
            }
        }
        XCTAssertEqual(recorder.dropdownClosed, NoteTemplates.all.count, "the dropdown closes after each choice")

        // Four of each, numbered like Untitled notes.
        XCTAssertEqual(library.notes.map(\.title).filter { $0.hasPrefix("Mua vàng") }.sorted(), ["Mua vàng", "Mua vàng 2", "Mua vàng 3", "Mua vàng 4"])
        XCTAssertEqual(library.notes.count, 1 + 4 * NoteTemplates.all.count)

        // Saved like any other note: a fresh library reads them back.
        let reopened = NoteLibrary(root: root, defaults: defaults)
        XCTAssertEqual(
            Set(reopened.notes.map { "\($0.title)|\($0.text)" }),
            Set(library.notes.map { "\($0.title)|\($0.text)" })
        )
        XCTAssertEqual(reopened.notes.first { $0.id == first.id }?.text, "rent = 1200")
    }

    /// The hosted menu contents above are the ones the app puts in its menus.
    func testTheAppShowsThoseMenuContents() throws {
        func source(_ path: String) throws -> String {
            try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .appending(path: path), encoding: .utf8)
        }
        let quick = try source("Tally/App/TallyQuickPanel.swift")
        XCTAssertTrue(quick.contains("Menu {\n                    QuickNotesMenuItems(workspace: workspace)\n                } label: {"))
        XCTAssertTrue(quick.contains("Menu {\n                    QuickMoreActionsItems(workspace: workspace)\n                } label: {"))
        XCTAssertTrue(try source("Tally/App/TallyScenes.swift").contains("CommandGroup(replacing: .newItem) {\n            NewNotepadCommands(workspace: workspace)\n        }"))
        XCTAssertTrue(try source("Tally/App/NotesMenu.swift").contains("NotesMenuList(workspace: workspace, theme: theme) { action in"))
        XCTAssertTrue(try source("Tally/App/TallyWindow.swift").contains("NotesMenuButton(workspace: workspace"))
    }

    func testNewNotepadStillMakesAnEmptyUntitledNote() {
        let library = NoteLibrary(root: root, defaults: defaults)
        library.create(title: NoteTemplates.savings.title, text: NoteTemplates.savings.text)
        let empty = library.create()
        XCTAssertEqual(empty.title, "Untitled 2")
        XCTAssertEqual(empty.text, "")
        XCTAssertEqual(library.selectedID, empty.id)
    }

    /// The cursor lands at the end of the first amount line in the editor that asked, not in the other one.
    func testTheCursorGoesToTheFirstAmountInTheAskingEditor() throws {
        for surface in TallyWorkspace.Surface.allCases {
            let workspace = TallyWorkspace(root: root.appending(path: "\(surface)"), defaults: defaults, showsMenuBarItem: false)
            let template = NoteTemplates.monthlyBudget
            let note = workspace.createNote(from: template, on: surface)
            let services = TallyServices.make(snapshot: try rates(), precision: 6, numberLocale: Locale(identifier: "vi_VN"))
            let other: TallyWorkspace.Surface = surface == .workspace ? .quick : .workspace

            let otherHost = workspace.editorHost(for: note, services: services, surface: other)
            let otherWindow = window(for: otherHost)
            workspace.applyPendingReveal(for: note.id, on: otherHost, surface: other)
            XCTAssertNotNil(workspace.pendingReveal, "the other editor leaves the request alone")

            let host = workspace.editorHost(for: note, services: services, surface: surface)
            let window = window(for: host)
            host.synchronize(note.text)
            host.setSelected(true)
            workspace.applyPendingReveal(for: note.id, on: host, surface: surface)
            XCTAssertNil(workspace.pendingReveal)
            let textView = try XCTUnwrap(host.editor)
            waitUntil("the cursor") { textView.selectedRange() == NSRange(location: template.cursorOffset, length: 0) }
            XCTAssertEqual((note.text as NSString).substring(to: textView.selectedRange().location), "# Thu nhập\nLương: 18tr")
            otherWindow.close()
            window.close()
        }
    }

    private func window(for host: TallyEditorHost) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 360), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        return window
    }

    private func rates() throws -> ExchangeRateSnapshot {
        let service = CurrencyRateService(cacheURL: root.appending(path: "exchange-rates.json"))
        let loaded = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var snapshot: ExchangeRateSnapshot?
        Task.detached {
            snapshot = await service.snapshot()
            loaded.signal()
        }
        loaded.wait()
        return try XCTUnwrap(snapshot)
    }
}
