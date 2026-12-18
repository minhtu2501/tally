import AppKit
import TallyEngine
import XCTest

/// Clicking a result to reuse it, and references that follow their lines, in the app's own two editors
/// over one note. Everything lives in a temporary folder; the notes on this Mac are never opened.
@MainActor
final class LineReferenceEditingTests: XCTestCase {
    // MARK: Clicking a result

    func testClickInsertsALiveReferenceAtTheCaret() throws {
        let app = try SharedNote("10 / 3\n200\n3 * ")
        app.main.caret(at: app.length)
        app.main.click("200")
        XCTAssertEqual(app.text, "10 / 3\n200\n3 * line2")
        XCTAssertEqual(app.main.results, ["3,33", "200", "600"])
        XCTAssertTrue(app.main.window.firstResponder === app.main.textView)

        // The source changes, and so does every line that depends on it, including chains.
        app.main.type("\nline3 / 2")
        app.main.replace("200", with: "50")
        XCTAssertEqual(app.main.results, ["3,33", "50", "150", "75"])
        XCTAssertEqual(app.quick.settled().textView.string, app.text)
        XCTAssertEqual(app.quick.results, ["3,33", "50", "150", "75"])
    }

    func testSpacingAndSelection() throws {
        for (before, after) in [
            ("8\n2 *|", "8\n2 * line1|"), ("8\n2 * |", "8\n2 * line1|"), ("8\n(|)", "8\n(line1|)"), ("8\n|* 2", "8\nline1 |* 2"),
            ("8\n| * 2", "8\nline1| * 2"), ("8\n3 +|+ 5", "8\n3 + line1 |+ 5"), ("8\n|", "8\nline1|"), ("8\nCafe:|", "8\nCafe: line1|"),
            ("8\n2 * «999» + 1", "8\n2 * line1| + 1"), ("8\n«5\n6»", "8\nline1|"),
        ] {
            let app = try SharedNote(before.filter { !"|«»".contains($0) })
            app.main.select(marked: before)
            app.main.click("8")
            XCTAssertEqual(app.main.marked, after, before)
        }
    }

    func testClickingTheCaretsOwnResultOpensALineBelow() throws {
        let app = try SharedNote("5\n100 + 1\nline2 * 2")
        app.main.caret(at: 4)
        app.main.click("101")
        XCTAssertEqual(app.main.marked, "5\n100 + 1\nline2|\nline2 * 2")
        app.undo()
        XCTAssertEqual(app.text, "5\n100 + 1\nline2 * 2")
    }

    func testClickingAResultBelowTheCaretExplains() throws {
        let app = try SharedNote("5\n\n100")
        app.main.caret(at: 0)
        app.main.click("100")
        XCTAssertEqual(app.text, "5\n\n100")
        let notice = try XCTUnwrap(app.main.view.subviews.compactMap { $0 as? EditorNotice }.first)
        XCTAssertFalse(notice.isHidden)
        XCTAssertEqual(notice.message, "Results can be reused on the lines below them.")
        XCTAssertTrue(app.main.view.bounds.contains(notice.frame))
        app.main.caret(at: 2)
        app.main.click("5")
        XCTAssertEqual(app.text, "5\nline1\n100")
        XCTAssertTrue(notice.isHidden)
    }

    func testAUserVariableWithTheSameNameIsAvoided() throws {
        let app = try SharedNote("8\nline1 = 3\n")
        app.main.caret(at: app.length)
        app.main.click("8")
        XCTAssertEqual(app.text, "8\nline1 = 3\nline01")
        XCTAssertEqual(app.main.results, ["8", "3", "8"])
    }

    func testCommandClickAndMenuCopyWithoutEditing() throws {
        let app = try SharedNote("1.250.000 vnd\n")
        app.main.caret(at: app.length)
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        app.main.view.pasteboard = pasteboard
        let button = try XCTUnwrap(app.main.buttons.first)
        for copy in [{ app.main.click("1.250.000 ₫", command: true) }, { _ = self.perform("Copy Result", on: button) }] {
            pasteboard.clearContents()
            copy()
            XCTAssertEqual(pasteboard.string(forType: .string), "1.250.000 ₫")
            XCTAssertEqual(app.text, "1.250.000 vnd\n")
            XCTAssertEqual(app.main.view.subviews.compactMap { $0 as? EditorNotice }.first?.message, "Copied")
        }
        XCTAssertEqual(button.menu?.items.map(\.title), ["Copy Result", "Insert Reference"])
        XCTAssertTrue(perform("Insert Reference", on: button))
        XCTAssertEqual(app.text, "1.250.000 vnd\nline1")
    }

    func testTooltipsAndAccessibility() throws {
        let app = try SharedNote("5\n")
        app.main.caret(at: 2)
        let button = try XCTUnwrap(app.main.buttons.first)
        XCTAssertEqual(button.toolTip, "Click to reuse on a line below. ⌘-click to copy 5")
        XCTAssertEqual(button.accessibilityLabel(), "Result, 5")
        let actions = try XCTUnwrap(button.accessibilityCustomActions())
        XCTAssertEqual(actions.map(\.name), ["Insert Reference", "Copy Result"])
        XCTAssertEqual(actions[0].handler?(), true)
        XCTAssertEqual(app.text, "5\nline1")
        button.performClick(nil)
        XCTAssertEqual(app.text, "5\nline1 line1")
    }

    /// Where the text view really has tooltips. NSTextView also manages tooltips, so ours must survive its edits.
    func testReferenceTooltipsCoverTheReferences() throws {
        let app = try SharedNote("100\nline1 * 2\nline9")
        func check(_ surface: SharedNote.Surface, _ names: [String], line: UInt = #line) throws {
            surface.settled()
            let text = surface.textView, layout = try XCTUnwrap(text.layoutManager), container = try XCTUnwrap(text.textContainer)
            let expected = names.map { name in
                let glyphs = layout.glyphRange(forCharacterRange: (text.string as NSString).range(of: name), actualCharacterRange: nil)
                return layout.boundingRect(forGlyphRange: glyphs, in: container)
                    .offsetBy(dx: text.textContainerOrigin.x, dy: text.textContainerOrigin.y)
            }
            let actual = text.trackingAreas.filter { $0.owner.map { "\(type(of: $0))".contains("ToolTip") } == true }.map(\.rect)
            XCTAssertEqual(actual.sorted { $0.minY < $1.minY }, expected, line: line)
        }
        try check(app.main, ["line1", "line9"])
        XCTAssertEqual(try app.main.presentation(of: app.text).references.map(\.help), ["Line 1: 100", "Results can be reused on the lines below them."])

        app.main.caret(at: app.length)
        app.main.type("\n7")
        try check(app.main, ["line1", "line9"])
        app.main.caret(at: 0)
        app.main.textView.insertNewline(nil)
        try check(app.main, ["line2", "line9"])
        try check(app.quick, ["line2", "line9"])
        app.main.window.setContentSize(NSSize(width: 900, height: 500))
        try check(app.main, ["line2", "line9"])
    }

    /// The menu a Control-click opens, with the state it has when it opens.
    func testResultContextMenu() throws {
        let app = try SharedNote("100\n250 * 2\n")
        app.main.caret(at: app.length)
        let button = try XCTUnwrap(app.main.buttons.first { $0.title == "500" })
        let event = try XCTUnwrap(NSEvent.mouseEvent(
            with: .rightMouseDown, location: button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil),
            modifierFlags: [], timestamp: 0, windowNumber: app.main.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
        let frame = try XCTUnwrap(app.main.window.contentView?.superview)
        XCTAssertTrue(frame.hitTest(event.locationInWindow) === button)
        let menu = try XCTUnwrap(button.menu(for: event))
        menu.update()
        XCTAssertEqual(menu.items.map(\.title), ["Copy Result", "Insert Reference"])
        XCTAssertEqual(menu.items.map(\.isEnabled), [true, true])
        // The button keeps its menu when lines move, and the menu follows the button.
        app.main.caret(at: 0)
        app.main.textView.insertNewline(nil)
        app.main.caret(at: app.length)
        menu.performActionForItem(at: 1)
        XCTAssertEqual(app.text, "\n100\n250 * 2\nline3")
    }

    func testQuickNotepadShowsEditsFromTheFullWindow() throws {
        let app = try SharedNote("10\nline1 * 2\n")
        app.quick.caret(at: app.length)
        app.quick.click("20")
        XCTAssertEqual(app.main.results, ["10", "20", "20"])

        // The source changes and moves in the full window; the quick notepad follows, caret included.
        app.main.replace("10", with: "45")
        app.main.caret(at: 0)
        app.main.textView.insertNewline(nil)
        XCTAssertEqual(app.quick.results, ["45", "90", "90"])
        XCTAssertEqual(app.quick.marked, "\n45\nline2 * 2\nline3|")
        XCTAssertEqual(app.quick.colors(app.quick.view), app.main.colors(app.main.view))

        app.quick.type(" / 3")
        XCTAssertEqual(app.main.results, ["45", "90", "30"])
    }

    private func perform(_ title: String, on button: NSButton) -> Bool {
        guard let menu = button.menu, let index = menu.items.firstIndex(where: { $0.title == title }) else { return false }
        menu.performActionForItem(at: index)
        return true
    }

    // MARK: Renumbering and undo

    func testReturnAboveTheSourceRenumbersInOneUndoStep() throws {
        let note = "1\n100\nline2 * 2\nline3 + line1"
        let app = try SharedNote(note)
        app.main.caret(at: 0)
        app.main.textView.insertNewline(nil)
        XCTAssertEqual(app.main.marked, "\n|1\n100\nline3 * 2\nline4 + line2")
        XCTAssertEqual(app.quick.textView.string, app.text)
        XCTAssertEqual(app.main.results, ["1", "100", "200", "201"])

        app.undo()
        XCTAssertEqual(app.main.marked, "|" + note)
        XCTAssertEqual(app.quick.textView.string, note)
        XCTAssertFalse(app.note.undoManager.canUndo, "The renumbering must not be a step of its own")
        app.redo()
        XCTAssertEqual(app.main.marked, "\n|1\n100\nline3 * 2\nline4 + line2")
        app.undo()
        XCTAssertEqual(app.text, note)
        XCTAssertEqual(app.main.results, ["1", "100", "200", "201"])
    }

    func testReturnAtTheEndsOfTheSource() throws {
        let app = try SharedNote("1\n100\nline2 * 2")
        app.main.caret(at: 5)
        app.main.textView.insertNewline(nil)
        XCTAssertEqual(app.main.marked, "1\n100\n|\nline2 * 2")
        app.undo()
        XCTAssertEqual(app.main.marked, "1\n100|\nline2 * 2")
        app.main.caret(at: 2)
        app.main.textView.insertNewline(nil)
        XCTAssertEqual(app.main.marked, "1\n\n|100\nline3 * 2")
        app.main.textView.deleteBackward(nil)
        XCTAssertEqual(app.main.marked, "1\n|100\nline2 * 2")
        app.undo()
        XCTAssertEqual(app.main.marked, "1\n\n|100\nline3 * 2")
    }

    func testDeletingTheSourceAndUndo() throws {
        let note = "5\n100\n7\nline2 * 2\nline4 + 1\nline3"
        let app = try SharedNote(note)
        app.main.textView.setSelectedRange(NSRange(location: 2, length: 4))
        app.main.textView.deleteBackward(nil)
        XCTAssertEqual(app.text, "5\n7\nline0 * 2\nline3 + 1\nline2")
        XCTAssertEqual(app.main.results, ["5", "7", "7"])
        let presentation = try app.main.presentation(of: app.text)
        XCTAssertEqual(presentation.references.map(\.help), ["The line this used was deleted.", "Line 3 has no result.", "Line 2: 7"])
        XCTAssertEqual(presentation.explanations.map(\.text), ["The line this used was deleted.", "Line 3 has no result."])
        app.undo()
        XCTAssertEqual(app.text, note)
        XCTAssertEqual(app.main.results, ["5", "100", "7", "200", "201", "7"])
    }

    func testDeletingALineLeavesNoStaleResult() throws {
        let app = try SharedNote("5\n100\n7")
        app.main.textView.setSelectedRange(NSRange(location: 2, length: 4))
        app.main.textView.deleteBackward(nil)
        app.main.view.layoutSubtreeIfNeeded()
        XCTAssertEqual(app.main.currentResults, ["5", "7"])
        XCTAssertEqual(app.main.results, ["5", "7"])
    }

    func testPastingAndJoiningSeveralLines() throws {
        let app = try SharedNote((1...8).map(String.init).joined(separator: "\n") + "\nline8 x 2")
        app.main.caret(at: 0)
        app.main.type("a\nb\nc\n")
        XCTAssertTrue(app.text.hasSuffix("\n8\nline11 x 2"))
        XCTAssertEqual(app.main.textView.selectedRange().location, 6)
        app.main.textView.setSelectedRange(NSRange(location: 1, length: 4))
        app.main.textView.deleteBackward(nil)
        XCTAssertTrue(app.text.hasPrefix("a\n1\n2"))
        XCTAssertTrue(app.text.hasSuffix("\n8\nline9 x 2"))
        app.undo()
        app.undo()
        XCTAssertTrue(app.text.hasSuffix("\n8\nline8 x 2"))
        app.redo()
        app.redo()
        XCTAssertTrue(app.text.hasSuffix("\n8\nline9 x 2"))
        XCTAssertEqual(app.main.results.last, "16")
    }

    func testTheCaretStaysWhenNumbersBeforeItGrow() throws {
        // The caret's own line refers to a line that a paste in front of it moves from 9 to 10.
        let app = try SharedNote("\n\n\n\n\n\n\n\n7\nline9 + 1")
        app.quick.caret(at: app.length)
        app.main.caret(at: 0)
        app.main.textView.insertNewline(nil)
        XCTAssertTrue(app.text.hasSuffix("\nline10 + 1"))
        XCTAssertEqual(app.quick.textView.selectedRange().location, app.length)
        app.undo()
        XCTAssertEqual(app.quick.textView.selectedRange().location, app.length)
    }

    func testBothWindowsShareReferencesAndUndo() throws {
        let app = try SharedNote("1\n100\nline2 * 2")
        app.main.caret(at: 0)
        app.main.textView.insertNewline(nil)
        app.quick.settled().caret(at: 3)
        app.quick.textView.insertNewline(nil)
        XCTAssertEqual(app.text, "\n1\n\n100\nline4 * 2")
        app.quick.caret(at: app.length)
        app.quick.click("100")
        XCTAssertEqual(app.text, "\n1\n\n100\nline4 * 2 line4")
        for expected in ["\n1\n\n100\nline4 * 2", "\n1\n100\nline3 * 2", "1\n100\nline2 * 2"] {
            app.undo()
            XCTAssertEqual(app.text, expected)
            XCTAssertEqual(app.main.textView.string, expected)
            XCTAssertEqual(app.quick.textView.string, expected)
        }
        for _ in 0..<3 { app.redo() }
        XCTAssertEqual(app.text, "\n1\n\n100\nline4 * 2 line4")
        XCTAssertEqual(app.main.textView.string, app.text)
    }

    func testTheNoteFileKeepsPlainTextReferences() throws {
        let app = try SharedNote("1\n100\nline2 * 2")
        app.main.caret(at: 0)
        app.main.textView.insertNewline(nil)
        let restored = NoteLibrary(root: app.root, defaults: app.defaults)
        XCTAssertEqual(restored.selected?.text, "\n1\n100\nline3 * 2")
    }

    func testNativeTextViewUndoAlsoRestoresReferences() throws {
        let view = TallyEditorView(), coordinator = TallyEditor.Coordinator()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 300), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        coordinator.view = view
        view.textView.delegate = coordinator
        view.replaceDocument(with: "1\n100\nline2 * 2")
        view.textView.setSelectedRange(NSRange(location: 0, length: 0))
        view.textView.insertNewline(nil)
        XCTAssertEqual(view.textView.string, "\n1\n100\nline3 * 2")
        view.textView.undoManager?.undo()
        XCTAssertEqual(view.textView.string, "1\n100\nline2 * 2")
        view.textView.undoManager?.redo()
        XCTAssertEqual(view.textView.string, "\n1\n100\nline3 * 2")
    }

    // MARK: Input methods

    func testNothingIsRewrittenWhileComposing() throws {
        let note = "1\n2\n100\nline3 * 2"
        let app = try SharedNote(note)
        let text = app.main.textView
        // Telex composes over a selection that covers two lines.
        text.setSelectedRange(NSRange(location: 0, length: 4))
        text.setMarkedText("a", selectedRange: NSRange(location: 1, length: 0), replacementRange: text.selectedRange())
        XCTAssertTrue(text.hasMarkedText())
        XCTAssertEqual(text.string, "a100\nline3 * 2")
        text.setMarkedText("ă", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertEqual(text.string, "ă100\nline3 * 2", "The text must not change under the input method")
        XCTAssertTrue(text.hasMarkedText())
        XCTAssertEqual(app.text, note, "A stale reference must not be saved")
        app.main.settled()
        XCTAssertTrue(text.hasMarkedText())

        text.insertText("ăn ", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertEqual(text.string, "ăn 100\nline1 * 2")
        XCTAssertEqual(app.text, text.string)
        app.undo()
        XCTAssertEqual(app.text, note)
        XCTAssertEqual(text.string, note)
    }

    func testACompositionEndedByLeavingIsSaved() throws {
        let app = try SharedNote("1\n2\n100\nline3 * 2")
        let text = app.main.textView
        text.setMarkedText("5\n", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: 0, length: 0))
        XCTAssertEqual(text.string, "5\n1\n2\n100\nline3 * 2")
        text.unmarkText()
        app.main.caret(at: 1)
        app.main.settled()
        XCTAssertEqual(app.text, "5\n1\n2\n100\nline4 * 2")
        XCTAssertEqual(text.string, app.text)
        XCTAssertEqual(app.main.results.last, "200")
    }

    func testTypingVietnameseBesideReferences() throws {
        let app = try SharedNote("100\nline1 * 2\n")
        let text = app.main.textView
        app.main.caret(at: app.length)
        for step in ["a", "ă", "ăn"] {
            text.setMarkedText(step, selectedRange: NSRange(location: step.utf16.count, length: 0),
                               replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        text.insertText("ăn", replacementRange: NSRange(location: NSNotFound, length: 0))
        app.main.click("200")
        XCTAssertEqual(app.text, "100\nline1 * 2\năn line2")
    }

    // MARK: Looks

    func testReferencesAreColoredAndUnderlinedInEveryTheme() throws {
        let app = try SharedNote("100 #an\nprice = line1 * 2")
        let layout = try XCTUnwrap(app.main.textView.layoutManager)
        for theme in ColorTheme.allCases {
            app.main.view.setTheme(theme)
            let attributes = layout.temporaryAttributes(atCharacterIndex: 18, effectiveRange: nil)
            XCTAssertEqual(attributes[.foregroundColor] as? NSColor, theme.palette.keyword)
            XCTAssertEqual(attributes[.underlineStyle] as? Int, NSUnderlineStyle.single.rawValue)
            XCTAssertNil(layout.temporaryAttributes(atCharacterIndex: 10, effectiveRange: nil)[.underlineStyle])
            let tag = layout.temporaryAttributes(atCharacterIndex: 5, effectiveRange: nil)
            XCTAssertEqual(tag[.foregroundColor] as? NSColor, theme.palette.unit)
        }
    }

    func testRenumberingKeepsColorsAndResultsInTheFirstFrame() throws {
        let app = try SharedNote("1\n100\nline2 * 2\n5 + 5")
        let before = app.main.buttons
        app.main.caret(at: 0)
        app.main.textView.insertNewline(nil)
        app.main.view.layoutSubtreeIfNeeded()
        // Before any evaluation has run.
        let layout = try XCTUnwrap(app.main.textView.layoutManager)
        XCTAssertEqual(app.main.currentResults, ["1", "100", "200", "10"])
        XCTAssertEqual(Set(app.main.buttons), Set(before))
        let reference = (app.text as NSString).range(of: "line3")
        for index in reference.location..<NSMaxRange(reference) {
            XCTAssertEqual(layout.temporaryAttributes(atCharacterIndex: index, effectiveRange: nil)[.foregroundColor] as? NSColor,
                           ColorTheme.standard.palette.keyword)
        }
    }

    /// Edits that once left wrong colors until the line was edited again.
    func testEditsThatLeftWrongColors() throws {
        for (note, range, inserted) in [
            // The rest of a split line kept its old color, here of a comment.
            ("5\n// mua hai hop", NSRange(location: 8, length: 0), "\n"),
            // Typing over a character with the same one took its color away.
            ("5\n12 + 3\n4", NSRange(location: 2, length: 1), "1"),
            // The evaluation found nothing new to show, so the edited word kept its old color.
            ("5\nmuahai", NSRange(location: 5, length: 0), " "),
        ] {
            let app = try SharedNote(note)
            app.main.textView.setSelectedRange(range)
            app.main.type(inserted)
            app.main.settled()
            try assertColorsMatchAFreshEditor(app.main.view, in: app, "after typing \(inserted.debugDescription)")
        }
    }

    /// Coloring only what changed must look the same as coloring the whole note.
    func testPartialColoringMatchesAFreshEditor() throws {
        for seed in [UInt64(50), 1, 2] {
            let app = try SharedNote(RandomEdits.note)
            var edits = RandomEdits(seed: seed)
            for step in 0..<60 {
                edits.edit(app.main.textView)
                if step % 3 == 0 { app.main.settled() }
            }
            app.main.settled()
            try assertColorsMatchAFreshEditor(app.main.view, in: app, edits.description)
            XCTAssertEqual(app.quick.settled().textView.string, app.text)
        }
    }

    /// The same for many more edits, with every evaluation finishing at once.
    func testPartialColoringMatchesAFreshEditorForManySeeds() throws {
        let app = try SharedNote("")
        for seed in UInt64(1)...(UInt64(ProcessInfo.processInfo.environment["SEEDS"] ?? "") ?? 100) {
            try autoreleasepool {
                let view = TallyEditorView(), coordinator = TallyEditor.Coordinator()
                coordinator.view = view
                view.textView.delegate = coordinator
                view.frame = NSRect(x: 0, y: 0, width: 640, height: 360)
                view.setFont(.monospacedSystemFont(ofSize: 15, weight: .regular))
                view.replaceDocument(with: RandomEdits.note)
                view.show(try app.main.presentation(of: RandomEdits.note))
                var edits = RandomEdits(seed: seed)
                for step in 0..<60 {
                    edits.edit(view.textView)
                    if step % 3 == 0 || step == 59 {
                        view.show(try app.main.presentation(of: view.textView.string))
                        view.layoutSubtreeIfNeeded()
                        guard try assertColorsMatchAFreshEditor(view, in: app, edits.description) else { break }
                    }
                }
            }
        }
    }

    @discardableResult
    private func assertColorsMatchAFreshEditor(
        _ view: TallyEditorView, in app: SharedNote, _ edits: String, file: StaticString = #filePath, line: UInt = #line
    ) throws -> Bool {
        let text = view.textView.string
        let fresh = TallyEditorView()
        fresh.replaceDocument(with: text)
        fresh.show(try app.main.presentation(of: text))
        let actual = app.main.colors(view), expected = app.main.colors(fresh)
        guard actual != expected else { return true }
        let wrong = zip(actual, expected).enumerated().filter { $1.0 != $1.1 }.map { "\($0): \($1.0), not \($1.1)" }
        XCTFail("""
            Wrong colors \(edits)
            Text: \(text.debugDescription)
            At \(wrong.joined(separator: "; "))
            """, file: file, line: line)
        return false
    }
}

/// Typing and deleting at random places. The same seed always makes the same edits.
@MainActor
private struct RandomEdits {
    static let note = "a = 5 #x\n123456 + 1\nGhi chú: 5 km\nline2 * a\n2 + 2\nline4"
    private static let pieces = ["\n", "1", " ", "x", "line1 ", "#an", "// ", "é", ":", "+"]

    private let seed: UInt64
    /// Every edit so far, as the replaced range and the new text.
    private var log: [String] = []
    private var generator: SplitMix64

    var description: String { "with seed \(seed) after \(log.count) edits: \(log.joined(separator: ", "))" }

    init(seed: UInt64) {
        self.seed = seed
        generator = SplitMix64(state: seed)
    }

    mutating func edit(_ view: NSTextView) {
        let text = view.string as NSString
        let location = Int.random(in: 0...text.length, using: &generator)
        let length = Bool.random(using: &generator) ? 0 : min(text.length - location, Int.random(in: 0...3, using: &generator))
        var range = text.rangeOfComposedCharacterSequences(for: NSRange(location: location, length: length))
        if length == 0 { range.length = 0 }
        let piece = Self.pieces.randomElement(using: &generator)!
        log.append("\(range.location)+\(range.length) \(piece.debugDescription)")
        view.setSelectedRange(range)
        view.insertText(piece, replacementRange: range)
    }

    private struct SplitMix64: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }
}

/// Runs the main loop until `condition` holds. Waiting for a fixed time instead fails on a busy Mac.
@MainActor
func waitUntil(_ what: String, file: StaticString = #filePath, line: UInt = #line, _ condition: () -> Bool) {
    let deadline = Date.now.addingTimeInterval(10)
    repeat {
        RunLoop.main.run(until: .now.addingTimeInterval(0.01))
        if condition() { return }
    } while Date.now < deadline
    XCTFail("Timed out waiting for \(what)", file: file, line: line)
}

/// The app's workspace with one note open in both the full window and the quick notepad.
@MainActor
final class SharedNote {
    let root = FileManager.default.temporaryDirectory.appending(path: "TallyReferences-\(UUID().uuidString)")
    let suite = "LineReferenceEditingTests-\(UUID().uuidString)"
    let defaults: UserDefaults
    let workspace: TallyWorkspace
    let note: TallyNote
    let main: Surface
    let quick: Surface

    init(_ text: String) throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        workspace = TallyWorkspace(root: root, defaults: defaults)
        note = try XCTUnwrap(workspace.library.selected)
        workspace.library.edit(note, text: text)
        let rates = CurrencyRateService(cacheURL: root.appending(path: "exchange-rates.json"))
        let loaded = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var bundled: ExchangeRateSnapshot?
        Task.detached {
            bundled = await rates.snapshot()
            loaded.signal()
        }
        loaded.wait()
        let snapshot = try XCTUnwrap(bundled)
        let services = TallyServices.make(snapshot: snapshot, precision: 6, numberLocale: Locale(identifier: "vi_VN"))
        let workspace = workspace, note = note
        func surface(_ kind: TallyWorkspace.Surface) -> Surface {
            Surface(workspace.editorHost(for: note, services: services, surface: kind), note, services) {
                workspace.makeEditor(for: note, services: services, surface: kind)
            }
        }
        main = surface(.workspace)
        quick = surface(.quick)
        main.settled()
        quick.settled()
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
        UserDefaults().removePersistentDomain(forName: suite)
    }

    var text: String { note.text }
    var length: Int { note.text.utf16.count }
    func undo() { note.undoManager.undo() }
    func redo() { note.undoManager.redo() }

    @MainActor
    final class Surface {
        let host: TallyEditorHost
        let window: NSWindow
        private let services: TallyEditor.Services
        private let content: () -> TallyEditor
        private let note: TallyNote

        init(_ host: TallyEditorHost, _ note: TallyNote, _ services: TallyEditor.Services, content: @escaping () -> TallyEditor) {
            self.content = content
            self.host = host
            self.note = note
            self.services = services
            window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 360), styleMask: [.titled], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            window.contentView = host
            host.layoutSubtreeIfNeeded()
        }

        var textView: NSTextView { host.editor! }
        var view: TallyEditorView { textView.enclosingScrollView!.superview as! TallyEditorView }
        var buttons: [NSButton] {
            view.subviews.flatMap(\.subviews).compactMap { $0 as? NSButton }.sorted { $0.frame.minY > $1.frame.minY }
        }
        var currentResults: [String] { buttons.map(\.title) }
        var results: [String] { settled().currentResults }

        /// Updates the view as SwiftUI does after the note changes, and waits for the debounced evaluation.
        @discardableResult
        func settled(file: StaticString = #filePath, line: UInt = #line) -> Surface {
            host.rootView = content()
            if textView.hasMarkedText() {
                // Nothing may be evaluated or rewritten, so there is nothing to wait for; give it time to go wrong.
                RunLoop.main.run(until: .now.addingTimeInterval(0.15))
            } else {
                waitUntil("the evaluation", file: file, line: line) {
                    textView.string == note.text
                        && (textView.delegate as? TallyEditor.Coordinator)?.hasPublished(note.text) == true
                }
            }
            view.layoutSubtreeIfNeeded()
            return self
        }

        func caret(at location: Int) { textView.setSelectedRange(NSRange(location: location, length: 0)) }

        func type(_ text: String) { textView.insertText(text, replacementRange: textView.selectedRange()) }

        func replace(_ old: String, with new: String) {
            textView.insertText(new, replacementRange: (textView.string as NSString).range(of: old))
        }

        /// `|` is the caret and `«…»` a selection.
        func select(marked: String) {
            let text = marked as NSString
            let start = text.range(of: "«"), end = text.range(of: "»")
            if start.location != NSNotFound {
                textView.setSelectedRange(NSRange(location: start.location, length: end.location - start.location - 1))
            } else {
                caret(at: text.range(of: "|").location)
            }
        }

        var marked: String {
            (textView.string as NSString).replacingCharacters(in: NSRange(location: textView.selectedRange().location, length: 0), with: "|")
        }

        /// A real mouse click on the result.
        func click(_ result: String, command: Bool = false) {
            settled()
            guard let button = buttons.first(where: { $0.title == result }) else { return XCTFail("No result \(result)") }
            let point = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
            func event(_ type: NSEvent.EventType) -> NSEvent {
                NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: command ? .command : [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
                )!
            }
            NSApplication.shared.postEvent(event(.leftMouseUp), atStart: true)
            button.mouseDown(with: event(.leftMouseDown))
        }

        func presentation(of text: String) throws -> EditorPresentation {
            let results = try services.evaluator.evaluate(text, context: services.context)
            return try EditorPresentation(results: results, formatter: services.formatter, locale: Locale(identifier: "vi_VN"))
        }

        func colors(_ view: TallyEditorView) -> [String] {
            guard let layout = view.textView.layoutManager else { return [] }
            return (0..<view.textView.string.utf16.count).map { index in
                let attributes = layout.temporaryAttributes(atCharacterIndex: index, effectiveRange: nil)
                return "\(attributes[.foregroundColor] ?? "-") \(attributes[.underlineStyle] ?? "-")"
            }
        }
    }
}
