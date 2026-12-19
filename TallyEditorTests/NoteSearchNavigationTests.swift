import AppKit
import SwiftUI
import TallyEngine
import XCTest

@MainActor
final class NoteSearchNavigationTests: XCTestCase {
    private var root: URL!
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "NoteSearchNavTests-\(UUID().uuidString)")
        suite = "NoteSearchNavTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    // MARK: - Two-Surface Committed Edits

    func testSearchFindsCommittedEditsFromBothMainAndQuickEditors() throws {
        let app = try SharedNote("rent = 1200\n")
        app.main.caret(at: app.length)
        app.main.type("hotel = 500 USD\n")
        app.main.settled()

        let fromMain = NoteSearchEngine.search(query: "hotel", in: app.workspace.library)
        XCTAssertEqual(fromMain.hits.count, 1)
        XCTAssertEqual(fromMain.hits.first?.lineNumber, 2)

        app.quick.settled()
        app.quick.caret(at: app.quick.textView.string.utf16.count)
        app.quick.type("tiền cà phê = 65K\n")
        app.quick.settled()

        let fromQuick = NoteSearchEngine.search(query: "CÀ PHÊ", in: app.workspace.library)
        XCTAssertEqual(fromQuick.hits.count, 1)
        XCTAssertEqual(fromQuick.hits.first?.lineNumber, 3)
        XCTAssertEqual((app.note.text as NSString).substring(with: try XCTUnwrap(fromQuick.hits.first?.documentRange)), "cà phê")
    }

    // MARK: - Wrapped Lines & Logical Line Reveal in Editor View

    func testRevealRangeScrollsWrappedLongNoteToLogicalLineAndSelectsUTF16Range() throws {
        let wrapped = String(repeating: "A long wrapped line with many words and details. ", count: 6)
        var lines: [String] = []
        for idx in 1...120 {
            if idx == 95 {
                lines.append("👩‍👩‍👧 Tiền ăn tối ở Đà Lạt = 350K")
            } else if idx % 3 == 0 {
                lines.append(wrapped)
            } else if idx % 7 == 0 {
                lines.append("")
            } else {
                lines.append("item_\(idx) = \(idx * 10)")
            }
        }
        let document = lines.joined(separator: "\n")
        let doc = NoteSearchDocument(id: UUID(), title: "Long Wrapped", text: document, modified: .now)
        let hit = try XCTUnwrap(NoteSearchEngine.search(query: "đà lạt", in: [doc]).hits.first)
        XCTAssertEqual(hit.lineNumber, 95)

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 300), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let editorView = TallyEditorView()
        window.contentView = editorView
        editorView.setFont(.monospacedSystemFont(ofSize: 15, weight: .regular))
        editorView.replaceDocument(with: document)
        editorView.layoutSubtreeIfNeeded()

        editorView.revealRange(hit.documentRange, showIndicator: false)

        XCTAssertEqual(editorView.textView.selectedRange(), hit.documentRange)
        XCTAssertEqual((editorView.textView.string as NSString).substring(with: editorView.textView.selectedRange()), "Đà Lạt")

        let gutter = try XCTUnwrap(editorView.subviews.compactMap { $0 as? LineNumberGutter }.first)
        XCTAssertEqual(gutter.caretLine, 95)
        XCTAssertTrue(gutter.rows.contains(where: { $0.number == 95 }), "Logical line 95 must be scrolled into view")
    }

    // MARK: - Cross-Note Navigation (Open Window & Not-Yet-Open Full Window)

    func testOpenSearchHitSwitchesNoteOpensClosedFullWindowAndRevealsMatch() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        var openWindowCalls = 0
        workspace.start(openWorkspace: { openWindowCalls += 1 }, openSettings: {})

        let first = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(first, to: "Active Note")
        workspace.library.edit(first, text: "1 + 1")

        let second = workspace.library.create()
        workspace.library.rename(second, to: "Đà Lạt Budget")
        let filler = (1...60).map { "line \($0) = \($0)" }.joined(separator: "\n")
        workspace.library.edit(second, text: "\(filler)\nPhòng khách sạn = 1.200.000 ₫\nTaxi = 150K")

        // Switch back to first note; full window is NOT open yet (no trackWindow called).
        workspace.library.select(first.id)
        XCTAssertEqual(workspace.library.selectedID, first.id)

        let hit = try XCTUnwrap(NoteSearchEngine.search(query: "khách sạn", in: workspace.library).hits.first)
        XCTAssertEqual(hit.noteID, second.id)
        XCTAssertEqual(hit.lineNumber, 61)

        let outcome = workspace.openSearchHit(hit)
        XCTAssertEqual(outcome, .opened(noteID: second.id, range: hit.documentRange))
        XCTAssertEqual(workspace.library.selectedID, second.id)
        XCTAssertEqual(openWindowCalls, 1, "Must open the full window when it is not open yet")
        XCTAssertEqual(workspace.pendingReveal, TallyWorkspace.EditorRevealRequest(noteID: second.id, range: hit.documentRange, showIndicator: true))

        // Simulate the full window opening and mounting the editor host for `second`.
        let services = try makeServices()
        let host = workspace.editorHost(for: second, services: services, surface: .workspace)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 360), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        workspace.trackWindow(window)
        host.setSelected(true)
        host.layoutSubtreeIfNeeded()
        workspace.applyPendingReveal(for: second.id, on: host)

        XCTAssertNil(workspace.pendingReveal)
        let textView = try XCTUnwrap(host.editor)
        XCTAssertEqual(textView.selectedRange(), hit.documentRange)
        XCTAssertEqual((textView.string as NSString).substring(with: textView.selectedRange()), "khách sạn")
        XCTAssertTrue(window.firstResponder === textView, "Full editor must receive focus")

        let editorView = try XCTUnwrap(textView.enclosingScrollView?.superview as? TallyEditorView)
        let gutter = try XCTUnwrap(editorView.subviews.compactMap { $0 as? LineNumberGutter }.first)
        XCTAssertEqual(gutter.caretLine, 61)
        XCTAssertTrue(gutter.rows.contains(where: { $0.number == 61 }))
    }

    func testTitleOnlyHitOpensNoteAtStart() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        workspace.start(openWorkspace: {}, openSettings: {})

        let first = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(first, to: "General")
        workspace.library.edit(first, text: "100")

        let second = workspace.library.create()
        workspace.library.rename(second, to: "Passport Checklist")
        workspace.library.edit(second, text: (1...40).map { "item \($0)" }.joined(separator: "\n"))
        workspace.library.select(first.id)

        let services = try makeServices()
        let host = workspace.editorHost(for: second, services: services, surface: .workspace)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 320), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        workspace.trackWindow(window)
        host.setSelected(true)
        host.layoutSubtreeIfNeeded()
        // Pre-scroll to the bottom to verify title-only hit scrolls back to the start.
        host.editor?.setSelectedRange(NSRange(location: second.text.utf16.count, length: 0))
        host.editor?.scrollRangeToVisible(NSRange(location: second.text.utf16.count, length: 0))

        let hit = try XCTUnwrap(NoteSearchEngine.search(query: "passport", in: workspace.library).hits.first)
        XCTAssertTrue(hit.isTitleOnly)

        let outcome = workspace.openSearchHit(hit)
        XCTAssertEqual(outcome, .opened(noteID: second.id, range: NSRange(location: 0, length: 0)))
        XCTAssertEqual(workspace.library.selectedID, second.id)
        XCTAssertEqual(host.editor?.selectedRange(), NSRange(location: 0, length: 0))
        XCTAssertTrue(window.firstResponder === host.editor)
    }

    // MARK: - Stale Hit Protection & Keyboard Navigation Model

    func testOpeningStaleHitAfterEditOrDeleteDoesNotJumpAndRefreshesModel() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        workspace.start(openWorkspace: {}, openSettings: {})

        let current = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(current, to: "Current")
        workspace.library.edit(current, text: "stay here")

        let target = workspace.library.create()
        workspace.library.rename(target, to: "Target")
        workspace.library.edit(target, text: "alpha = 10\nbeta = 20")
        workspace.library.select(current.id)

        let model = NoteSearchModel(workspace: workspace)
        model.query = "beta"
        model.refreshNow()
        let staleHit = try XCTUnwrap(model.selectedHit)
        XCTAssertEqual(staleHit.noteID, target.id)

        // Mutate the target note so the hit is stale.
        workspace.library.edit(target, text: "alpha = 10\ngamma = 20")

        XCTAssertFalse(model.open(staleHit))
        XCTAssertEqual(workspace.library.selectedID, current.id, "Must not jump on a stale hit")
        XCTAssertNil(workspace.pendingReveal)
        XCTAssertNotNil(model.staleNotice)
        XCTAssertTrue(model.results.hits.isEmpty, "Results must refresh after stale hit")

        // Also test deleted note protection.
        workspace.library.edit(target, text: "delta = 5")
        model.query = "delta"
        model.refreshNow()
        let deletedHit = try XCTUnwrap(model.selectedHit)
        XCTAssertTrue(workspace.library.delete(target.id))

        XCTAssertFalse(model.open(deletedHit))
        XCTAssertEqual(workspace.library.selectedID, current.id)
        XCTAssertNotNil(model.staleNotice)
        XCTAssertTrue(model.results.hits.isEmpty)
    }

    func testKeyboardSelectionMovementAndShortcutRecordingGuard() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        workspace.start(openWorkspace: {}, openSettings: {})

        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(note, to: "List")
        workspace.library.edit(note, text: "item one\nitem two\nitem three")

        let model = NoteSearchModel(workspace: workspace)
        model.query = "item"
        model.refreshNow()
        XCTAssertEqual(model.results.hits.count, 3)
        XCTAssertEqual(model.selectedHit?.lineNumber, 1)

        model.moveSelection(delta: 1)
        XCTAssertEqual(model.selectedHit?.lineNumber, 2)
        model.moveSelection(delta: 1)
        XCTAssertEqual(model.selectedHit?.lineNumber, 3)
        model.moveSelection(delta: 1) // clamps at end
        XCTAssertEqual(model.selectedHit?.lineNumber, 3)
        model.moveSelection(delta: -1)
        XCTAssertEqual(model.selectedHit?.lineNumber, 2)
        model.moveSelection(delta: -5) // clamps at start
        XCTAssertEqual(model.selectedHit?.lineNumber, 1)

        // ShowSearch must respect Settings shortcut recording.
        workspace.isRecordingShortcut = true
        workspace.showSearch()
        XCTAssertFalse(workspace.isSearchPresented)
        workspace.isRecordingShortcut = false
    }

    func testSearchInputFieldForwardsNavigationKeysAndRespectsIMEComposition() {
        var upCount = 0
        var downCount = 0
        var submitCount = 0
        var cancelCount = 0
        var query = ""

        let field = SearchInputField(
            text: Binding(get: { query }, set: { query = $0 }),
            placeholder: "Search",
            onMoveUp: { upCount += 1 },
            onMoveDown: { downCount += 1 },
            onSubmit: { submitCount += 1 },
            onCancel: { cancelCount += 1 }
        )
        let coordinator = field.makeCoordinator()
        let control = NSSearchField()
        let textView = NSTextView()

        XCTAssertTrue(coordinator.control(control, textView: textView, doCommandBy: #selector(NSResponder.moveDown(_:))))
        XCTAssertTrue(coordinator.control(control, textView: textView, doCommandBy: #selector(NSResponder.moveUp(_:))))
        XCTAssertTrue(coordinator.control(control, textView: textView, doCommandBy: #selector(NSResponder.insertNewline(_:))))
        XCTAssertTrue(coordinator.control(control, textView: textView, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        XCTAssertEqual([upCount, downCount, submitCount, cancelCount], [1, 1, 1, 1])

        // While Vietnamese IME is composing marked text, navigation/submit/cancel must pass through to IME.
        textView.setMarkedText("tie", selectedRange: NSRange(location: 3, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(textView.hasMarkedText())
        XCTAssertFalse(coordinator.control(control, textView: textView, doCommandBy: #selector(NSResponder.insertNewline(_:))))
        XCTAssertFalse(coordinator.control(control, textView: textView, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        XCTAssertFalse(coordinator.control(control, textView: textView, doCommandBy: #selector(NSResponder.moveDown(_:))))
        XCTAssertEqual([upCount, downCount, submitCount, cancelCount], [1, 1, 1, 1])
    }

    func testNativeSearchUISmokeRendersAcrossStatesAndThemes() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        let first = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(first, to: "Chuyến đi Đà Lạt")
        workspace.library.edit(first, text: "👩‍👩‍👧 Phòng khách sạn = 1.200.000 ₫\nĂn tối ở Đà Lạt = 350K\ncafe\u{0301} = 50K")

        let second = workspace.library.create()
        workspace.library.rename(second, to: "Passport Checklist")
        workspace.library.edit(second, text: "flight = 400 USD\ninsurance = 40 USD")

        let buttonHost = NSHostingView(rootView: NoteSearchButton(workspace: workspace))
        buttonHost.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(buttonHost.fittingSize.width, 16)
        XCTAssertLessThan(buttonHost.fittingSize.width, 200)

        for query in ["", "đà lạt", "passport", "café", "zzzz-missing"] {
            for theme in ColorTheme.allCases {
                let popoverHost = NSHostingView(rootView: NoteSearchPopover(workspace: workspace, theme: theme, initialQuery: query))
                popoverHost.layoutSubtreeIfNeeded()
                XCTAssertEqual(popoverHost.fittingSize.width, 416, accuracy: 2, "query=\(query) theme=\(theme)")
                XCTAssertGreaterThan(popoverHost.fittingSize.height, 120, "query=\(query) theme=\(theme)")
                XCTAssertLessThan(popoverHost.fittingSize.height, 460, "query=\(query) theme=\(theme)")
            }
        }

        // Verify highlight helper with UTF-16 emoji + NFD ranges.
        let sample = "👩‍👩‍👧 cafe\u{0301} 50K"
        let range = (sample as NSString).range(of: "cafe\u{0301}")
        let highlighted = NoteSearchHighlight.attributedText(
            sample,
            matchRange: range,
            baseFont: .system(size: 12),
            highlightFont: .system(size: 12, weight: .bold),
            isSelected: false
        )
        XCTAssertEqual(String(highlighted.characters), sample)
    }

    func testShowSearchFromClosedWindowOpensWindowThenPresentsPopover() {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        var openedWindow = false
        workspace.start(openWorkspace: { openedWindow = true }, openSettings: {})

        workspace.showSearch()
        XCTAssertTrue(openedWindow)
        XCTAssertFalse(workspace.isSearchPresented, "Popover waits until the window attaches")

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 400), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        workspace.trackWindow(window)
        RunLoop.main.run(until: .now.addingTimeInterval(0.05))
        XCTAssertTrue(workspace.isSearchPresented)
        window.orderOut(nil)
    }

    // MARK: - Review Finding (1): In-Flight Query Race on Return & Row Click

    func testReturnImmediatelyAfterQueryChangeHonorsLatestQueryNotOldHit() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        workspace.start(openWorkspace: {}, openSettings: {})

        let current = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(current, to: "Current")
        workspace.library.edit(current, text: "stay here")

        let alpha = workspace.library.create()
        workspace.library.rename(alpha, to: "Alpha Note")
        workspace.library.edit(alpha, text: "alpha = 10")

        let beta = workspace.library.create()
        workspace.library.rename(beta, to: "Beta Note")
        workspace.library.edit(beta, text: "beta = 20")

        workspace.library.select(current.id)

        var dismissCalls = 0
        let model = NoteSearchModel(workspace: workspace, onOpenSucceeded: { dismissCalls += 1 })
        model.query = "alpha"
        model.refreshNow()
        XCTAssertEqual(model.selectedHit?.noteID, alpha.id)

        // Change query and immediately press Return WITHOUT yielding the main actor.
        model.query = "beta"
        _ = model.openSelected()

        XCTAssertNotEqual(workspace.library.selectedID, alpha.id, "Return must never navigate to the old query's hit")
        XCTAssertEqual(dismissCalls, 0)

        waitUntil("deferred Return opens beta") {
            workspace.library.selectedID == beta.id && !model.isSearching
        }
        XCTAssertEqual(workspace.library.selectedID, beta.id)
        XCTAssertEqual(workspace.pendingReveal?.noteID, beta.id)
        XCTAssertEqual(model.results.query, "beta")
        XCTAssertEqual(dismissCalls, 1)
    }

    func testReturnImmediatelyAfterNoMatchQueryDoesNotOpenOldHit() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        workspace.start(openWorkspace: {}, openSettings: {})

        let current = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(current, to: "Current")
        workspace.library.edit(current, text: "stay here")

        let alpha = workspace.library.create()
        workspace.library.rename(alpha, to: "Alpha Note")
        workspace.library.edit(alpha, text: "alpha = 10")
        workspace.library.select(current.id)

        let model = NoteSearchModel(workspace: workspace)
        model.query = "alpha"
        model.refreshNow()
        XCTAssertEqual(model.selectedHit?.noteID, alpha.id)

        // Change to a non-matching query and immediately submit without yielding.
        model.query = "zzzz-no-match"
        let openedNow = model.openSelected()
        XCTAssertFalse(openedNow)
        XCTAssertEqual(workspace.library.selectedID, current.id)

        waitUntil("no-match search finishes") {
            !model.isSearching && model.results.query == "zzzz-no-match"
        }
        XCTAssertTrue(model.results.hits.isEmpty)
        XCTAssertEqual(workspace.library.selectedID, current.id)
        XCTAssertNil(workspace.pendingReveal)
    }

    func testClickingOldRowWhileNewQueryRunsCannotJumpToOldHit() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        workspace.start(openWorkspace: {}, openSettings: {})

        let current = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(current, to: "Current")
        workspace.library.edit(current, text: "stay here")

        let alpha = workspace.library.create()
        workspace.library.rename(alpha, to: "Alpha Note")
        workspace.library.edit(alpha, text: "alpha = 10")

        let beta = workspace.library.create()
        workspace.library.rename(beta, to: "Beta Note")
        workspace.library.edit(beta, text: "beta = 20")
        workspace.library.select(current.id)

        let model = NoteSearchModel(workspace: workspace)
        model.query = "alpha"
        model.refreshNow()
        let oldHit = try XCTUnwrap(model.selectedHit)

        // Change query without yielding, then simulate clicking the previously rendered old row.
        model.query = "beta"
        XCTAssertFalse(model.open(oldHit), "Old row click must be rejected once query changed")
        XCTAssertEqual(workspace.library.selectedID, current.id)
        XCTAssertNil(workspace.pendingReveal)
    }

    func testPendingSubmitCancelsOnDismissAndOnSubsequentEdit() throws {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        workspace.start(openWorkspace: {}, openSettings: {})

        let current = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(current, to: "Current")
        workspace.library.edit(current, text: "stay here")

        let beta = workspace.library.create()
        workspace.library.rename(beta, to: "Beta Note")
        workspace.library.edit(beta, text: "beta = 20")

        let gamma = workspace.library.create()
        workspace.library.rename(gamma, to: "Gamma Note")
        workspace.library.edit(gamma, text: "gamma = 30")
        workspace.library.select(current.id)

        // Dismiss cancels pending navigation.
        let dismissModel = NoteSearchModel(workspace: workspace)
        dismissModel.query = "beta"
        _ = dismissModel.openSelected()
        dismissModel.cancel()
        RunLoop.main.run(until: .now.addingTimeInterval(0.1))
        XCTAssertEqual(workspace.library.selectedID, current.id)
        XCTAssertNil(workspace.pendingReveal)

        // Subsequent edit cancels earlier pending navigation.
        let editModel = NoteSearchModel(workspace: workspace)
        editModel.query = "beta"
        _ = editModel.openSelected()
        editModel.query = "gamma"
        waitUntil("subsequent edit search settles") {
            !editModel.isSearching && editModel.results.query == "gamma"
        }
        XCTAssertEqual(workspace.library.selectedID, current.id, "Pending submit from 'beta' must be cancelled by typing 'gamma'")
        XCTAssertNil(workspace.pendingReveal)
    }

    // MARK: - Review Finding (2): showSearch on Hidden/Miniaturized Windows & Leak Prevention

    func testShowSearchReopensTrackedOrderedOutWindowWithoutReattaching() {
        let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
        workspace.start(openWorkspace: {}, openSettings: {})

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        workspace.trackWindow(window)

        // Hide the tracked window via orderOut (as GlobalHotKey toggleWindow does).
        window.orderOut(nil)
        XCTAssertFalse(window.isVisible)

        // Trigger search WITHOUT calling trackWindow again.
        workspace.showSearch()
        waitUntil("search popover presents on ordered-out window") {
            workspace.isSearchPresented
        }
        XCTAssertTrue(window.isVisible)
        XCTAssertTrue(workspace.isSearchPresented)
        window.orderOut(nil)
    }

    func testShowSearchReopensTrackedMiniaturizedWindowSyncAndAsyncWithoutReattaching() {
        // 1. Synchronous deminiaturize.
        do {
            let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
            workspace.start(openWorkspace: {}, openSettings: {})

            let window = SimulatedMiniaturizeWindow(asyncDeminiaturize: false)
            window.makeKeyAndOrderFront(nil)
            workspace.trackWindow(window)
            window.simulateMiniaturize()
            XCTAssertTrue(window.isMiniaturized)

            workspace.showSearch()
            waitUntil("search presents after sync deminiaturize") {
                workspace.isSearchPresented
            }
            XCTAssertEqual(window.deminiaturizeCalls, 1)
            XCTAssertFalse(window.isMiniaturized)
            XCTAssertTrue(window.isVisible)
            window.orderOut(nil)
        }

        // 2. Asynchronous deminiaturize (completes on didDeminiaturizeNotification).
        do {
            let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
            workspace.start(openWorkspace: {}, openSettings: {})

            let window = SimulatedMiniaturizeWindow(asyncDeminiaturize: true)
            window.makeKeyAndOrderFront(nil)
            workspace.trackWindow(window)
            window.simulateMiniaturize()
            XCTAssertTrue(window.isMiniaturized)

            workspace.showSearch()
            RunLoop.main.run(until: .now.addingTimeInterval(0.05))
            XCTAssertEqual(window.deminiaturizeCalls, 1)
            XCTAssertFalse(workspace.isSearchPresented, "Must wait until deminiaturize finishes")

            window.finishAsyncDeminiaturize()
            waitUntil("search presents after async deminiaturize notification") {
                workspace.isSearchPresented
            }
            XCTAssertFalse(window.isMiniaturized)
            XCTAssertTrue(window.isVisible)
            window.orderOut(nil)
        }
    }

    func testPendingSearchDoesNotLeakToLaterUnrelatedWindow() {
        // Case A: Closing window before delayed presentation fires must not leak to a later window.
        do {
            let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
            workspace.start(openWorkspace: {}, openSettings: {})

            let first = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
            first.isReleasedWhenClosed = false
            first.makeKeyAndOrderFront(nil)
            workspace.trackWindow(first)
            first.orderOut(nil)

            workspace.showSearch()
            workspace.closedWindow(first)
            first.orderOut(nil)

            let unrelated = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
            unrelated.isReleasedWhenClosed = false
            unrelated.makeKeyAndOrderFront(nil)
            workspace.trackWindow(unrelated)
            RunLoop.main.run(until: .now.addingTimeInterval(0.08))

            XCTAssertFalse(workspace.isSearchPresented, "Pending search from closed window must not leak to an unrelated window")
            unrelated.orderOut(nil)
        }

        // Case B: Truly closed showSearch followed by unrelated showWindow before trackWindow must not leak.
        do {
            let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
            workspace.start(openWorkspace: {}, openSettings: {})

            workspace.showSearch()
            workspace.showWindow()

            let laterWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
            laterWindow.isReleasedWhenClosed = false
            laterWindow.makeKeyAndOrderFront(nil)
            workspace.trackWindow(laterWindow)
            RunLoop.main.run(until: .now.addingTimeInterval(0.08))

            XCTAssertFalse(workspace.isSearchPresented, "Competing showWindow must clear earlier pending search")
            laterWindow.orderOut(nil)
        }

        // Case C: Async deminiaturize cancelled by showSettings before completion must not leak.
        do {
            let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
            workspace.start(openWorkspace: {}, openSettings: {})

            let window = SimulatedMiniaturizeWindow(asyncDeminiaturize: true)
            window.makeKeyAndOrderFront(nil)
            workspace.trackWindow(window)
            window.simulateMiniaturize()

            workspace.showSearch()
            workspace.showSettings()
            window.finishAsyncDeminiaturize()
            RunLoop.main.run(until: .now.addingTimeInterval(0.08))

            XCTAssertFalse(workspace.isSearchPresented, "Cancelled deminiaturize must not pop open search later")
            window.orderOut(nil)
        }
    }

    func testQuickPanelShiftCommandFOpensSearchAcrossAllWindowStates() throws {
        func sendShiftCommandF(to panel: QuickPanel) throws -> Bool {
            let event = try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: [.command, .shift],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber,
                context: nil,
                characters: "F",
                charactersIgnoringModifiers: "F",
                isARepeat: false,
                keyCode: 3
            ))
            return panel.performKeyEquivalent(with: event)
        }

        // 1. Visible tracked window.
        do {
            let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
            workspace.start(openWorkspace: {}, openSettings: {})
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.makeKeyAndOrderFront(nil)
            workspace.trackWindow(window)

            let panel = QuickPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.workspace = workspace
            XCTAssertTrue(try sendShiftCommandF(to: panel))
            waitUntil("quick panel opens search on visible window") { workspace.isSearchPresented }
            window.orderOut(nil)
        }

        // 2. Tracked ordered-out window (via toggleWindow, without reattaching).
        do {
            let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
            workspace.start(openWorkspace: {}, openSettings: {})
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.makeKeyAndOrderFront(nil)
            workspace.trackWindow(window)
            workspace.isSearchPresented = true
            workspace.toggleWindow()
            XCTAssertFalse(window.isVisible)
            XCTAssertFalse(workspace.isSearchPresented)

            let panel = QuickPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.workspace = workspace
            XCTAssertTrue(try sendShiftCommandF(to: panel))
            waitUntil("quick panel opens search on ordered-out window") { workspace.isSearchPresented }
            XCTAssertTrue(window.isVisible)
            window.orderOut(nil)
        }

        // 3. Tracked miniaturized window (async deminiaturize, without reattaching).
        do {
            let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
            workspace.start(openWorkspace: {}, openSettings: {})
            let window = SimulatedMiniaturizeWindow(asyncDeminiaturize: true)
            window.makeKeyAndOrderFront(nil)
            workspace.trackWindow(window)
            window.simulateMiniaturize()

            let panel = QuickPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.workspace = workspace
            XCTAssertTrue(try sendShiftCommandF(to: panel))
            window.finishAsyncDeminiaturize()
            waitUntil("quick panel opens search on miniaturized window") { workspace.isSearchPresented }
            XCTAssertTrue(window.isVisible)
            window.orderOut(nil)
        }

        // 4. Truly closed window.
        do {
            let workspace = TallyWorkspace(root: root, defaults: defaults, showsMenuBarItem: false)
            let reopened = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
            reopened.isReleasedWhenClosed = false
            workspace.start(openWorkspace: {
                reopened.makeKeyAndOrderFront(nil)
                workspace.trackWindow(reopened)
            }, openSettings: {})

            let panel = QuickPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.workspace = workspace
            XCTAssertTrue(try sendShiftCommandF(to: panel))
            waitUntil("quick panel opens search on newly opened window") { workspace.isSearchPresented }
            XCTAssertTrue(reopened.isVisible)
            reopened.orderOut(nil)
        }
    }

    private func waitUntil(
        _ description: String,
        timeout: TimeInterval = 2,
        file: StaticString = #filePath,
        line: UInt = #line,
        condition: () -> Bool
    ) {
        let deadline = Date.now.addingTimeInterval(timeout)
        while !condition(), Date.now < deadline {
            RunLoop.main.run(until: .now.addingTimeInterval(0.01))
        }
        XCTAssertTrue(condition(), "Timed out waiting for \(description)", file: file, line: line)
    }

    private func makeServices() throws -> TallyEditor.Services {
        let rates = CurrencyRateService(cacheURL: root.appending(path: "exchange-rates.json"))
        let loaded = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var bundled: ExchangeRateSnapshot?
        Task.detached {
            bundled = await rates.snapshot()
            loaded.signal()
        }
        loaded.wait()
        let snapshot = try XCTUnwrap(bundled)
        return TallyServices.make(snapshot: snapshot, precision: 6, numberLocale: Locale(identifier: "vi_VN"))
    }
}

@MainActor
private final class SimulatedMiniaturizeWindow: NSWindow {
    private let asyncDeminiaturize: Bool
    private var simulatedMiniaturized = false
    private(set) var deminiaturizeCalls = 0

    init(asyncDeminiaturize: Bool) {
        self.asyncDeminiaturize = asyncDeminiaturize
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 700, height: 400),
            styleMask: [.titled, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        isReleasedWhenClosed = false
    }

    override var isMiniaturized: Bool {
        simulatedMiniaturized
    }

    func simulateMiniaturize() {
        simulatedMiniaturized = true
        orderOut(nil)
    }

    override func deminiaturize(_ sender: Any?) {
        deminiaturizeCalls += 1
        if !asyncDeminiaturize {
            simulatedMiniaturized = false
            makeKeyAndOrderFront(nil)
        }
    }

    func finishAsyncDeminiaturize() {
        simulatedMiniaturized = false
        makeKeyAndOrderFront(nil)
        NotificationCenter.default.post(name: NSWindow.didDeminiaturizeNotification, object: self)
    }
}
