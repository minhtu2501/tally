import AppKit
import Observation
import SwiftUI
import TallyEngine

@MainActor
@Observable
final class TallyWorkspace {
    enum Surface: CaseIterable { case workspace, quick }

    let library: NoteLibrary
    let deletion: NoteDeletionFlow
    let preferences: TallyPreferences
    private let currencyRates: CurrencyRateService
    private let coinPrices: CoinPriceService
    private let stockPrices: StockPriceService
    private let showsMenuBarItem: Bool

    private(set) var services: TallyEditor.Services?
    private(set) var rateSummary: RateSummary?
    private(set) var rateError: String?
    private(set) var isRefreshing = false
    /// Nil while the open note uses no coin.
    private(set) var coinStatus: CoinPriceStatus?
    private(set) var coinError: String?
    /// Nil while the open note uses no ticker.
    private(set) var stockStatus: StockPriceStatus?
    private(set) var stockError: String?
    private(set) var shortcutError: String?
    private(set) var activeShortcut: GlobalShortcut?

    @ObservationIgnored private var editors: [Surface: [UUID: TallyEditorHost]] = [:]
    @ObservationIgnored private var snapshot: ExchangeRateSnapshot?
    @ObservationIgnored private var coinPriceTable: [String: CoinPrice] = [:]
    @ObservationIgnored private var stockSnapshot = StockSnapshot()
    @ObservationIgnored private var used = MarketSymbols()
    @ObservationIgnored private var priceCheck: Task<Void, Never>?
    @ObservationIgnored private var coinExpiry: Task<Void, Never>?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var rateChecks: Task<Void, Never>?
    @ObservationIgnored private var wakeObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var openWorkspace: (() -> Void)?
    @ObservationIgnored private var openSettings: (() -> Void)?
    @ObservationIgnored private weak var window: NSWindow?
    @ObservationIgnored private lazy var quickPanel = TallyQuickPanelController(workspace: self)
    @ObservationIgnored var isRecordingShortcut = false
    @ObservationIgnored private var localeObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var launchObserver: (any NSObjectProtocol)?
    @ObservationIgnored private lazy var hotKey = GlobalHotKey { [weak self] in
        if let self, !self.isRecordingShortcut { self.toggleWindow() }
    }

    /// `showsMenuBarItem` is false when the windows are only drawn offscreen, for the README.
    init(root: URL, defaults: UserDefaults, currencyRates: CurrencyRateService? = nil, showsMenuBarItem: Bool = true) {
        self.showsMenuBarItem = showsMenuBarItem
        library = NoteLibrary(root: root, defaults: defaults)
        deletion = NoteDeletionFlow(library: library)
        preferences = TallyPreferences(defaults: defaults)
        self.currencyRates = currencyRates ?? CurrencyRateService(cacheURL: root.appending(path: "exchange-rates.json"))
        coinPrices = CoinPriceService(scheduleURL: root.appending(path: "coin-requests.json"))
        stockPrices = StockPriceService(cacheURL: root.appending(path: "stock-prices.json"))
        // NSApp doesn't exist yet when SwiftUI creates the workspace. Apply the stored appearance
        // before the first window appears so a launch never flashes the wrong one.
        launchObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willFinishLaunchingNotification, object: nil, queue: nil
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyAppearance() }
        }
    }

    /// Windows, panels, popovers and alerts all inherit the application's appearance.
    func applyAppearance() {
        NSApp.appearance = preferences.appearance.nsAppearance
    }

    func start(openWorkspace: @escaping () -> Void, openSettings: @escaping () -> Void) {
        self.openWorkspace = openWorkspace
        self.openSettings = openSettings
        if showsMenuBarItem { quickPanel.install() }
        if localeObserver == nil {
            // Number input follows the macOS Region, so rebuild the parser when it changes.
            localeObserver = NotificationCenter.default.addObserver(
                forName: NSLocale.currentLocaleDidChangeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateResultFormat() }
            }
        }
        if activeShortcut == nil, let stored = preferences.hotKey {
            setShortcut(stored)
        }
        if rateChecks == nil { keepRatesCurrent() }
        becameActive()
    }

    func becameActive() {
        library.retrySaves()
        if snapshot == nil {
            refreshRates()
        } else {
            Task { await checkRates() }
        }
        checkMarketPrices()
    }

    /// Looks for coins and tickers in the open note once typing pauses, so a half-typed ticker is not
    /// looked up, then asks for fresh prices if it has any. The price services decide whether a
    /// request is due, so this is safe to call on every edit.
    func checkMarketPrices() {
        priceCheck?.cancel()
        priceCheck = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self else { return }
            let text = library.selected?.text ?? ""
            let parser = TallyParser(locale: preferences.numberStyle.locale ?? .current)
            let symbols = await Task.detached(priority: .utility) { parser.marketSymbols(in: text) }.value
            guard !Task.isCancelled else { return }
            used = symbols
            updateCoinStatus()
            updateStockStatus()
            refreshCoinPrices()
            refreshStockPrices()
        }
    }

    /// Runs apart from `priceCheck`, so typing never cancels a request that is already on its way.
    private func refreshCoinPrices() {
        let coins = used.coins
        let isActive = isNoteOnScreen
        Task { [weak self, coinPrices] in
            do {
                try await coinPrices.refresh(for: coins, isActive: isActive)
                self?.coinError = nil
            } catch {
                self?.coinError = error.localizedDescription
            }
            await self?.showCoinPrices()
        }
    }

    /// Shows the current coin prices and comes back when the first of them expires, even if the app is
    /// left untouched until then.
    private func showCoinPrices() async {
        use(await coinPrices.prices())
        let expiry = await coinPrices.nextExpiry()
        coinExpiry?.cancel()
        coinExpiry = expiry.map { expiry in
            Task { [weak self] in
                // This clock keeps running while the Mac sleeps.
                try? await Task.sleep(for: .seconds(max(1, expiry.timeIntervalSinceNow)))
                if !Task.isCancelled { await self?.showCoinPrices() }
            }
        }
    }

    private func refreshStockPrices() {
        let tickers = used.tickers
        let isActive = isNoteOnScreen
        Task { [weak self, stockPrices] in
            do {
                try await stockPrices.refresh(for: tickers, isActive: isActive)
                self?.stockError = nil
            } catch {
                self?.stockError = error.localizedDescription
            }
            self?.use(await stockPrices.snapshot())
        }
    }

    /// The quick notepad takes typing without activating the app, so it counts as active by itself.
    private var isNoteOnScreen: Bool {
        quickPanel.isVisible || (NSApp.isActive && window?.isVisible == true)
    }

    private func use(_ prices: [String: CoinPrice]) {
        guard prices != coinPriceTable else { return }
        coinPriceTable = prices
        updateResultFormat()
        updateCoinStatus()
    }

    private func use(_ stocks: StockSnapshot) {
        guard stocks != stockSnapshot else { return }
        stockSnapshot = stocks
        updateResultFormat()
        updateStockStatus()
    }

    private func updateStockStatus() {
        let status = used.tickers.isEmpty ? nil : stockSnapshot.status(for: used.tickers)
        if status != stockStatus { stockStatus = status }
    }

    private func updateCoinStatus() {
        let status = used.coins.isEmpty ? nil : snapshot?.with(coinPrices: coinPriceTable).coinStatus(for: used.coins)
        if status != coinStatus { coinStatus = status }
    }

    /// Tally can stay in the menu bar for days without being activated, so the rates are also checked
    /// every hour and after the Mac wakes, once the network has had a moment to come back.
    func keepRatesCurrent(
        every interval: Duration = .seconds(60 * 60), afterWake delay: Duration = .seconds(10),
        notifications: NotificationCenter = NSWorkspace.shared.notificationCenter
    ) {
        rateChecks = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard let self else { return }
                await checkRates()
            }
        }
        wakeObserver = notifications.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: delay)
                await self?.checkRates()
            }
        }
    }

    /// Refreshes the rates if the table may be out of date; the service decides.
    func checkRates() async {
        // The table can turn stale just by being left alone.
        if let snapshot { rateSummary = RateSummary(snapshot: snapshot) }
        guard await currencyRates.needsRefresh() else { return }
        refreshRates()
        await refreshTask?.value
    }

    func refreshRates() {
        guard refreshTask == nil else { return }
        isRefreshing = true
        rateError = nil
        refreshTask = Task { [weak self, currencyRates, stockPrices] in
            // Restore cached or bundled quotes before starting any network request.
            if self?.snapshot == nil {
                let cached = await currencyRates.snapshot()
                self?.stockSnapshot = await stockPrices.snapshot()
                self?.use(cached)
            }
            do {
                try await currencyRates.refresh()
                let refreshed = await currencyRates.snapshot()
                self?.use(refreshed)
            } catch {
                self?.rateError = error.localizedDescription
            }
            self?.isRefreshing = false
            self?.refreshTask = nil
        }
    }

    func updateResultFormat() {
        if let snapshot {
            services = TallyServices.make(
                snapshot: snapshot.with(coinPrices: coinPriceTable), stocks: stockSnapshot, precision: preferences.precision, numberLocale: preferences.numberStyle.locale
            )
        }
    }

    private func use(_ snapshot: ExchangeRateSnapshot) {
        self.snapshot = snapshot
        rateSummary = RateSummary(snapshot: snapshot)
        updateResultFormat()
        updateCoinStatus()
    }

    func trackWindow(_ window: NSWindow) {
        self.window = window
    }

    func closedWindow(_ window: NSWindow) {
        if self.window === window { self.window = nil }
    }

    func toggleWindow() {
        if let window, window.isVisible && !window.isMiniaturized {
            window.orderOut(nil)
        } else {
            showWindow()
        }
    }

    func showWindow() {
        quickPanel.dismiss()
        NSApp.activate()
        if let window {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else {
            openWorkspace?()
        }
    }

    func showSettings() {
        quickPanel.dismiss()
        NSApp.activate()
        openSettings?()
    }

    /// Asks to delete a note; the full window shows the confirmation.
    func requestDelete(_ id: UUID) {
        if window?.isVisible != true || window?.isMiniaturized == true { showWindow() }
        deletion.request(id)
    }

    func confirmDelete(_ prompt: NoteDeletionFlow.Prompt) {
        if deletion.confirm(prompt) {
            for surface in Surface.allCases { editors[surface]?[prompt.noteID] = nil }
        } else if let error = library.deleteError {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Couldn’t delete “\(prompt.title)”"
            alert.informativeText = error
            alert.runModal()
        }
    }

    /// ⌘1–⌘9: open the nth note in the dropdown's order.
    func selectNote(digit: Int) {
        guard let id = NoteShortcuts.target(digit: digit, in: library, isRecordingShortcut: isRecordingShortcut) else { return }
        library.select(id)
        // The quick panel switches in place; otherwise bring up the full window.
        if !quickPanel.isVisible { showWindow() }
    }

    func setShortcut(_ shortcut: GlobalShortcut?) {
        do {
            try hotKey.set(shortcut)
            activeShortcut = shortcut
            preferences.hotKey = shortcut
            shortcutError = nil
        } catch {
            shortcutError = error.localizedDescription
        }
    }

    func makeEditor(for note: TallyNote, services: TallyEditor.Services, surface: Surface) -> TallyEditor {
        let document = Binding(get: { note.text }, set: { [weak self] in self?.edit(note, text: $0) })
        let width = surface == .quick ? preferences.quickResultsWidth : preferences.resultsWidth
        return TallyEditor(
            document: document, services: services, font: preferences.font, theme: preferences.colorTheme,
            resultsWidth: width.map { CGFloat($0) },
            onResultsResize: { [weak self] in self?.resizeResults(on: surface, to: $0, finished: $1) }
        )
    }

    private func resizeResults(on surface: Surface, to width: CGFloat?, finished: Bool) {
        // The dragged editor resizes itself; the others pick up the stored width when the drag ends.
        guard finished else { return }
        switch surface {
        case .workspace: preferences.resultsWidth = width.map { Double($0) }
        case .quick: preferences.quickResultsWidth = width.map { Double($0) }
        }
    }

    func editorHost(for note: TallyNote, services: TallyEditor.Services, surface: Surface) -> TallyEditorHost {
        if let host = editors[surface]?[note.id] { return host }
        let host = TallyEditorHost(rootView: makeEditor(for: note, services: services, surface: surface))
        host.useUndoManager(note.undoManager)
        editors[surface, default: [:]][note.id] = host
        return host
    }

    private func edit(_ note: TallyNote, text: String) {
        let previous = note.text
        guard !previous.utf16.elementsEqual(text.utf16) else { return }

        // Both surfaces edit the same source. Register changes on the note so undo
        // never replays a TextKit range against a different view's newer text.
        let undo = note.undoManager
        let needsGroup = undo.groupingLevel == 0
        if needsGroup { undo.beginUndoGrouping() }
        undo.registerUndo(withTarget: note) { [weak self] note in
            MainActor.assumeIsolated { self?.edit(note, text: previous) }
        }
        undo.setActionName("Typing")
        if needsGroup { undo.endUndoGrouping() }
        library.edit(note, text: text)
        checkMarketPrices()
        for surface in Surface.allCases {
            editors[surface]?[note.id]?.synchronize(text)
        }
    }

    func focusEditor(on surface: Surface) {
        guard let note = library.selected, let host = editors[surface]?[note.id] else { return }
        host.synchronize(note.text)
        host.focusEditor()
    }

    private var activeEditor: TallyEditorHost? {
        guard let id = library.selectedID else { return nil }
        return Surface.allCases.compactMap { editors[$0]?[id] }.first { host in
            guard let window = host.window else { return false }
            return window.isVisible && window.attachedSheet == nil && window === NSApp.keyWindow
        }
    }

    func insertCurrency() {
        activeEditor?.insertCurrency(preferences.currency)
    }

    func undo() {
        (activeEditor?.undoManager ?? NSApp.keyWindow?.firstResponder?.undoManager)?.undo()
    }

    func redo() {
        (activeEditor?.undoManager ?? NSApp.keyWindow?.firstResponder?.undoManager)?.redo()
    }

    func quit() {
        library.retrySaves()
        guard !library.hasUnsavedNotes else {
            showWindow()
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Some notes couldn’t be saved"
            alert.informativeText = library.saveError ?? "Try saving again before quitting Tally."
            alert.addButton(withTitle: "Keep Tally Open")
            alert.runModal()
            return
        }
        NSApp.terminate(nil)
    }
}
