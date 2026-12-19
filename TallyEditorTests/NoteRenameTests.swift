import AppKit
import SwiftUI
import XCTest

@MainActor
final class NoteRenameTests: XCTestCase {
    private var root: URL!
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "NoteRenameTests-\(UUID().uuidString)")
        suite = "NoteRenameTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    func testFullWindowRemovesRedundantNoteHeadingAndPencilButton() throws {
        let source = try String(
            contentsOf: URL(filePath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().appending(path: "Tally/App/TallyWindow.swift"),
            encoding: .utf8
        )
        XCTAssertFalse(source.contains("Image(systemName: \"pencil\")"), "Duplicate title pencil button should be removed from TallyWindow")
        XCTAssertFalse(source.contains(".font(.system(size: 28, weight: .semibold, design: .serif))"), "Redundant large note heading should be removed from TallyWindow")
        XCTAssertFalse(source.contains(".alert(\"Rename Notepad\""), "TallyWindow should use NoteRenameSheet instead of SwiftUI alert TextField")
        XCTAssertTrue(source.contains("NotesMenuButton("), "Toolbar notepad dropdown must remain")
        XCTAssertTrue(source.contains("NoteRenameSheet("), "TallyWindow should present NoteRenameSheet")

        // Verify the surviving toolbar dropdown shows the title and wires Rename cleanly.
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(note, to: "Tính lãi và trả góp")
        let buttonHost = NSHostingView(rootView: NotesMenuButton(library: workspace.library, theme: .amber, rename: workspace.rename.begin))
        buttonHost.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(buttonHost.fittingSize.width, 60)
        XCTAssertEqual(workspace.library.selected?.title, "Tính lãi và trả góp")
    }

    func testRenameSheetPrefillsSelectsAndFocusesVietnameseTitleOnFirstAndSubsequentOpens() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        let note = try XCTUnwrap(workspace.library.selected)
        let vietnameseTitle = "Tính lãi và trả góp"
        workspace.library.rename(note, to: vietnameseTitle)

        // First open.
        workspace.rename.begin(note)
        XCTAssertEqual(workspace.rename.draft, vietnameseTitle)
        XCTAssertTrue(workspace.rename.isPresented)

        let (firstWindow, firstField) = try hostRenameSheet(flow: workspace.rename, theme: .amber)
        XCTAssertEqual(firstField.stringValue, vietnameseTitle, "First open must prefill the actual title")
        let firstEditor = try XCTUnwrap(firstField.currentEditor() as? NSTextView, "Field must be focused on first open")
        XCTAssertTrue(firstWindow.firstResponder === firstEditor)
        XCTAssertEqual(firstEditor.selectedRange, NSRange(location: 0, length: (vietnameseTitle as NSString).length), "Entire title should be selected on first open")

        // Mutate draft and press Escape (cancelOperation) -> preserves original title and clears stale draft.
        workspace.rename.draft = "Tạm thời"
        firstField.stringValue = "Tạm thời"
        let cancelled = firstField.delegate?.control?(firstField, textView: firstEditor, doCommandBy: #selector(NSResponder.cancelOperation(_:)))
        XCTAssertEqual(cancelled, true)
        XCTAssertFalse(workspace.rename.isPresented)
        XCTAssertEqual(note.title, vietnameseTitle, "Escape/Cancel must preserve existing title")
        firstWindow.close()

        // Subsequent open must still prefill the actual title fresh, focused and fully selected.
        workspace.rename.begin(note)
        XCTAssertEqual(workspace.rename.draft, vietnameseTitle)
        let (secondWindow, secondField) = try hostRenameSheet(flow: workspace.rename, theme: .amber)
        defer { secondWindow.close() }

        XCTAssertEqual(secondField.stringValue, vietnameseTitle, "Subsequent open must never show stale or empty text")
        let secondEditor = try XCTUnwrap(secondField.currentEditor() as? NSTextView, "Field must be focused on subsequent open")
        XCTAssertTrue(secondWindow.firstResponder === secondEditor)
        XCTAssertEqual(secondEditor.selectedRange, NSRange(location: 0, length: (vietnameseTitle as NSString).length))
    }

    func testReturnRenamesIntendedNonCurrentNoteAndUpdatesDropdownWithoutTouchingCurrentNote() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        let current = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(current, to: "Tính lãi và trả góp")
        let other = workspace.library.create()
        workspace.library.rename(other, to: "Chi tiêu")
        workspace.library.select(current.id)
        XCTAssertEqual(workspace.library.selectedID, current.id)

        // Open Rename for the non-current row (as from Control-click -> Rename…).
        workspace.rename.begin(other)
        XCTAssertEqual(workspace.rename.draft, "Chi tiêu")
        let (window, field) = try hostRenameSheet(flow: workspace.rename, theme: .amber)
        defer { window.close() }

        XCTAssertEqual(field.stringValue, "Chi tiêu")
        let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
        field.stringValue = "Chi tiêu tháng 12"
        NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: field)
        XCTAssertEqual(workspace.rename.draft, "Chi tiêu tháng 12")

        // Press Return (insertNewline) -> renames ONLY the target non-current note.
        let submitted = field.delegate?.control?(field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:)))
        XCTAssertEqual(submitted, true)
        XCTAssertFalse(workspace.rename.isPresented)
        XCTAssertEqual(other.title, "Chi tiêu tháng 12")
        XCTAssertEqual(current.title, "Tính lãi và trả góp", "Current selected note must remain unchanged")
        XCTAssertEqual(workspace.library.selectedID, current.id)

        let menuEntries = NotesMenuModel(library: workspace.library).entries
        XCTAssertTrue(menuEntries.contains(where: { $0.id == other.id && $0.title == "Chi tiêu tháng 12" }))
        XCTAssertTrue(menuEntries.contains(where: { $0.id == current.id && $0.title == "Tính lãi và trả góp" && $0.isCurrent }))
    }

    func testBlankAndWhitespaceNamesPreserveExistingTitleAndDisableConfirm() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(note, to: "Tính lãi và trả góp")

        for blank in ["", "   ", "\n\t  "] {
            workspace.rename.begin(note)
            workspace.rename.draft = blank
            XCTAssertFalse(workspace.rename.canConfirm, "Blank draft '\(blank)' must disable Rename")
            XCTAssertFalse(workspace.rename.confirm())
            XCTAssertFalse(workspace.rename.isPresented)
            XCTAssertEqual(note.title, "Tính lãi và trả góp", "Blank submission must preserve existing title")
        }
    }

    func testSwitchingNotesAndNewlyCreatedNotesKeepSeparateFlowAndFreshPrefill() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        let first = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(first, to: "Ngân sách")

        // Creating a new note stays separate from Rename and selects the new note.
        let newlyCreated = workspace.library.create()
        XCTAssertFalse(workspace.rename.isPresented, "New Notepad flow must not open Rename automatically")
        XCTAssertEqual(workspace.library.selectedID, newlyCreated.id)
        XCTAssertEqual(newlyCreated.title, "Untitled")

        // Opening Rename on the newly created note prefills "Untitled", selected and focused.
        workspace.rename.begin(newlyCreated)
        let (window, field) = try hostRenameSheet(flow: workspace.rename, theme: .amber)
        defer { window.close() }
        XCTAssertEqual(field.stringValue, "Untitled")
        let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
        XCTAssertEqual(editor.selectedRange, NSRange(location: 0, length: ("Untitled" as NSString).length))

        // Renaming via Return updates the newly created note and dropdown.
        field.stringValue = "Tính lãi và trả góp"
        NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: field)
        _ = field.delegate?.control?(field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:)))
        XCTAssertEqual(newlyCreated.title, "Tính lãi và trả góp")
        XCTAssertEqual(NotesMenuModel(library: workspace.library).entries.first(where: \.isCurrent)?.title, "Tính lãi và trả góp")

        // Switching back to the first note and opening Rename prefills "Ngân sách" (never stale).
        workspace.library.select(first.id)
        workspace.rename.begin(first)
        XCTAssertEqual(workspace.rename.draft, "Ngân sách")
        workspace.rename.cancel()
    }

    func testActiveIMECompositionIgnoresReturnAndEscape() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(note, to: "Tính lãi")
        workspace.rename.begin(note)

        let (window, field) = try hostRenameSheet(flow: workspace.rename, theme: .amber)
        defer { window.close() }
        let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
        editor.setMarkedText("a", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(editor.hasMarkedText())

        let handledReturn = field.delegate?.control?(field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:)))
        let handledEscape = field.delegate?.control?(field, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:)))
        XCTAssertEqual(handledReturn, false, "Return during IME composition must be left to the input method")
        XCTAssertEqual(handledEscape, false, "Escape during IME composition must be left to the input method")
        XCTAssertTrue(workspace.rename.isPresented)
        workspace.rename.cancel()
    }

    func testReadmeDoesNotReferenceRemovedHeadingPencil() throws {
        let readme = try String(
            contentsOf: URL(filePath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().appending(path: "README.md"),
            encoding: .utf8
        )
        XCTAssertFalse(readme.localizedCaseInsensitiveContains("pencil beside the heading"), "README should not mention the removed pencil button beside the heading")
    }

    // MARK: - Helpers

    private func hostRenameSheet(
        flow: NoteRenameFlow,
        theme: ColorTheme
    ) throws -> (NSWindow, RenameTitleField.SelectAllTextField) {
        let sessionID = try XCTUnwrap(flow.session?.id)
        let controller = NSHostingController(rootView: NoteRenameSheet(flow: flow, theme: theme).id(sessionID))
        let window = KeyTestWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 140),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentViewController = controller
        window.layoutIfNeeded()
        pumpRunLoop()
        controller.view.layoutSubtreeIfNeeded()
        let field = try XCTUnwrap(findFirst(RenameTitleField.SelectAllTextField.self, in: controller.view))
        return (window, field)
    }

    private func pumpRunLoop() {
        RunLoop.main.run(until: .now.addingTimeInterval(0.06))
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

private final class KeyTestWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var isKeyWindow: Bool { true }
}
