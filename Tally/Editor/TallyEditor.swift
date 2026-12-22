import AppKit
import SwiftUI
import TallyEngine

struct TallyEditor: NSViewRepresentable {
    /// Keep this value stable across body updates. Create a new one when replacing engine dependencies.
    struct Services: Sendable {
        fileprivate let id = UUID()
        let evaluator: any Evaluator
        let context: EvaluationContext
        let formatter: any ValueFormatting
    }

    @Binding private var document: String
    @Environment(\.locale) private var locale
    private let services: Services
    private let font: NSFont
    private let theme: ColorTheme
    private let resultsWidth: CGFloat?
    private let onResultsResize: ((CGFloat?, Bool) -> Void)?
    private let onSelectionChange: ((NSRange) -> Void)?
    private let onSelectionTotalChange: ((SelectionTotal?) -> Void)?
    private let onRateUsageChange: ((RateUsage) -> Void)?

    init(
        document: Binding<String>,
        services: Services,
        font: NSFont = .monospacedSystemFont(ofSize: 15, weight: .regular),
        theme: ColorTheme = .standard,
        resultsWidth: CGFloat? = nil,
        onResultsResize: ((_ width: CGFloat?, _ finished: Bool) -> Void)? = nil,
        onSelectionChange: ((NSRange) -> Void)? = nil,
        onSelectionTotalChange: ((SelectionTotal?) -> Void)? = nil,
        onRateUsageChange: ((RateUsage) -> Void)? = nil
    ) {
        _document = document
        self.services = services
        self.font = font
        self.theme = theme
        self.resultsWidth = resultsWidth
        self.onResultsResize = onResultsResize
        self.onSelectionChange = onSelectionChange
        self.onSelectionTotalChange = onSelectionTotalChange
        self.onRateUsageChange = onRateUsageChange
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> TallyEditorView {
        let view = TallyEditorView()
        context.coordinator.view = view
        view.textView.delegate = context.coordinator
        return view
    }

    func updateNSView(_ view: TallyEditorView, context: Context) {
        context.coordinator.document = $document
        context.coordinator.onRateUsageChange = onRateUsageChange
        view.setFont(font)
        view.setTheme(theme)
        view.onResultsResize = onResultsResize
        view.onSelectionChange = onSelectionChange
        view.onSelectionTotalChange = onSelectionTotalChange
        view.setResultsWidth(resultsWidth)
        if !view.textView.string.utf16.elementsEqual(document.utf16) {
            view.replaceDocument(with: document)
        }
        context.coordinator.update(using: services, locale: locale)
    }

    static func dismantleNSView(_ view: TallyEditorView, coordinator: Coordinator) {
        // The selection goes with the editor, and so does its readout.
        view.onSelectionTotalChange?(nil)
        coordinator.onRateUsageChange?(RateUsage())
        view.textView.delegate = nil
        coordinator.stop()
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        weak var view: TallyEditorView?
        var document: Binding<String>?
        /// Hears, in the same turn as the results appear, which rates they were worked out with.
        var onRateUsageChange: ((RateUsage) -> Void)?
        private var services: Services?
        private var locale: Locale?
        private var scheduledDocument: String?
        /// The view's text revision when `scheduledDocument` was scheduled. The same text at a later
        /// revision is evaluated again, since the view only trusts results for its current revision.
        private var scheduledTextRevision: Int?
        private var publishedDocument: String?
        private var publishedRevision: Int?
        private var revision = 0
        private var evaluation: Task<Void, Never>?

        deinit {
            evaluation?.cancel()
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            publishEdit(of: textView)
        }

        // A composition can end without changing the text, when the user clicks elsewhere or leaves.
        func textViewDidChangeSelection(_ notification: Notification) {
            guard view?.isHoldingEdit == true else { return }
            // The text view is still in the middle of its own edit here.
            DispatchQueue.main.async { [weak self] in self?.publishHeldEdit() }
        }

        func textDidEndEditing(_ notification: Notification) {
            publishHeldEdit()
        }

        private func publishHeldEdit() {
            guard let view, view.isHoldingEdit else { return }
            publishEdit(of: view.textView)
        }

        /// Renumbers references first, so the note never stores or calculates with a stale number and
        /// one undo restores both.
        private func publishEdit(of textView: NSTextView) {
            guard view?.settleReferences() != false else {
                hold()
                return
            }
            guard let services, let locale else { return }
            let source = textView.string
            evaluate(source, using: services, locale: locale)
            document?.wrappedValue = source
        }

        /// Drops a running evaluation, whose positions no longer match the text.
        private func hold() {
            evaluation?.cancel()
            revision += 1
            scheduledDocument = nil
        }

        func update(using services: Services, locale: Locale) {
            guard let view else { return }
            if self.services?.id != services.id || self.locale != locale || view.selectionTotaling == nil {
                view.selectionTotaling = SelectionTotaling(context: services.context, formatter: services.formatter, locale: locale)
            }
            if view.isHoldingEdit {
                self.services = services
                self.locale = locale
            } else {
                evaluate(view.textView.string, using: services, locale: locale)
            }
        }

        func evaluate(_ source: String, using services: Services, locale: Locale) {
            let textRevision = view?.textRevision
            if self.services?.id == services.id, self.locale == locale, scheduledTextRevision == textRevision,
               scheduledDocument?.utf16.elementsEqual(source.utf16) == true {
                return
            }
            self.services = services
            self.locale = locale
            scheduledDocument = source
            scheduledTextRevision = textRevision
            evaluation?.cancel()
            revision += 1
            let currentRevision = revision
            // Keep showing the previous results and colors (moved with the edit by the view)
            // until this pass publishes; clearing them here blanked the editor on every keystroke.

            evaluation = Task.detached(priority: .userInitiated) { [weak self] in
                do {
                    try await Task.sleep(for: .milliseconds(40))
                    let results = try services.evaluator.evaluate(source, context: services.context)
                    let presentation = try EditorPresentation(results: results, formatter: services.formatter, locale: locale)
                    let rates = RateUsage(of: results, shownBy: presentation, rates: services.context.exchangeRates)
                    try Task.checkCancellation()
                    await self?.publish(presentation, rates: rates, of: source, textRevision: textRevision, for: currentRevision)
                } catch {
                    // A cancelled or failed pass leaves the previous presentation in place.
                }
            }
        }

        func stop() {
            evaluation?.cancel()
            evaluation = nil
            revision += 1
            view = nil
            document = nil
            onRateUsageChange = nil
        }

        /// Whether the gutter and colors show the evaluation of `source`, and no newer one is on its way.
        func hasPublished(_ source: String) -> Bool {
            publishedRevision == revision && publishedDocument?.utf16.elementsEqual(source.utf16) == true
        }

        private func publish(
            _ presentation: EditorPresentation, rates: RateUsage, of source: String, textRevision: Int?, for currentRevision: Int
        ) {
            guard revision == currentRevision else { return }
            publishedDocument = source
            publishedRevision = currentRevision
            view?.show(presentation, forTextRevision: textRevision)
            onRateUsageChange?(rates)
        }
    }
}
