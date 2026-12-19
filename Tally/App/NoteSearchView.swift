import AppKit
import SwiftUI

/// Toolbar button that opens cross-notepad search as a popover beneath it.
struct NoteSearchButton: View {
    let workspace: TallyWorkspace
    var theme = ColorTheme.standard

    var body: some View {
        Button {
            workspace.isSearchPresented.toggle()
        } label: {
            Label("Search Notepads", systemImage: "magnifyingglass")
        }
        .help("Search All Notepads (⇧⌘F)")
        .accessibilityLabel("Search All Notepads")
        .popover(
            isPresented: Binding(
                get: { workspace.isSearchPresented },
                set: { workspace.isSearchPresented = $0 }
            ),
            arrowEdge: .bottom
        ) {
            NoteSearchPopover(workspace: workspace, theme: theme) {
                workspace.isSearchPresented = false
            }
        }
    }
}

struct NoteSearchPopover: View {
    let workspace: TallyWorkspace
    let theme: ColorTheme
    let dismiss: () -> Void

    @State private var model: NoteSearchModel
    @State private var hoveredID: String?

    init(workspace: TallyWorkspace, theme: ColorTheme = .standard, initialQuery: String = "", dismiss: @escaping () -> Void = {}) {
        self.workspace = workspace
        self.theme = theme
        self.dismiss = dismiss
        let searchModel = NoteSearchModel(workspace: workspace, onOpenSucceeded: dismiss)
        if !initialQuery.isEmpty {
            searchModel.query = initialQuery
            searchModel.refreshNow()
        }
        _model = State(initialValue: searchModel)
    }

    private struct LibraryStamp: Equatable {
        let id: UUID
        let title: String
        let modified: Date
    }

    private var libraryStamps: [LibraryStamp] {
        workspace.library.notes.map { LibraryStamp(id: $0.id, title: $0.title, modified: $0.modified) }
    }

    private var normalizedQuery: String {
        NoteSearchMatcher.normalizedQuery(model.query)
    }

    private static let rowHeight: CGFloat = 50
    private static let maxListHeight: CGFloat = 340

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchInputField(
                text: Binding(get: { model.query }, set: { model.query = $0 }),
                placeholder: "Search all notepads…",
                onMoveUp: { model.moveSelection(delta: -1) },
                onMoveDown: { model.moveSelection(delta: 1) },
                onSubmit: {
                    _ = model.openSelected()
                },
                onCancel: {
                    model.cancel()
                    dismiss()
                }
            )
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 8)

            Divider()

            if let staleNotice = model.staleNotice {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11, weight: .semibold))
                    Text(staleNotice)
                        .font(.caption)
                        .lineLimit(2)
                    Spacer()
                }
                .foregroundStyle(.dimmed)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                Divider()
            }

            content
        }
        .frame(width: 416)
        .themed(theme)
        .themedBackground(theme)
        .onChange(of: libraryStamps) {
            if !normalizedQuery.isEmpty {
                model.scheduleSearch()
            }
        }
        .onDisappear {
            model.cancel()
        }
    }

    @ViewBuilder
    private var content: some View {
        if normalizedQuery.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.dimmed)
                Text("Search All Notepads")
                    .font(.headline)
                let count = workspace.library.notes.count
                Text("Matches titles and lines across \(count) \(count == 1 ? "notepad" : "notepads").")
                    .font(.caption)
                    .foregroundStyle(.dimmed)
                Text("↑↓ Navigate · ↩ Open · Esc Close")
                    .font(.caption2)
                    .foregroundStyle(.dimmed)
                    .padding(.top, 2)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 132)
        } else if !model.hasCurrentResults {
            VStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Searching…")
                    .font(.caption)
                    .foregroundStyle(.dimmed)
            }
            .frame(maxWidth: .infinity, minHeight: 132)
        } else if model.results.hits.isEmpty {
            VStack(spacing: 6) {
                Text("No Matches for “\(model.results.query)”")
                    .font(.headline)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Text("Case is ignored; diacritics must match.")
                    .font(.caption)
                    .foregroundStyle(.dimmed)
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 132)
        } else {
            VStack(spacing: 0) {
                HStack {
                    Text(summaryText)
                        .font(.caption)
                        .foregroundStyle(.dimmed)
                    Spacer()
                    Text("↑↓ ↩")
                        .font(.caption2)
                        .foregroundStyle(.dimmed)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)

                Divider()

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(model.results.hits) { hit in
                                let selected = model.selectedHit?.id == hit.id
                                NoteSearchRow(
                                    hit: hit,
                                    isSelected: selected,
                                    isHovered: hoveredID == hit.id
                                ) {
                                    model.select(hitID: hit.id)
                                    _ = model.open(hit)
                                }
                                .id(hit.id)
                                .onHover { hovering in
                                    hoveredID = hovering ? hit.id : (hoveredID == hit.id ? nil : hoveredID)
                                }
                            }
                        }
                        .padding(6)
                        .background(ThinScrollersAttachment())
                    }
                    .frame(height: listHeight)
                    .onChange(of: model.selectedHitID) { _, id in
                        if let id {
                            proxy.scrollTo(id)
                        }
                    }
                }
            }
        }
    }

    private var listHeight: CGFloat {
        let contentHeight = CGFloat(model.results.hits.count) * (Self.rowHeight + 2) + 12
        return min(max(contentHeight, 64), Self.maxListHeight)
    }

    private var summaryText: String {
        let notes = model.results.matchingNoteCount
        let noteWord = notes == 1 ? "notepad" : "notepads"
        if model.results.isTruncated {
            return "Showing first \(model.results.hits.count) of \(model.results.totalMatchCount) matches in \(notes) \(noteWord)"
        }
        let matches = model.results.totalMatchCount
        let matchWord = matches == 1 ? "match" : "matches"
        return "\(matches) \(matchWord) in \(notes) \(noteWord)"
    }
}

private struct NoteSearchRow: View {
    let hit: NoteSearchHit
    let isSelected: Bool
    let isHovered: Bool
    let perform: () -> Void

    var body: some View {
        let secondary = isSelected ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.dimmed)
        Button(action: perform) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(NoteSearchHighlight.attributedText(
                        hit.noteTitle,
                        matchRange: hit.titleMatchRange,
                        baseFont: .system(size: 12.5, weight: .semibold),
                        highlightFont: .system(size: 12.5, weight: .bold),
                        isSelected: isSelected
                    ))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    Spacer(minLength: 8)
                    Text(locationLabel)
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(secondary)
                        .lineLimit(1)
                }

                switch hit.kind {
                case .body(_, _, _, let preview, let previewMatchRange):
                    Text(NoteSearchHighlight.attributedText(
                        preview,
                        matchRange: previewMatchRange,
                        baseFont: .system(size: 12, design: .monospaced),
                        highlightFont: .system(size: 12, weight: .bold, design: .monospaced),
                        isSelected: isSelected
                    ))
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.95)) : AnyShapeStyle(.primary.opacity(0.85)))
                    .lineLimit(1)
                    .truncationMode(.tail)

                case .title:
                    Text("Matches title · opens at start")
                        .font(.caption)
                        .foregroundStyle(secondary)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(rowFill)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityDescription)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var rowFill: AnyShapeStyle {
        if isSelected { return AnyShapeStyle(.tint) }
        if isHovered { return AnyShapeStyle(.primary.opacity(0.07)) }
        return AnyShapeStyle(.clear)
    }

    private var locationLabel: String {
        if let line = hit.lineNumber { return "Line \(line)" }
        return "Title"
    }

    private var accessibilityDescription: String {
        switch hit.kind {
        case .title:
            return "\(hit.noteTitle), title match"
        case .body(let lineNumber, _, _, let preview, _):
            return "\(hit.noteTitle), line \(lineNumber), \(preview)"
        }
    }
}

enum NoteSearchHighlight {
    static func attributedText(
        _ string: String,
        matchRange: NSRange?,
        baseFont: Font,
        highlightFont: Font,
        isSelected: Bool
    ) -> AttributedString {
        var attributed = AttributedString(string)
        attributed.font = baseFont

        guard let matchRange,
              matchRange.location >= 0,
              matchRange.length > 0,
              NSMaxRange(matchRange) <= string.utf16.count else {
            return attributed
        }

        let startUTF16 = String.Index(utf16Offset: matchRange.location, in: string)
        let endUTF16 = String.Index(utf16Offset: NSMaxRange(matchRange), in: string)
        guard let attrStart = AttributedString.Index(startUTF16, within: attributed),
              let attrEnd = AttributedString.Index(endUTF16, within: attributed),
              attrStart < attrEnd else {
            return attributed
        }

        attributed[attrStart..<attrEnd].font = highlightFont
        if isSelected {
            attributed[attrStart..<attrEnd].underlineStyle = .single
        } else {
            attributed[attrStart..<attrEnd].backgroundColor = Color.accentColor.opacity(0.18)
        }
        return attributed
    }
}

/// Native NSSearchField that forwards Up/Down/Return/Escape to search navigation
/// while leaving active IME composition untouched.
struct SearchInputField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onSubmit: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> FocusableSearchField {
        let field = FocusableSearchField()
        field.placeholderString = placeholder
        field.sendsSearchStringImmediately = true
        field.sendsWholeSearchString = false
        field.delegate = context.coordinator
        field.stringValue = text
        field.setAccessibilityLabel("Search All Notepads")
        return field
    }

    func updateNSView(_ field: FocusableSearchField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text {
            field.stringValue = text
        }
        field.placeholderString = placeholder
    }

    @MainActor
    final class FocusableSearchField: NSSearchField {
        private var didRequestInitialFocus = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil, !didRequestInitialFocus else { return }
            didRequestInitialFocus = true
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.window else { return }
                window.makeFirstResponder(self)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: SearchInputField

        init(_ parent: SearchInputField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSSearchField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            guard !textView.hasMarkedText() else { return false }
            switch commandSelector {
            case #selector(NSResponder.moveDown(_:)):
                parent.onMoveDown()
                return true
            case #selector(NSResponder.moveUp(_:)):
                parent.onMoveUp()
                return true
            case #selector(NSResponder.insertNewline(_:)):
                parent.onSubmit()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onCancel()
                return true
            default:
                return false
            }
        }
    }
}
