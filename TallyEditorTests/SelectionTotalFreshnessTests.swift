import AppKit
import SwiftUI
import TallyEngine
import XCTest

/// The readout has amounts only when the editor that owns it is mounted with a real selection, and its
/// results were published for exactly the text now in that editor.
@MainActor
final class SelectionTotalFreshnessTests: XCTestCase {
    private let english = Locale(identifier: "en_US")

    // MARK: Results for exactly the current text

    /// Results moved through an edit and back are not results for the restored text.
    func testReturningToTheSameTextWaitsForANewEvaluation() async throws {
        let note = "1\n2\n3"
        let (view, coordinator) = try mountedEditor(note)
        try await waitUntil { coordinator.hasPublished(note) }
        view.textView.selectAll(nil)
        XCTAssertEqual(view.selectionTotal?.text, "3 lines · Sum 6 · Avg 2")

        view.replaceDocument(with: "1\n3")
        coordinator.update(using: services(), locale: english)
        XCTAssertNil(view.selectionTotal)
        view.replaceDocument(with: note)
        coordinator.update(using: services(), locale: english)
        view.textView.selectAll(nil)
        XCTAssertNil(view.selectionTotal, "The moved results lost line 2; they are not the results of this text")
        try await waitUntil { coordinator.hasPublished(note) && view.selectionTotal != nil }
        XCTAssertEqual(view.selectionTotal?.text, "3 lines · Sum 6 · Avg 2")
    }

    /// The same, when the text comes back without the coordinator hearing about the edit in between.
    func testReturningToTheSameTextWithoutAnUpdateInBetween() async throws {
        let note = "1\n2\n3"
        let (view, coordinator) = try mountedEditor(note)
        try await waitUntil { coordinator.hasPublished(note) }
        view.textView.selectAll(nil)
        view.replaceDocument(with: "1\n3")
        view.replaceDocument(with: note)
        coordinator.update(using: services(), locale: english)
        view.textView.selectAll(nil)
        XCTAssertNil(view.selectionTotal)
        try await waitUntil { view.selectionTotal != nil }
        XCTAssertEqual(view.selectionTotal?.text, "3 lines · Sum 6 · Avg 2")
    }

    /// Replacing text with the same text changes nothing, so the readout stays.
    func testAnEditThatChangesNoCharactersKeepsTheReadout() async throws {
        let note = "x = 10\nx\nline2\n# end"
        let (view, coordinator) = try mountedEditor(note)
        try await waitUntil { coordinator.hasPublished(note) }
        view.textView.setSelectedRange(NSRange(location: 7, length: 7))
        XCTAssertEqual(view.selectionTotal?.text, "2 lines · Sum 20 · Avg 10")
        let end = (note as NSString).range(of: "end")
        XCTAssertTrue(view.textView.shouldChangeText(in: end, replacementString: "end"))
        view.textView.replaceCharacters(in: end, with: "end")
        view.textView.didChangeText()
        XCTAssertEqual(view.textView.string, note)
        XCTAssertEqual(view.selectionTotal?.text, "2 lines · Sum 20 · Avg 10")
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(view.selectionTotal?.text, "2 lines · Sum 20 · Avg 10")
    }

    // MARK: Copying reads the readout when it runs

    /// A menu opened before an edit copies nothing once the amounts are withheld, and the current amount
    /// once new results are in.
    func testCopyingAfterAnEditCopiesNothingUntilTheNewResults() async throws {
        let (workspace, pasteboard) = try await makeWorkspace()
        let note = try XCTUnwrap(workspace.library.selected)
        let text = "Coffee: 4500000000000 USD\nLunch: 1200000000000 USD\nTaxi: 850000000000 USD\ntotal"
        workspace.library.edit(note, text: text)
        let (host, editor) = try await mountQuickPanel(workspace, note: note)
        editor.selectAll(nil)
        try await waitUntil { workspace.selectionTotal(on: .quick)?.count == 3 }
        let shownBeforeTheEdit = try XCTUnwrap(workspace.selectionTotal(on: .quick))
        XCTAssertEqual(shownBeforeTheEdit.copies.last?.value, "2,183,333,333,333.33 USD")

        let edited = text.replacingOccurrences(of: "4500000000000", with: "3500000000000")
        workspace.library.edit(note, text: edited)
        host.synchronize(edited)
        XCTAssertNil(workspace.selectionTotal(on: .quick))
        pasteboard.clearContents()
        pasteboard.setString("sentinel", forType: .string)
        // What the menu item opened before the edit runs.
        workspace.copySelectionTotal(named: "average", on: .quick, of: note.id)
        XCTAssertEqual(pasteboard.string(forType: .string), "sentinel")
        XCTAssertNil(workspace.exportStatus)
        // Another surface or another note has no readout of its own here.
        try await waitUntil { workspace.selectionTotal(on: .quick) != nil }
        workspace.copySelectionTotal(named: "average", on: .workspace, of: note.id)
        workspace.copySelectionTotal(named: "average", on: .quick, of: UUID())
        XCTAssertEqual(pasteboard.string(forType: .string), "sentinel")
        workspace.copySelectionTotal(named: "average", on: .quick, of: note.id)
        XCTAssertEqual(pasteboard.string(forType: .string), "1,850,000,000,000 USD")
    }

    // MARK: Only a mounted editor with a selection

    /// Switching notes remounts the quick notepad's editor with a caret; its old readout goes with it.
    func testSwitchingNotesInTheQuickNotepadLeavesNoReadoutWithoutASelection() async throws {
        let (workspace, pasteboard) = try await makeWorkspace()
        let note = try XCTUnwrap(workspace.library.selected)
        let text = "Coffee: 45 USD\nLunch: 120 USD\nTaxi: 85 USD\ntotal"
        workspace.library.edit(note, text: text)
        let panel = QuickPanel(contentRect: NSRect(x: 0, y: 0, width: 552, height: 360),
                               styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.workspace = workspace
        let hosting = NSHostingView(rootView: QuickNotepadView(workspace: workspace))
        panel.contentView = hosting
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        hosting.layoutSubtreeIfNeeded()
        let editor = try XCTUnwrap(workspace.editorHost(for: note, services: XCTUnwrap(workspace.services), surface: .quick).editor)
        try await waitUntil { (editor.delegate as? TallyEditor.Coordinator)?.hasPublished(text) == true }
        editor.selectAll(nil)
        try await waitUntil { workspace.selectionTotal(on: .quick)?.count == 3 }

        let other = workspace.library.create()
        try await waitUntil { workspace.library.selected?.id == other.id }
        try await Task.sleep(for: .milliseconds(150))
        workspace.library.select(note.id)
        try await Task.sleep(for: .milliseconds(300))
        hosting.layoutSubtreeIfNeeded()
        let remounted = try XCTUnwrap(workspace.editorHost(for: note, services: XCTUnwrap(workspace.services), surface: .quick).editor)
        if remounted.selectedRange().length == 0 {
            XCTAssertNil(workspace.selectionTotal(on: .quick), "A caret alone has no selection to add up")
            pasteboard.clearContents()
            pasteboard.setString("sentinel", forType: .string)
            workspace.copySelectionTotal(named: "sum", on: .quick, of: note.id)
            XCTAssertEqual(pasteboard.string(forType: .string), "sentinel")
        } else {
            XCTAssertEqual(workspace.selectionTotal(on: .quick)?.count, 3, "A kept selection keeps its readout")
        }
        // Selecting again in the editor that is mounted now brings it back.
        remounted.selectAll(nil)
        try await waitUntil { workspace.selectionTotal(on: .quick)?.count == 3 }
    }

    /// Any editor, in either window: taking it down clears its readout, and a new one reports that it
    /// has no selection when it comes up.
    func testAnEditorThatGoesAwayTakesItsReadoutWithIt() async throws {
        final class Reports { var values: [SelectionTotal?] = [] }
        let reports = Reports()
        var document = "1\n2\n3"
        let binding = Binding(get: { document }, set: { document = $0 })
        let services = services()
        let locale = english
        struct Mount: View {
            let shows: Bool
            let editor: () -> TallyEditor
            var body: some View { if shows { editor() } else { Color.clear } }
        }
        let make = { TallyEditor(document: binding, services: services, onSelectionTotalChange: { reports.values.append($0) }) }
        let hosting = NSHostingView(rootView: Mount(shows: true, editor: make).environment(\.locale, locale))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 400), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        func editorView() -> TallyEditorView? {
            func find(_ view: NSView) -> TallyEditorView? {
                (view as? TallyEditorView) ?? view.subviews.lazy.compactMap(find).first
            }
            return find(hosting)
        }
        let first = try XCTUnwrap(editorView())
        try await waitUntil { (first.textView.delegate as? TallyEditor.Coordinator)?.hasPublished(document) == true }
        first.textView.selectAll(nil)
        XCTAssertEqual(reports.values.last??.count, 3)

        hosting.rootView = Mount(shows: false, editor: make).environment(\.locale, locale)
        hosting.layoutSubtreeIfNeeded()
        XCTAssertNil(editorView())
        XCTAssertNil(reports.values.last ?? nil, "The editor went away")

        // A stale entry from elsewhere is replaced as soon as a new editor comes up without a selection.
        reports.values.append(SelectionTotal(count: 3, leftOut: 0, outcome: .totals(sum: "6", average: "2")))
        hosting.rootView = Mount(shows: true, editor: make).environment(\.locale, locale)
        hosting.layoutSubtreeIfNeeded()
        let second = try XCTUnwrap(editorView())
        XCTAssertFalse(second === first)
        XCTAssertEqual(second.textView.selectedRange().length, 0)
        XCTAssertNil(reports.values.last ?? nil, "A new editor with a caret reports no readout")
    }

    // MARK: Helpers

    private func mountedEditor(_ note: String) throws -> (TallyEditorView, TallyEditor.Coordinator) {
        let view = TallyEditorView()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 600), styleMask: [.titled],
                              backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.setFont(.monospacedSystemFont(ofSize: 15, weight: .regular))
        let coordinator = TallyEditor.Coordinator()
        coordinator.view = view
        view.textView.delegate = coordinator
        view.replaceDocument(with: note)
        coordinator.update(using: services(), locale: english)
        view.layoutSubtreeIfNeeded()
        addTeardownBlock { coordinator.stop() }
        return (view, coordinator)
    }

    private lazy var sharedServices = TallyEditor.Services(
        evaluator: TallyEvaluator(parser: TallyParser(locale: english)),
        context: EvaluationContext(units: TallyUnits(), exchangeRates: NoRates(), dates: CalendarDateEvaluator(),
                                   clock: SystemEvaluationClock(), timeZones: SystemTimeZoneProvider()),
        formatter: TallyFormatter(precision: 6)
    )

    private func services() -> TallyEditor.Services { sharedServices }

    private func makeWorkspace() async throws -> (TallyWorkspace, NSPasteboard) {
        let root = FileManager.default.temporaryDirectory.appending(path: "SelectionFreshness-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let suite = "SelectionFreshnessTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let pasteboard = NSPasteboard.withUniqueName()
        addTeardownBlock {
            pasteboard.releaseGlobally()
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suite)
        }
        let cache = root.appending(path: "exchange-rates.json")
        try JSONSerialization.data(withJSONObject: ["date": "2026-12-19", "usd": ["usd": 1, "vnd": 25_000]]).write(to: cache)
        let io = NoteExportIO(
            pasteboard: { pasteboard }, chooseDestination: { _, _ in nil },
            writeData: { _, _ in }, presentError: { _, _ in XCTFail("Unexpected error") }, locale: { Locale(identifier: "en_US") }
        )
        let workspace = TallyWorkspace(
            root: root, defaults: defaults,
            currencyRates: CurrencyRateService(cacheURL: cache, transport: { _ in throw URLError(.notConnectedToInternet) }),
            showsMenuBarItem: false, exportIO: io
        )
        workspace.preferences.numberStyle = .english
        workspace.refreshRates()
        try await waitUntil { workspace.services != nil }
        return (workspace, pasteboard)
    }

    private func mountQuickPanel(_ workspace: TallyWorkspace, note: TallyNote) async throws -> (TallyEditorHost, NSTextView) {
        let panel = QuickPanel(contentRect: NSRect(x: 0, y: 0, width: 552, height: 360),
                               styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.workspace = workspace
        let hosting = NSHostingView(rootView: QuickNotepadView(workspace: workspace))
        panel.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        addTeardownBlock { panel.close() }
        let host = workspace.editorHost(for: note, services: try XCTUnwrap(workspace.services), surface: .quick)
        let editor = try XCTUnwrap(host.editor)
        try await waitUntil { (editor.delegate as? TallyEditor.Coordinator)?.hasPublished(note.text) == true }
        return (host, editor)
    }

    private func waitUntil(timeout: Duration = .seconds(3), _ condition: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            if ContinuousClock.now >= deadline { return XCTFail("Timed out") }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    private struct NoRates: ExchangeRateProviding {
        func rate(from: String, to: String) -> ExchangeRate? { nil }
    }
}
