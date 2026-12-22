import AppKit
import ImageIO
import SwiftUI
import TallyEngine
import Vision
import XCTest

/// Transfer QR codes in Copy as Image and Export as PNG, and the Settings tab they come from.
/// Account numbers and names here are invented.
@MainActor
final class TransferCodeImageTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let account = TransferAccount(bankBIN: "970436", number: "0012345678999", holder: "NGUYEN VAN AN", tag: "#an")!
    private let three = "Ăn tối 300K vnd #an\nTaxi 120K vnd #minh\nCafe 80K vnd #an\nchia đều #an #minh #lan"

    private var root: URL!
    private var suite: String!
    private var defaults: UserDefaults!
    private var pasteboard: NSPasteboard!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "TransferCodeImageTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suite = "TransferCodeImageTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        pasteboard = NSPasteboard.withUniqueName()
    }

    override func tearDown() {
        pasteboard.releaseGlobally()
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    // MARK: Scanning

    func testEveryCodeScansFromTheExportedImageAtFullAndHalfSize() async throws {
        let longest = TransferAccount(bankBIN: "970436", number: "ABCDEFGHIJ123456789", holder: "NGUYEN THI HOANG PHUONG ANH", tag: "an")!
        for (payers, account) in [(1, account), (2, account), (4, account), (6, account), (6, longest)] {
            let names = ["minh", "lan", "hoa", "tuấn", "Đức", "nguyễn_thị_hoàng_phương"].prefix(payers)
            let note = "Khách sạn 4tr2 vnd #an\nsplit #an " + names.map { "#\($0)" }.joined(separator: " ")
            for (theme, name) in [(ColorTheme.standard, NSAppearance.Name.aqua), (.standard, .darkAqua), (.amber, .darkAqua)] {
                let rendered = try await render(note, account: account, theme: theme, appearance: name)
                let transfers = try XCTUnwrap(rendered.document.transfers)
                XCTAssertEqual(transfers.codes.map(\.payer), Array(names))
                let expected = transfers.codes.map(\.payload).sorted()
                XCTAssertEqual(Set(expected).count, payers)
                let image = try decodePNG(NoteImageRenderer.encodePNG(rendered))
                XCTAssertEqual(try scan(image), expected, "\(payers) payers, \(theme), \(name.rawValue)")
                XCTAssertEqual(try scan(halved(image)), expected, "\(payers) payers at half size, \(theme), \(name.rawValue)")
            }
        }
    }

    /// Reads the image with nothing from the app: Vision for the code, then a decoder of its own for the text.
    func testExportedCodeSaysExactlyWhatWasTyped() async throws {
        let rendered = try await render("Ăn tối 500K vnd #an\nchia đều #an #tuấn #lan", account: account, appearance: .darkAqua)
        let texts = try scan(decodePNG(NoteImageRenderer.encodePNG(rendered)))
        XCTAssertEqual(texts.count, 2)
        for (text, purpose) in zip(texts.sorted { $0.contains("lan") && !$1.contains("lan") }, ["lan tra tien di da lat", "tuan tra tien di da lat"]) {
            let root = try fields(text)
            XCTAssertEqual(root.map(\.id), ["00", "01", "38", "53", "54", "58", "62", "63"])
            let value = Dictionary(uniqueKeysWithValues: root.map { ($0.id, $0.value) })
            XCTAssertEqual(value["00"], "01")
            XCTAssertEqual(value["01"], "12")
            XCTAssertEqual(value["53"], "704")
            XCTAssertEqual(value["54"], "166667")
            XCTAssertEqual(value["58"], "VN")
            XCTAssertEqual(try fields(XCTUnwrap(value["62"])), [Field(id: "08", value: purpose)])
            let receiver = try fields(XCTUnwrap(value["38"]))
            XCTAssertEqual(receiver.map(\.id), ["00", "01", "02"])
            XCTAssertEqual(receiver[0].value, "A000000727")
            XCTAssertEqual(try fields(receiver[1].value), [Field(id: "00", value: "970436"), Field(id: "01", value: "0012345678999")])
            XCTAssertEqual(receiver[2].value, "QRIBFTTA")
            XCTAssertEqual(value["63"], purpose == "lan tra tien di da lat" ? "5572" : "88CD", "Worked out with Python's binascii.crc_hqx")
        }
    }

    // MARK: Which line

    func testUsesTheLastSettleUpLineInTheImage() async throws {
        let note = three + "\nKhách sạn 900K vnd #lan\nchia đều #an #lan\n\nHết"
        let ns = note as NSString
        func payers(_ selected: String?) async throws -> [String]? {
            try await document(note, selection: selected.map { ns.range(of: $0) }).transfers?.codes.map(\.payer)
        }
        // Whole note: the last line has An paying Lan, so there is nothing to scan.
        let whole = try await payers(nil)
        XCTAssertNil(whole)
        let first = try await payers("chia đều #an #minh #lan")
        XCTAssertEqual(first, ["lan", "minh"])
        let without = try await payers("Ăn tối 300K vnd #an\nTaxi 120K vnd #minh")
        XCTAssertNil(without, "The settle-up line isn't in the selection")
        let last = try await payers("chia đều #an #minh #lan\nKhách sạn 900K vnd #lan\nchia đều #an #lan")
        XCTAssertNil(last)

        // An error in the last one never brings back an earlier payment.
        let failed = try await document(three + "\n20 usd #lan\nchia đều #an #lan")
        XCTAssertNil(failed.lines.last?.result)
        XCTAssertNil(failed.transfers)

        let twice = try await document(three + "\nchia đều #an #lan").transfers
        XCTAssertEqual(twice?.codes.map(\.amount), ["190.000 ₫"])
    }

    // MARK: Too many codes

    func testTooTallBecauseOfCodesSaysSo() async throws {
        let note = "Khách sạn 9tr vnd #an\nsplit #an " + (1...12).map { "#p\($0)" }.joined(separator: " ")
        let document = try await document(note)
        var plain = document
        plain.transfers = nil
        func height(_ document: NoteImageDocument, limit: Int) throws -> Int {
            try NoteImageRenderer.render(document, font: .systemFont(ofSize: 15), theme: .standard, appearance: XCTUnwrap(NSAppearance(named: .aqua)),
                                         configuration: .init(maxPixelHeight: limit)).pixelHeight
        }
        let text = try height(plain, limit: 16_000)
        let full = try height(document, limit: 16_000)
        XCTAssertEqual(try height(document, limit: full), full)
        XCTAssertThrowsError(try height(document, limit: text)) { error in
            XCTAssertEqual(error as? NoteExportError, .transferCodesTooTall(pixelHeight: full, maxPixelHeight: text))
            XCTAssertTrue(error.localizedDescription.contains("Settings → Transfers"))
            XCTAssertFalse(error.localizedDescription.contains("fewer lines"))
        }
        XCTAssertThrowsError(try height(document, limit: text - 1)) { error in
            XCTAssertEqual(error as? NoteExportError, .imageTooTall(pixelHeight: full, maxPixelHeight: text - 1, isSelection: false))
        }
    }

    // MARK: Nothing to add

    func testImageWithoutCodesIsUnchanged() async throws {
        for note in [three.replacingOccurrences(of: "#an", with: "#hoa"), three.replacingOccurrences(of: "vnd", with: "usd"), "1 + 2", ""] {
            let before = try await render(note, account: nil)
            let after = try await render(note, account: account)
            XCTAssertNil(after.document.transfers)
            XCTAssertEqual(try NoteImageRenderer.encodePNG(before), try NoteImageRenderer.encodePNG(after), note)
        }
    }

    func testCodesOnlyAddRowsBelowTheText() async throws {
        let before = try await render(three, account: nil)
        let after = try await render(three, account: account)
        XCTAssertGreaterThan(after.pixelHeight, before.pixelHeight)
        XCTAssertEqual(after.pixelWidth, before.pixelWidth)
        XCTAssertEqual(after.layoutMetrics.bodyRect, before.layoutMetrics.bodyRect)
        // Everything above the card's rounded bottom corners is the same, pixel for pixel.
        let height = Int((before.layoutMetrics.bodyRect.maxY - 13) * before.scale)
        XCTAssertEqual(try pixels(before.cgImage, rows: height), try pixels(after.cgImage, rows: height))
    }

    // MARK: Copy, export and the switch

    func testSwitchDecidesAndStatusSaysSo() async throws {
        let destination = root.appending(path: "trip.png")
        let workspace = try await makeWorkspace(destination: destination)
        let preferences = workspace.preferences
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.edit(note, text: three)
        let plain = try await workspace.performCopyCurrentNoteAsImage().get().pngData

        // Filled in but off: the same image as before.
        fillIn(preferences)
        var image = try await workspace.performCopyCurrentNoteAsImage().get()
        XCTAssertEqual(image.pngData, plain)
        XCTAssertEqual(workspace.exportStatus?.message, "Copied image")

        preferences.addsTransferCodes = true
        image = try await workspace.performCopyCurrentNoteAsImage().get()
        XCTAssertEqual(workspace.exportStatus?.message, "Copied image with 2 transfer QR codes")
        let expected = try XCTUnwrap(image.rendered.document.transfers?.codes.map(\.payload).sorted())
        XCTAssertEqual(try scan(decodePNG(XCTUnwrap(pasteboard.data(forType: .png)))), expected)

        _ = try await workspace.performExportCurrentNoteAsPNG().get()
        XCTAssertEqual(workspace.exportStatus?.message, "Exported trip.png with 2 transfer QR codes")
        XCTAssertEqual(try scan(decodePNG(Data(contentsOf: destination))), expected)

        workspace.library.edit(note, text: "300K #an\nsplit #an #lan")
        _ = try await workspace.performCopyCurrentNoteAsImage().get()
        XCTAssertEqual(workspace.exportStatus?.message, "Copied image with 1 transfer QR code")

        // Text exports never mention the account.
        for format in [NoteExportFormat.plainText, .markdown] {
            XCTAssertFalse(try workspace.copyCurrentNote(format: format).get().contains("0012345678999"))
        }
    }

    func testAccountIsKeptInPreferencesAndNeverInNotesOrBackups() async throws {
        let workspace = try await makeWorkspace(destination: nil)
        XCTAssertNil(workspace.preferences.transferAccount)
        XCTAssertFalse(workspace.preferences.addsTransferCodes, "Off by default")
        fillIn(workspace.preferences)
        workspace.preferences.addsTransferCodes = true
        workspace.library.edit(try XCTUnwrap(workspace.library.selected), text: three)
        _ = try await workspace.performCopyCurrentNoteAsImage().get()

        let backups = root.appending(path: "Backups", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        try workspace.backups.chooseFolder(backups)
        await workspace.backups.backupNow()
        XCTAssertNil(workspace.backups.lastFailureMessage)

        var files = 0
        for path in try FileManager.default.subpathsOfDirectory(atPath: root.path) {
            let file = root.appending(path: path)
            guard let data = try? Data(contentsOf: file) else { continue }
            files += 1
            for secret in ["0012345678999", "NGUYEN VAN AN", "970436"] {
                XCTAssertNil(data.range(of: Data(secret.utf8)), "\(file.lastPathComponent) has \(secret)")
            }
        }
        XCTAssertGreaterThanOrEqual(files, 2, "A note and a backup")

        let reopened = TallyPreferences(defaults: defaults)
        XCTAssertEqual(reopened.transferAccount, account)
        XCTAssertTrue(reopened.addsTransferCodes)
        defaults.set("000000", forKey: "transferBankBIN")
        XCTAssertNil(TallyPreferences(defaults: defaults).transferBankBIN, "A bank that isn't on the list")
    }

    // MARK: Settings

    func testSwitchTurnsOffForAnotherBankOrInvalidDetailsAndStaysOff() throws {
        let preferences = TallyPreferences(defaults: defaults)
        func turnOn() {
            fillIn(preferences)
            preferences.addsTransferCodes = true
            XCTAssertTrue(preferences.addsTransferCodes)
        }
        func assertOff(_ why: String) {
            XCTAssertFalse(preferences.addsTransferCodes, why)
            XCTAssertFalse(TallyPreferences(defaults: defaults).addsTransferCodes, "\(why), after reopening")
        }
        preferences.addsTransferCodes = true
        assertOff("Nothing is filled in")

        turnOn()
        preferences.transferBankBIN = "970416"
        assertOff("Another bank")
        preferences.transferBankBIN = "970436"
        assertOff("Back to the first bank")

        turnOn()
        preferences.transferAccountNumber = ""
        preferences.transferAccountNumber = "123"
        assertOff("The number was empty for a moment")

        turnOn()
        preferences.transferTag = "#"
        preferences.transferTag = "#lan"
        assertOff("The tag was invalid for a moment")

        // From one valid value to another, a keystroke at a time.
        turnOn()
        preferences.transferBankBIN = "970436"
        for number in ["001234567899", "0012345678991", "0012 3456 7899 1"] { preferences.transferAccountNumber = number }
        preferences.transferHolderName = ""
        for tag in ["a", "an", "anh"] { preferences.transferTag = tag }
        XCTAssertTrue(preferences.addsTransferCodes)
        XCTAssertTrue(TallyPreferences(defaults: defaults).addsTransferCodes)

        // A saved bank that has left the list, such as one of the entries removed before release.
        defaults.set("422589", forKey: "transferBankBIN")
        let reopened = TallyPreferences(defaults: defaults)
        XCTAssertNil(reopened.transferBankBIN)
        reopened.transferBankBIN = "970436"
        XCTAssertNotNil(reopened.transferAccount)
        XCTAssertFalse(reopened.addsTransferCodes)
    }

    func testFieldsShowTheCleanedTextAfterTheyCommit() async throws {
        let workspace = try await makeWorkspace(destination: nil)
        fillIn(workspace.preferences)
        workspace.preferences.addsTransferCodes = true
        let window = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let view = NSHostingView(rootView: TallySettings(workspace: workspace, initialTab: .transfers))
        window.contentView = view
        func settle() {
            RunLoop.main.run(until: .now.addingTimeInterval(0.05))
            view.layoutSubtreeIfNeeded()
        }
        settle()
        func paste(_ text: String, into field: NSTextField) throws {
            window.makeFirstResponder(field)
            settle()
            let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
            editor.selectAll(nil)
            editor.insertText(text, replacementRange: editor.selectedRange())
            settle()
            editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
            settle()
        }
        let fields = all(NSTextField.self, in: view).filter(\.isEditable)
        try paste(" 0012 3456\n", into: fields[0])
        XCTAssertEqual(fields[0].stringValue, "00123456")
        XCTAssertEqual(workspace.preferences.transferAccountNumber, "00123456")
        try paste("#lan\n", into: fields[2])
        XCTAssertEqual(workspace.preferences.transferTag, "#lan")
        XCTAssertTrue(workspace.preferences.addsTransferCodes)
        try paste("0012\n3456", into: fields[0])
        XCTAssertNil(workspace.preferences.transferAccount)
        XCTAssertFalse(workspace.preferences.addsTransferCodes)
    }

    func testSwitchWaitsForTheAccountAndProblemsShowInPlace() async throws {
        let workspace = try await makeWorkspace(destination: nil)
        let window = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let view = NSHostingView(rootView: TallySettings(workspace: workspace, initialTab: .transfers))
        window.contentView = view
        func settle() {
            RunLoop.main.run(until: .now.addingTimeInterval(0.05))
            view.layoutSubtreeIfNeeded()
        }
        settle()
        let toggle = try XCTUnwrap(all(NSSwitch.self, in: view).first)
        let fields = all(NSTextField.self, in: view).filter(\.isEditable)
        XCTAssertEqual(fields.count, 3, "Account number, holder and tag")
        XCTAssertFalse(toggle.isEnabled)

        fillIn(workspace.preferences)
        settle()
        XCTAssertTrue(toggle.isEnabled)
        XCTAssertEqual(toggle.state, .off)
        XCTAssertEqual(fields.map(\.stringValue), ["0012345678999", "NGUYEN VAN AN", "an"])
        toggle.performClick(nil)
        settle()
        XCTAssertTrue(workspace.preferences.addsTransferCodes)

        let height = view.fittingSize.height
        workspace.preferences.transferAccountNumber = "0012-345"
        settle()
        XCTAssertGreaterThan(view.fittingSize.height, height, "Says what is wrong below the field")
        XCTAssertFalse(toggle.isEnabled)
        XCTAssertEqual(toggle.state, .off)
        workspace.preferences.transferAccountNumber = "0012345"
        settle()
        XCTAssertTrue(toggle.isEnabled)
        XCTAssertEqual(toggle.state, .off, "Stays off until it is turned on again")
        XCTAssertEqual(view.fittingSize.width, 480, accuracy: 2)
    }

    // MARK: Helpers

    private func fillIn(_ preferences: TallyPreferences) {
        preferences.transferBankBIN = "970436"
        preferences.transferAccountNumber = "0012345678999"
        preferences.transferHolderName = "NGUYEN VAN AN"
        preferences.transferTag = "an"
    }

    private func rates() throws -> CurrencyRateService {
        let cacheURL = root.appending(path: "exchange-rates.json")
        let payload: [String: Any] = ["date": "2026-12-19", "usd": ["usd": 1, "vnd": 25_000]]
        try JSONSerialization.data(withJSONObject: payload).write(to: cacheURL)
        return CurrencyRateService(cacheURL: cacheURL, transport: { _ in throw URLError(.notConnectedToInternet) })
    }

    private func document(_ note: String, selection: NSRange? = nil, account: TransferAccount? = nil) async throws -> NoteImageDocument {
        let services = TallyServices.make(snapshot: await (try rates()).snapshot(), precision: 6, numberLocale: vietnamese)
        return try NoteImageExporter.prepare(
            snapshot: NoteExportSnapshot(noteID: UUID(), title: "Đi Đà Lạt", text: note, locale: vietnamese),
            selection: selection, services: services, transferAccount: account ?? self.account
        )
    }

    private func render(_ note: String, account: TransferAccount?, theme: ColorTheme = .standard,
                        appearance: NSAppearance.Name = .aqua) async throws -> RenderedNoteImage {
        var document = try await document(note, account: account)
        if account == nil { document.transfers = nil }
        return try NoteImageRenderer.render(document, font: .monospacedSystemFont(ofSize: 15, weight: .regular), theme: theme,
                                            appearance: XCTUnwrap(NSAppearance(named: appearance)))
    }

    private func makeWorkspace(destination: URL?) async throws -> TallyWorkspace {
        let io = NoteExportIO(
            pasteboard: { [unowned self] in self.pasteboard },
            chooseDestination: { _, _ in nil },
            choosePNGDestination: { _ in destination },
            writeData: { data, url in try data.write(to: url, options: .atomic) },
            presentError: { title, message in XCTFail("\(title): \(message)") },
            locale: { Locale(identifier: "vi_VN") },
            appearance: { NSAppearance(named: .aqua) }
        )
        let workspace = TallyWorkspace(root: root, defaults: defaults, currencyRates: try rates(), showsMenuBarItem: false, exportIO: io)
        workspace.refreshRates()
        let deadline = ContinuousClock.now + .seconds(2)
        while workspace.services == nil, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        return workspace
    }

    private struct Field: Equatable {
        let id: String
        let value: String
    }

    /// Two digits of ID, two of length, then the value, until the text ends exactly.
    private func fields(_ text: String) throws -> [Field] {
        let bytes = Array(text.utf8)
        var found: [Field] = []
        var position = 0
        func take(_ count: Int) throws -> String {
            guard position + count <= bytes.count else { throw CocoaError(.fileReadCorruptFile) }
            defer { position += count }
            return String(decoding: bytes[position..<position + count], as: UTF8.self)
        }
        while position < bytes.count {
            let id = try take(2)
            found.append(Field(id: id, value: try take(XCTUnwrap(Int(take(2))))))
        }
        return found
    }

    private func decodePNG(_ data: Data) throws -> CGImage {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        return try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    private func scan(_ image: CGImage) throws -> [String] {
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap(\.payloadStringValue).sorted()
    }

    private func halved(_ image: CGImage) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: image.width / 2, height: image.height / 2, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: context.width, height: context.height))
        return try XCTUnwrap(context.makeImage())
    }

    /// The top `rows` rows.
    private func pixels(_ image: CGImage, rows: Int) throws -> Data {
        try XCTUnwrap(image.dataProvider?.data as Data?).prefix(rows * image.bytesPerRow)
    }

    private func all<V: NSView>(_ type: V.Type, in view: NSView) -> [V] {
        (view as? V).map { [$0] } ?? view.subviews.flatMap { all(type, in: $0) }
    }
}
