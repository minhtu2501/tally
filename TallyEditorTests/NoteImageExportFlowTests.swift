import AppKit
import ImageIO
import SwiftUI
import TallyEngine
import XCTest

@MainActor
final class NoteImageExportFlowTests: XCTestCase {
    private var root: URL!
    private var exportDir: URL!
    private var suite: String!
    private var defaults: UserDefaults!
    private var pasteboard: NSPasteboard!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "NoteImageFlow-\(UUID().uuidString)")
        exportDir = FileManager.default.temporaryDirectory.appending(path: "NoteImageFiles-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: exportDir, withIntermediateDirectories: true)
        suite = "NoteImageExportFlowTests-\(UUID().uuidString)"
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

    // MARK: - Copy as Image & Selection Labelling & State Preservation

    func testCopyAsImageAndCopySelectionAsImagePreserveNoteFocusSelectionAndUndo() async throws {
        var errors: [(String, String)] = []
        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in nil },
            choosePNGDestination: { _ in nil },
            writeData: { data, url in try data.write(to: url, options: .atomic) },
            presentError: { title, message in errors.append((title, message)) },
            locale: { Locale(identifier: "en_US") },
            appearance: { NSAppearance(named: .aqua) }
        )

        let workspace = try await makeReadyWorkspace(exportIO: io)
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(note, to: "Trip Split")
        let initialText = "Ăn tối 300K #an\nCafe: 80K #an\n"
        workspace.library.edit(note, text: initialText)

        let (window, host, textView) = try mountEditor(workspace: workspace, note: note, surface: .workspace)
        window.makeFirstResponder(textView)

        // Make an undoable edit so undo history is populated.
        textView.setSelectedRange(NSRange(location: initialText.utf16.count, length: 0))
        textView.insertText("#an total", replacementRange: textView.selectedRange())
        host.rootView = workspace.makeEditor(for: note, services: try XCTUnwrap(workspace.services), surface: .workspace)

        let expectedText = "Ăn tối 300K #an\nCafe: 80K #an\n#an total"
        XCTAssertEqual(note.text, expectedText)
        XCTAssertTrue(note.undoManager.canUndo)

        // Partial word selection ("300K"): action labels stay whole-note and whole note is rendered.
        let ns = expectedText as NSString
        let wordSelection = ns.range(of: "300K")
        textView.setSelectedRange(wordSelection)
        XCTAssertFalse(workspace.hasImageLineSelection)
        XCTAssertEqual(workspace.copyImageActionTitle, "Copy as Image")
        XCTAssertEqual(workspace.exportPNGActionTitle, "Export as PNG…")

        let modifiedBefore = note.modified
        let wholeEncoded = try await workspace.performCopyCurrentNoteAsImage().get()
        XCTAssertFalse(wholeEncoded.rendered.document.isSelection)
        XCTAssertEqual(wholeEncoded.rendered.document.lines.map(\.number), [1, 2, 3])
        XCTAssertEqual(wholeEncoded.rendered.document.lines.map(\.result), ["300,000", "80,000", "380,000"])
        XCTAssertEqual(workspace.exportStatus, NoteExportStatus(message: "Copied image", symbol: "doc.on.clipboard"))
        XCTAssertNotNil(pasteboard.data(forType: .png))
        XCTAssertNotNil(pasteboard.data(forType: .tiff))
        XCTAssertNil(pasteboard.string(forType: .string))

        // Full-line selection covering lines 2..3 ("Cafe: 80K #an\n#an total"):
        // labels switch to Selection, real line numbers 2 & 3 are kept, and #an total still computes 380,000.
        let lineSelection = ns.range(of: "Cafe: 80K #an\n#an total")
        textView.setSelectedRange(lineSelection)
        XCTAssertTrue(workspace.hasImageLineSelection)
        XCTAssertEqual(workspace.copyImageActionTitle, "Copy Selection as Image")
        XCTAssertEqual(workspace.exportPNGActionTitle, "Export Selection as PNG…")

        let selEncoded = try await workspace.performCopyCurrentNoteAsImage().get()
        XCTAssertTrue(selEncoded.rendered.document.isSelection)
        XCTAssertEqual(selEncoded.rendered.document.lines.map(\.number), [2, 3])
        XCTAssertEqual(selEncoded.rendered.document.lines.map(\.result), ["80,000", "380,000"])
        XCTAssertEqual(workspace.exportStatus, NoteExportStatus(message: "Copied selection as image", symbol: "doc.on.clipboard"))
        XCTAssertLessThan(selEncoded.rendered.pixelHeight, wholeEncoded.rendered.pixelHeight)

        // Document, modified date, focus, selection, and undo history are completely untouched.
        XCTAssertEqual(note.text, expectedText)
        XCTAssertEqual(note.title, "Trip Split")
        XCTAssertEqual(note.modified, modifiedBefore)
        XCTAssertTrue(window.firstResponder === textView)
        XCTAssertEqual(textView.selectedRange(), lineSelection)
        XCTAssertTrue(note.undoManager.canUndo)
        XCTAssertTrue(errors.isEmpty)

        // Undo still reverts the prior edit cleanly.
        note.undoManager.undo()
        XCTAssertEqual(note.text, initialText)
    }

    // MARK: - Immediate Fresh Results After Edit

    func testImmediateImageCopyAfterEditComputesFreshResultWithoutWaitingForDebounce() async throws {
        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in nil },
            choosePNGDestination: { _ in nil },
            writeData: { data, url in try data.write(to: url, options: .atomic) },
            presentError: { _, _ in XCTFail("Unexpected export error") },
            locale: { Locale(identifier: "en_US") },
            appearance: { NSAppearance(named: .darkAqua) }
        )

        let workspace = try await makeReadyWorkspace(exportIO: io)
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.edit(note, text: "10 + 20")

        let (_, _, textView) = try mountEditor(workspace: workspace, note: note, surface: .workspace)
        try await Task.sleep(for: .milliseconds(80))

        // Edit at 0ms and immediately copy as image.
        textView.setSelectedRange(NSRange(location: 5, length: 2)) // "20"
        textView.insertText("99", replacementRange: textView.selectedRange())

        let encoded = try await workspace.performCopyCurrentNoteAsImage().get()
        XCTAssertEqual(encoded.rendered.document.lines.map(\.result), ["109"])
    }

    // MARK: - Export as PNG, Snapshot Consistency, Cancel & Error Paths

    func testExportAsPNGWritesValid2xPNGAndKeepsConsistentSnapshotDuringSavePanel() async throws {
        let outURL = exportDir.appending(path: "weekend-trip.png")
        var requestedTitles: [String] = []
        var workspaceBox: TallyWorkspace?

        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in nil },
            choosePNGDestination: { title in
                requestedTitles.append(title)
                // Mutate note while Save Panel is open to prove snapshot isolation.
                if let ws = workspaceBox, let note = ws.library.selected {
                    ws.library.edit(note, text: "999 + 1")
                }
                return outURL
            },
            writeData: { data, url in try data.write(to: url, options: .atomic) },
            presentError: { _, _ in XCTFail("Unexpected export error") },
            locale: { Locale(identifier: "en_US") },
            appearance: { NSAppearance(named: .aqua) }
        )

        let workspace = try await makeReadyWorkspace(exportIO: io)
        workspaceBox = workspace
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.rename(note, to: "Đà Lạt 🍜")
        workspace.library.edit(note, text: "Phở 60K #an\n#an total\n\n")

        let exported = try await workspace.performExportCurrentNoteAsPNG().get()
        XCTAssertEqual(exported, outURL)
        XCTAssertEqual(requestedTitles, ["Đà Lạt 🍜"])
        XCTAssertEqual(workspace.exportStatus, NoteExportStatus(message: "Exported weekend-trip.png", symbol: "checkmark.circle"))

        let pngBytes = try Data(contentsOf: outURL)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(pngBytes as CFData, nil))
        XCTAssertEqual(CGImageSourceGetType(source) as String?, "public.png")
        let props = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        XCTAssertEqual(props[kCGImagePropertyPixelWidth] as? Int, 1200)
        XCTAssertEqual(props[kCGImagePropertyDPIWidth] as? Double ?? 0, 144.0, accuracy: 1.0)
    }

    func testExportPNGCancelPendingSizeLimitAndWriteFailureBehaveSafely() async throws {
        let existingURL = exportDir.appending(path: "existing.png")
        try Data("KEEP".utf8).write(to: existingURL)
        var chooserCalls = 0
        var writeCalls = 0
        var nextDestination: URL? = nil
        var shouldThrowWrite = false
        var errors: [(String, String)] = []

        struct DiskFullError: LocalizedError {
            var errorDescription: String? { "No space left on volume." }
        }

        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in nil },
            choosePNGDestination: { _ in
                chooserCalls += 1
                return nextDestination
            },
            writeData: { data, url in
                writeCalls += 1
                if shouldThrowWrite { throw DiskFullError() }
                try data.write(to: url, options: .atomic)
            },
            presentError: { title, message in errors.append((title, message)) },
            locale: { Locale(identifier: "en_US") },
            appearance: { NSAppearance(named: .aqua) }
        )

        // 1. Pending results before services load -> refuses without touching pasteboard or save panel.
        pasteboard.clearContents()
        pasteboard.setString("SENTINEL", forType: .string)
        let pendingWorkspace = TallyWorkspace(
            root: root,
            defaults: defaults,
            currencyRates: try makeOfflineRates(),
            showsMenuBarItem: false,
            exportIO: io
        )
        let pendingCopy = await pendingWorkspace.performCopyCurrentNoteAsImage()
        XCTAssertEqual(pendingCopy.failureError, .resultsPending)
        XCTAssertEqual(pasteboard.string(forType: .string), "SENTINEL")
        let pendingExport = await pendingWorkspace.performExportCurrentNoteAsPNG()
        XCTAssertEqual(pendingExport, .failure(.resultsPending))
        XCTAssertEqual(chooserCalls, 0)
        XCTAssertEqual(errors.count, 2)

        // 2. Ready workspace: Cancel save panel does not write or report an error.
        let workspace = try await makeReadyWorkspace(exportIO: io)
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.edit(note, text: "5 * 5")
        errors.removeAll()

        nextDestination = nil
        let cancelled = try await workspace.performExportCurrentNoteAsPNG().get()
        XCTAssertNil(cancelled)
        XCTAssertEqual(chooserCalls, 1)
        XCTAssertEqual(writeCalls, 0)
        XCTAssertTrue(errors.isEmpty)
        XCTAssertEqual(try String(contentsOf: existingURL, encoding: .utf8), "KEEP")

        // 3. Size limit failure reports helpful error BEFORE opening Save Panel.
        let tinyLimit = NoteImageRenderer.Configuration(maxPixelHeight: 120)
        let tooTall = await workspace.performExportCurrentNoteAsPNG(configuration: tinyLimit)
        guard case let .failure(.imageTooTall(_, maxHeight, _)) = tooTall else {
            return XCTFail("Expected imageTooTall, got \(tooTall)")
        }
        XCTAssertEqual(maxHeight, 120)
        XCTAssertEqual(chooserCalls, 1, "Save Panel must not open when image exceeds pixel limit")
        XCTAssertEqual(errors.count, 1)
        XCTAssertTrue(errors[0].1.localizedCaseInsensitiveContains("select fewer lines"))

        // 4. Write failure reports error and preserves existing file.
        errors.removeAll()
        nextDestination = existingURL
        shouldThrowWrite = true
        let writeFailure = await workspace.performExportCurrentNoteAsPNG()
        XCTAssertEqual(writeFailure, .failure(.writeFailed("No space left on volume.")))
        XCTAssertEqual(try String(contentsOf: existingURL, encoding: .utf8), "KEEP")
        XCTAssertEqual(errors.count, 1)
    }

    func testImageCopyAndExportTriggerZeroExternalNetworkRequestsAndRenderMenus() async throws {
        let networkCounter = ImageFlowLockedCounter()
        let rates = try makeOfflineRates(onRequest: { networkCounter.increment() })
        let outURL = exportDir.appending(path: "offline.png")

        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in nil },
            choosePNGDestination: { _ in outURL },
            writeData: { data, url in try data.write(to: url, options: .atomic) },
            presentError: { _, _ in XCTFail("Unexpected export error") },
            locale: { Locale(identifier: "en_US") },
            appearance: { NSAppearance(named: .aqua) }
        )

        let workspace = try await makeReadyWorkspace(rates: rates, exportIO: io)
        networkCounter.reset()

        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.edit(note, text: "100 USD to EUR\n10 $AAPL")

        _ = try await workspace.performCopyCurrentNoteAsImage().get()
        _ = try await workspace.performExportCurrentNoteAsPNG().get()
        XCTAssertEqual(networkCounter.value, 0)

        // Smoke test toolbar & quick notepad views with new menu actions.
        let toolbarHost = NSHostingView(rootView: NoteExportToolbarButton(workspace: workspace))
        toolbarHost.frame = NSRect(x: 0, y: 0, width: 44, height: 28)
        toolbarHost.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(toolbarHost.fittingSize.width, 0)

        let quickHost = NSHostingView(rootView: QuickNotepadView(workspace: workspace))
        quickHost.frame = NSRect(x: 0, y: 0, width: 552, height: 360)
        quickHost.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(quickHost.bounds.width, 0)
    }
}

private extension Result where Failure == NoteExportError {
    var failureError: NoteExportError? {
        if case .failure(let error) = self { return error }
        return nil
    }
}

private final class ImageFlowLockedCounter: @unchecked Sendable {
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
