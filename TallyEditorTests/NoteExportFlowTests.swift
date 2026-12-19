import AppKit
import SwiftUI
import TallyEngine
import XCTest

@MainActor
final class NoteExportFlowTests: XCTestCase {
    private var root: URL!
    private var exportDir: URL!
    private var suite: String!
    private var defaults: UserDefaults!
    private var pasteboard: NSPasteboard!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "NoteExportFlow-\(UUID().uuidString)")
        exportDir = FileManager.default.temporaryDirectory.appending(path: "NoteExportFiles-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: exportDir, withIntermediateDirectories: true)
        suite = "NoteExportFlowTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        pasteboard = NSPasteboard.withUniqueName()
    }

    override func tearDown() {
        pasteboard.releaseGlobally()
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.removeItem(at: exportDir)
        defaults.removePersistentDomain(forName: suite)
    }

    private func makeOfflineRates(
        currencies: [String: Double] = ["usd": 1, "eur": 0.92, "vnd": 25_000],
        onRequest: @escaping @Sendable () -> Void = {}
    ) throws -> CurrencyRateService {
        let cacheURL = root.appending(path: "exchange-rates.json")
        let payload: [String: Any] = ["date": "2026-12-19", "usd": currencies]
        let data = try JSONSerialization.data(withJSONObject: payload)
        try data.write(to: cacheURL)
        return CurrencyRateService(
            cacheURL: cacheURL,
            transport: { _ in
                onRequest()
                throw URLError(.notConnectedToInternet)
            }
        )
    }

    private func makeReadyWorkspace(
        rates: CurrencyRateService? = nil,
        exportIO: NoteExportIO
    ) async throws -> TallyWorkspace {
        let rateService = try rates ?? makeOfflineRates()
        let workspace = TallyWorkspace(
            root: root,
            defaults: defaults,
            currencyRates: rateService,
            showsMenuBarItem: false,
            exportIO: exportIO
        )
        workspace.preferences.numberStyle = .english
        workspace.preferences.precision = 6
        workspace.refreshRates()
        try await waitUntil { workspace.services != nil }
        return workspace
    }

    private func waitUntil(
        timeout: Duration = .seconds(2),
        condition: @MainActor () -> Bool
    ) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            if ContinuousClock.now >= deadline {
                XCTFail("Timed out waiting for condition")
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    private func mountEditor(
        workspace: TallyWorkspace,
        note: TallyNote,
        surface: TallyWorkspace.Surface
    ) throws -> (window: NSWindow, host: TallyEditorHost, textView: NSTextView) {
        let services = try XCTUnwrap(workspace.services)
        let host = workspace.editorHost(for: note, services: services, surface: surface)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 360),
            styleMask: [.titled],
            backing: .buffered,
            defer: true
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let textView = try XCTUnwrap(host.editor)
        return (window, host, textView)
    }

    // MARK: - Copy to Private Pasteboard & State Preservation

    func testCopyPlainTextAndMarkdownToPrivatePasteboardPreservesNoteFocusSelectionAndUndo() async throws {
        var errors: [(String, String)] = []
        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in nil },
            writeData: { data, url in try data.write(to: url, options: .atomic) },
            presentError: { title, message in errors.append((title, message)) },
            locale: { Locale(identifier: "en_US") }
        )

        let workspace = try await makeReadyWorkspace(exportIO: io)
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(note, to: "Trip Budget")
        let initialText = "hotel = 200 USD\nline1 * 2\n"
        workspace.library.edit(note, text: initialText)

        let (window, host, textView) = try mountEditor(workspace: workspace, note: note, surface: .workspace)
        window.makeFirstResponder(textView)

        // Make an undoable edit through the editor so undo stack is populated.
        textView.setSelectedRange(NSRange(location: initialText.utf16.count, length: 0))
        textView.insertText("total", replacementRange: textView.selectedRange())
        host.rootView = workspace.makeEditor(for: note, services: try XCTUnwrap(workspace.services), surface: .workspace)

        let expectedText = "hotel = 200 USD\nline1 * 2\ntotal"
        XCTAssertEqual(note.text, expectedText)
        XCTAssertTrue(note.undoManager.canUndo)

        let selection = NSRange(location: 0, length: 5) // "hotel"
        textView.setSelectedRange(selection)
        let modifiedBefore = note.modified

        // Copy Plain Text
        let plainResult = workspace.copyCurrentNote(format: .plainText)
        let plainText = try plainResult.get()
        XCTAssertEqual(pasteboard.string(forType: .string), plainText)
        XCTAssertEqual(
            plainText,
            [
                "hotel = 200 USD  →  200 USD",
                "line1 * 2  →  400 USD",
                "total  →  600 USD",
            ].joined(separator: "\n")
        )
        XCTAssertEqual(workspace.exportStatus, NoteExportStatus(message: "Copied plain text", symbol: "doc.on.clipboard"))

        // Copy Markdown
        let mdResult = workspace.copyCurrentNote(format: .markdown)
        let markdownText = try mdResult.get()
        XCTAssertEqual(pasteboard.string(forType: .string), markdownText)
        XCTAssertEqual(
            markdownText,
            [
                "# Trip Budget",
                "",
                "| Line | Result |",
                "| --- | ---: |",
                "| `hotel = 200 USD` | 200 USD |",
                "| `line1 * 2` | 400 USD |",
                "| `total` | 600 USD |",
            ].joined(separator: "\n")
        )
        XCTAssertEqual(workspace.exportStatus, NoteExportStatus(message: "Copied Markdown", symbol: "doc.on.clipboard"))

        // Note, focus, selection, modified timestamp, line references, and undo history are untouched.
        XCTAssertEqual(note.text, expectedText)
        XCTAssertEqual(note.title, "Trip Budget")
        XCTAssertEqual(note.modified, modifiedBefore)
        XCTAssertTrue(window.firstResponder === textView)
        XCTAssertEqual(textView.selectedRange(), selection)
        XCTAssertTrue(note.undoManager.canUndo)
        XCTAssertTrue(errors.isEmpty)

        // Undo still cleanly reverts the edit made prior to copy.
        note.undoManager.undo()
        XCTAssertEqual(note.text, initialText)
    }

    // MARK: - Immediate Copy After Edits from Both Windows (No Stale Results)

    func testImmediateCopyAfterEditsInMainAndQuickWindowReflectsLatestCommittedEditsWithoutStaleResults() async throws {
        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in nil },
            writeData: { data, url in try data.write(to: url, options: .atomic) },
            presentError: { _, _ in XCTFail("Unexpected export error") },
            locale: { Locale(identifier: "en_US") }
        )

        let workspace = try await makeReadyWorkspace(exportIO: io)
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.edit(note, text: "10 + 20")

        let (_, _, mainTextView) = try mountEditor(workspace: workspace, note: note, surface: .workspace)
        let (_, _, quickTextView) = try mountEditor(workspace: workspace, note: note, surface: .quick)

        // Wait so editor views have published the old result (30) into their gutter.
        try await Task.sleep(for: .milliseconds(80))

        // Immediately edit in the full window and copy at 0ms (before the 40ms debounce runs!).
        mainTextView.setSelectedRange(NSRange(location: 5, length: 2)) // "20"
        mainTextView.insertText("99", replacementRange: mainTextView.selectedRange())

        let afterMainEdit = try workspace.copyCurrentNote(format: .plainText).get()
        XCTAssertEqual(afterMainEdit, "10 + 99  →  109", "Must immediately compute fresh result, never stale 30")
        XCTAssertEqual(pasteboard.string(forType: .string), "10 + 99  →  109")

        // Immediately edit in the quick notepad and copy at 0ms!
        quickTextView.setSelectedRange(NSRange(location: quickTextView.string.utf16.count, length: 0))
        quickTextView.insertText("\nline1 * 2", replacementRange: quickTextView.selectedRange())

        let afterQuickEdit = try workspace.copyCurrentNote(format: .plainText).get()
        XCTAssertEqual(afterQuickEdit, "10 + 99  →  109\nline1 * 2  →  218")
        XCTAssertEqual(pasteboard.string(forType: .string), "10 + 99  →  109\nline1 * 2  →  218")
    }

    // MARK: - Switching Notes

    func testSwitchingNotesExportsActiveNote() async throws {
        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in nil },
            writeData: { data, url in try data.write(to: url, options: .atomic) },
            presentError: { _, _ in XCTFail("Unexpected export error") },
            locale: { Locale(identifier: "en_US") }
        )

        let workspace = try await makeReadyWorkspace(exportIO: io)
        let first = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(first, to: "First")
        workspace.library.edit(first, text: "2 + 3")

        let second = workspace.library.create()
        workspace.library.rename(second, to: "Second")
        workspace.library.edit(second, text: "7 * 6")

        XCTAssertEqual(try workspace.copyCurrentNote(format: .plainText).get(), "7 * 6  →  42")

        workspace.library.select(first.id)
        XCTAssertEqual(try workspace.copyCurrentNote(format: .plainText).get(), "2 + 3  →  5")
    }

    // MARK: - Preserving Ordinary Cmd+C & QuickPanel Shortcuts

    func testOrdinaryCmdCStillCopiesSelectionWhileShiftCmdCAndOptionShiftCmdCCopyWholeNoteWithResultsInQuickPanel() async throws {
        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in nil },
            writeData: { data, url in try data.write(to: url, options: .atomic) },
            presentError: { _, _ in XCTFail("Unexpected export error") },
            locale: { Locale(identifier: "en_US") }
        )

        let workspace = try await makeReadyWorkspace(exportIO: io)
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(note, to: "Quick")
        workspace.library.edit(note, text: "meal = 50\nmeal + 10")

        let services = try XCTUnwrap(workspace.services)
        let host = workspace.editorHost(for: note, services: services, surface: .quick)
        let panel = QuickPanel(
            contentRect: NSRect(x: 0, y: 0, width: 552, height: 360),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.workspace = workspace
        panel.contentView = host
        host.layoutSubtreeIfNeeded()
        let textView = try XCTUnwrap(host.editor)
        panel.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: 0, length: 4)) // "meal"

        // Shift+Cmd+C triggers whole-note Plain Text copy to workspace's injected private pasteboard.
        let shiftCmdC = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.command, .shift],
            timestamp: 0,
            windowNumber: panel.windowNumber,
            context: nil,
            characters: "C",
            charactersIgnoringModifiers: "c",
            isARepeat: false,
            keyCode: 8
        ))
        XCTAssertTrue(panel.performKeyEquivalent(with: shiftCmdC))
        XCTAssertEqual(pasteboard.string(forType: .string), "meal = 50  →  50\nmeal + 10  →  60")

        // Option+Shift+Cmd+C triggers whole-note Markdown copy.
        let optShiftCmdC = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.command, .shift, .option],
            timestamp: 0,
            windowNumber: panel.windowNumber,
            context: nil,
            characters: "Ç",
            charactersIgnoringModifiers: "c",
            isARepeat: false,
            keyCode: 8
        ))
        XCTAssertTrue(panel.performKeyEquivalent(with: optShiftCmdC))
        XCTAssertEqual(
            pasteboard.string(forType: .string),
            "# Quick\n\n| Line | Result |\n| --- | ---: |\n| `meal = 50` | 50 |\n| `meal + 10` | 60 |"
        )

        // Selection and focus are still intact after both shortcuts.
        XCTAssertEqual(textView.selectedRange(), NSRange(location: 0, length: 4))
        XCTAssertTrue(panel.firstResponder === textView)

        // Plain Cmd+C does NOT call copyCurrentNote (leaves our private pasteboard untouched and routes to NSTextView.copy).
        pasteboard.clearContents()
        pasteboard.setString("SENTINEL", forType: .string)
        let spyTextView = CopySpyTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
        panel.contentView = spyTextView
        panel.makeFirstResponder(spyTextView)
        let cmdC = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.command],
            timestamp: 0,
            windowNumber: panel.windowNumber,
            context: nil,
            characters: "c",
            charactersIgnoringModifiers: "c",
            isARepeat: false,
            keyCode: 8
        ))
        XCTAssertTrue(panel.performKeyEquivalent(with: cmdC))
        XCTAssertEqual(spyTextView.copyCalls, 1, "Ordinary Cmd+C must invoke standard NSTextView.copy")
        XCTAssertEqual(pasteboard.string(forType: .string), "SENTINEL", "Ordinary Cmd+C must not invoke copy-with-results")
    }

    // MARK: - UTF-8 File Export, Cancel & Error Paths

    func testExportToUTF8FileWritesPlainTextAndMarkdownWithoutMutatingNoteOrSelection() async throws {
        var chosenRequests: [(String, NoteExportFormat)] = []
        var destinationURL: URL?
        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { title, format in
                chosenRequests.append((title, format))
                return destinationURL
            },
            writeData: { data, url in try data.write(to: url, options: .atomic) },
            presentError: { _, _ in XCTFail("Unexpected export error") },
            locale: { Locale(identifier: "en_US") }
        )

        let workspace = try await makeReadyWorkspace(exportIO: io)
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(note, to: "Đà Lạt 🍜")
        workspace.library.edit(note, text: "Phở 60K #an\n#an total")

        let (_, _, textView) = try mountEditor(workspace: workspace, note: note, surface: .workspace)
        let selection = NSRange(location: 4, length: 3)
        textView.setSelectedRange(selection)
        let modifiedBefore = note.modified

        let txtURL = exportDir.appending(path: "da-lat.txt")
        destinationURL = txtURL
        let txtOutcome = try workspace.exportCurrentNote(format: .plainText).get()
        XCTAssertEqual(txtOutcome, txtURL)
        let txtBytes = try Data(contentsOf: txtURL)
        XCTAssertEqual(String(decoding: txtBytes, as: UTF8.self), "Phở 60K #an  →  60,000\n#an total  →  60,000")

        let mdURL = exportDir.appending(path: "da-lat.md")
        destinationURL = mdURL
        let mdOutcome = try workspace.exportCurrentNote(format: .markdown).get()
        XCTAssertEqual(mdOutcome, mdURL)
        let mdBytes = try Data(contentsOf: mdURL)
        XCTAssertEqual(
            String(decoding: mdBytes, as: UTF8.self),
            "# Đà Lạt 🍜\n\n| Line | Result |\n| --- | ---: |\n| `Phở 60K #an` | 60,000 |\n| `#an total` | 60,000 |"
        )

        XCTAssertEqual(chosenRequests.count, 2)
        XCTAssertEqual(chosenRequests[0].0, "Đà Lạt 🍜")
        XCTAssertEqual(chosenRequests[0].1, .plainText)
        XCTAssertEqual(chosenRequests[1].1, .markdown)
        XCTAssertEqual(note.text, "Phở 60K #an\n#an total")
        XCTAssertEqual(note.modified, modifiedBefore)
        XCTAssertEqual(textView.selectedRange(), selection)
    }

    func testExportCancelDoesNotCreateOrOverwriteExistingFile() async throws {
        let existingURL = exportDir.appending(path: "existing.txt")
        try Data("Original untouched file".utf8).write(to: existingURL)
        var writeCalled = false
        var errorPresented = false

        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in nil }, // User clicked Cancel
            writeData: { _, _ in writeCalled = true },
            presentError: { _, _ in errorPresented = true },
            locale: { Locale(identifier: "en_US") }
        )

        let workspace = try await makeReadyWorkspace(exportIO: io)
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.edit(note, text: "1 + 2")

        let result = workspace.exportCurrentNote(format: .plainText)
        XCTAssertEqual(try result.get(), nil)
        XCTAssertFalse(writeCalled)
        XCTAssertFalse(errorPresented)
        XCTAssertEqual(try String(contentsOf: existingURL, encoding: .utf8), "Original untouched file")
        XCTAssertEqual(note.text, "1 + 2")
    }

    func testExportPendingResultsRefusesSafelyWithoutTouchingPasteboardOrOpeningSavePanel() async throws {
        pasteboard.clearContents()
        pasteboard.setString("KEEP_ME", forType: .string)
        var chooserCalled = false
        var errors: [(String, String)] = []

        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in
                chooserCalled = true
                return nil
            },
            writeData: { data, url in try data.write(to: url, options: .atomic) },
            presentError: { title, message in errors.append((title, message)) },
            locale: { Locale(identifier: "en_US") }
        )

        // Fresh workspace before refreshRates() has populated `services`.
        let workspace = TallyWorkspace(
            root: root,
            defaults: defaults,
            currencyRates: try makeOfflineRates(),
            showsMenuBarItem: false,
            exportIO: io
        )
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.edit(note, text: "100 USD to VND")

        XCTAssertNil(workspace.services)
        XCTAssertFalse(workspace.canExportCurrentNote)

        let copyResult = workspace.copyCurrentNote(format: .plainText)
        XCTAssertEqual(copyResult, .failure(.resultsPending))
        XCTAssertEqual(pasteboard.string(forType: .string), "KEEP_ME")

        let exportResult = workspace.exportCurrentNote(format: .markdown)
        XCTAssertEqual(exportResult, .failure(.resultsPending))
        XCTAssertFalse(chooserCalled)
        XCTAssertEqual(errors.count, 2)
    }

    func testExportWriteFailureDoesNotCorruptExistingFileOrAlterNoteAndReportsError() async throws {
        let existingURL = exportDir.appending(path: "protected.md")
        try Data("Existing safe content".utf8).write(to: existingURL)
        var errors: [(String, String)] = []

        struct DiskFullError: LocalizedError {
            var errorDescription: String? { "No space left on volume." }
        }

        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in existingURL },
            writeData: { _, _ in throw DiskFullError() },
            presentError: { title, message in errors.append((title, message)) },
            locale: { Locale(identifier: "en_US") }
        )

        let workspace = try await makeReadyWorkspace(exportIO: io)
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.edit(note, text: "5 * 5")

        let result = workspace.exportCurrentNote(format: .markdown)
        XCTAssertEqual(result, .failure(.writeFailed("No space left on volume.")))
        XCTAssertEqual(try String(contentsOf: existingURL, encoding: .utf8), "Existing safe content")
        XCTAssertEqual(note.text, "5 * 5")
        XCTAssertEqual(errors.count, 1)
        XCTAssertEqual(errors[0].1, "No space left on volume.")
    }

    // MARK: - Snapshot Consistency & Zero Network Calls

    func testExportUsesOneConsistentSnapshotEvenIfNoteMutatesDuringSavePanel() async throws {
        let outURL = exportDir.appending(path: "snapshot.txt")
        var workspaceBox: TallyWorkspace?

        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in
                // Simulate a concurrent note mutation while the Save Panel is open.
                if let ws = workspaceBox, let note = ws.library.selected {
                    ws.library.edit(note, text: "999 + 1")
                }
                return outURL
            },
            writeData: { data, url in try data.write(to: url, options: .atomic) },
            presentError: { _, _ in XCTFail("Unexpected export error") },
            locale: { Locale(identifier: "en_US") }
        )

        let workspace = try await makeReadyWorkspace(exportIO: io)
        workspaceBox = workspace
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.edit(note, text: "10 + 5")

        let exportedURL = try workspace.exportCurrentNote(format: .plainText).get()
        XCTAssertEqual(exportedURL, outURL)
        // Must reflect the single snapshot captured when export began ("10 + 5 -> 15"), never torn.
        XCTAssertEqual(try String(contentsOf: outURL, encoding: .utf8), "10 + 5  →  15")
    }

    func testCopyAndExportTriggerZeroExternalNetworkRequests() async throws {
        let networkCounter = LockedCounter()
        let rates = try makeOfflineRates(onRequest: { networkCounter.increment() })
        let outURL = exportDir.appending(path: "offline.md")

        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in outURL },
            writeData: { data, url in try data.write(to: url, options: .atomic) },
            presentError: { _, _ in XCTFail("Unexpected export error") },
            locale: { Locale(identifier: "en_US") }
        )

        let workspace = try await makeReadyWorkspace(rates: rates, exportIO: io)
        // Reset counter after initial workspace setup.
        networkCounter.reset()

        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.edit(note, text: "100 USD to EUR\n0.5 BTC to USD\n10 $AAPL")

        _ = try workspace.copyCurrentNote(format: .plainText).get()
        _ = try workspace.copyCurrentNote(format: .markdown).get()
        _ = try workspace.exportCurrentNote(format: .plainText).get()
        _ = try workspace.exportCurrentNote(format: .markdown).get()

        XCTAssertEqual(networkCounter.value, 0, "Copy and export must never make external network requests")
    }

    // MARK: - Wrapped Lines, Line Reference Renumbering, Shortcuts Guard & UI Smoke Test

    func testWrappedLongLineAndLineReferenceRenumberingStayAlignedOnImmediateCopy() async throws {
        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in nil },
            writeData: { data, url in try data.write(to: url, options: .atomic) },
            presentError: { _, _ in XCTFail("Unexpected export error") },
            locale: { Locale(identifier: "en_US") }
        )

        let workspace = try await makeReadyWorkspace(exportIO: io)
        let note = try XCTUnwrap(workspace.library.selected)
        let longLabel = String(repeating: "very long wrapped note text ", count: 8)
        workspace.library.edit(note, text: "100\n\(longLabel)// comment\nline1 + 25")

        // Mount in a narrow window so line 2 visibly wraps across several lines.
        let (window, _, textView) = try mountEditor(workspace: workspace, note: note, surface: .workspace)
        window.setContentSize(NSSize(width: 360, height: 240))
        window.contentView?.layoutSubtreeIfNeeded()

        // Insert a header line at the top; Tally renumbers `line1` -> `line2` in the same edit.
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        textView.insertText("# Header\n", replacementRange: NSRange(location: 0, length: 0))

        // Immediately copy without waiting for debounce: wrapped line stays 1 logical line, line2 resolves to 125.
        let plain = try workspace.copyCurrentNote(format: .plainText).get()
        let lines = plain.components(separatedBy: "\n")
        XCTAssertEqual(lines.count, 4, "Visual wrapping must never split logical lines")
        XCTAssertEqual(lines[0], "# Header")
        XCTAssertEqual(lines[1], "100  →  100")
        XCTAssertEqual(lines[2], "\(longLabel)// comment")
        XCTAssertEqual(lines[3], "line2 + 25  →  125")
    }

    func testQuickPanelExportShortcutsAndRecordingGuardAndSearchDismissal() async throws {
        let txtURL = exportDir.appending(path: "shortcut.txt")
        let mdURL = exportDir.appending(path: "shortcut.md")
        var nextURL: URL?
        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in nextURL },
            writeData: { data, url in try data.write(to: url, options: .atomic) },
            presentError: { _, _ in XCTFail("Unexpected export error") },
            locale: { Locale(identifier: "en_US") }
        )

        let workspace = try await makeReadyWorkspace(exportIO: io)
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(note, to: "Panel")
        workspace.library.edit(note, text: "8 * 9")
        workspace.isSearchPresented = true

        let panel = QuickPanel(
            contentRect: NSRect(x: 0, y: 0, width: 552, height: 360),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.workspace = workspace
        let hostView = NSHostingView(rootView: QuickNotepadView(workspace: workspace))
        panel.contentView = hostView
        hostView.layoutSubtreeIfNeeded()

        // While recording a shortcut, Shift+Cmd+E must NOT fire export.
        workspace.isRecordingShortcut = true
        nextURL = txtURL
        let shiftCmdE = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [.command, .shift],
            timestamp: 0, windowNumber: panel.windowNumber, context: nil,
            characters: "E", charactersIgnoringModifiers: "e", isARepeat: false, keyCode: 14
        ))
        XCTAssertFalse(panel.performKeyEquivalent(with: shiftCmdE))
        XCTAssertFalse(FileManager.default.fileExists(atPath: txtURL.path))

        // Once not recording, Shift+Cmd+E exports Plain Text and dismisses search popover.
        workspace.isRecordingShortcut = false
        XCTAssertTrue(panel.performKeyEquivalent(with: shiftCmdE))
        XCTAssertFalse(workspace.isSearchPresented)
        XCTAssertEqual(try String(contentsOf: txtURL, encoding: .utf8), "8 * 9  →  72")

        // Option+Shift+Cmd+E exports Markdown.
        nextURL = mdURL
        let optShiftCmdE = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [.command, .shift, .option],
            timestamp: 0, windowNumber: panel.windowNumber, context: nil,
            characters: "´", charactersIgnoringModifiers: "e", isARepeat: false, keyCode: 14
        ))
        XCTAssertTrue(panel.performKeyEquivalent(with: optShiftCmdE))
        XCTAssertEqual(
            try String(contentsOf: mdURL, encoding: .utf8),
            "# Panel\n\n| Line | Result |\n| --- | ---: |\n| `8 * 9` | 72 |"
        )

        // Smoke-test toolbar button view rendering.
        let toolbarHost = NSHostingView(rootView: NoteExportToolbarButton(workspace: workspace))
        toolbarHost.frame = NSRect(x: 0, y: 0, width: 44, height: 28)
        toolbarHost.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(toolbarHost.fittingSize.width, 0)
    }
}

@MainActor
private final class CopySpyTextView: NSTextView {
    var copyCalls = 0
    override func copy(_ sender: Any?) {
        copyCalls += 1
    }
}

private final class LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    func increment() {
        lock.lock()
        count += 1
        lock.unlock()
    }

    func reset() {
        lock.lock()
        count = 0
        lock.unlock()
    }
}
