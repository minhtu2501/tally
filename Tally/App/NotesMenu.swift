import Observation
import SwiftUI

/// What the notes dropdown lists: most recently saved first, the current note checked,
/// optionally narrowed by a search query.
struct NotesMenuModel: Equatable {
    struct Entry: Identifiable, Equatable {
        let id: UUID
        let title: String
        let modified: Date
        let isCurrent: Bool
    }

    /// Show a search field once the list no longer fits at a glance.
    static let searchThreshold = 8

    let entries: [Entry]
    let showsSearch: Bool

    init(notes: [(id: UUID, title: String, modified: Date)], selectedID: UUID?, query: String = "") {
        showsSearch = notes.count >= Self.searchThreshold
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        entries = notes
            .filter { needle.isEmpty || $0.title.localizedStandardContains(needle) }
            .sorted { NoteLibrary.isMoreRecent(($0.id, $0.modified), ($1.id, $1.modified)) }
            .map { Entry(id: $0.id, title: $0.title, modified: $0.modified, isCurrent: $0.id == selectedID) }
    }

    @MainActor
    init(library: NoteLibrary, query: String = "") {
        self.init(
            notes: library.notes.map { ($0.id, $0.title, $0.modified) },
            selectedID: library.selectedID, query: query
        )
    }
}

/// Toolbar button that opens the notes list as a dropdown beneath it.
struct NotesMenuButton: View {
    let workspace: TallyWorkspace
    var theme = ColorTheme.standard
    let rename: (TallyNote) -> Void
    var delete: (UUID) -> Void = { _ in }

    private var library: NoteLibrary { workspace.library }

    @State private var isOpen = false

    var body: some View {
        Button {
            isOpen.toggle()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "note.text")
                Text(library.selected?.title ?? "Notepads")
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 180)
                    .fixedSize(horizontal: true, vertical: false)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.dimmed)
            }
            .padding(.horizontal, 4)
        }
        .help("Switch Notepad")
        .accessibilityLabel("Notepads")
        .accessibilityValue(library.selected?.title ?? "")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            NotesMenuList(workspace: workspace, theme: theme) { action in
                isOpen = false
                // Present the rename or delete alert after the popover has closed.
                switch action {
                case .rename(let note): DispatchQueue.main.async { rename(note) }
                case .delete(let id): DispatchQueue.main.async { delete(id) }
                case .switched, .created: break
                }
            }
        }
    }
}

struct NotesMenuList: View {
    enum Action { case switched, created, rename(TallyNote), delete(UUID) }

    let workspace: TallyWorkspace
    let theme: ColorTheme
    let finish: (Action) -> Void

    private var library: NoteLibrary { workspace.library }

    @State private var query = ""
    @State private var hovered: UUID?
    @FocusState private var searchFocused: Bool

    private static let rowHeight: CGFloat = 26

    var body: some View {
        let model = NotesMenuModel(library: library, query: query)
        VStack(alignment: .leading, spacing: 0) {
            if model.showsSearch {
                TextField("Search Notepads", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .focused($searchFocused)
                    .onSubmit { if let first = model.entries.first { choose(first.id) } }
                    .padding([.horizontal, .top], 10)
                    .padding(.bottom, 4)
                    .onAppear { searchFocused = true }
            }
            if model.entries.isEmpty {
                Text("No Matching Notepads")
                    .foregroundStyle(.dimmed)
                    .frame(maxWidth: .infinity, minHeight: 44)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(model.entries) { entry in row(entry) }
                    }
                    .padding(5)
                    .background(ThinScrollersAttachment())
                }
                .frame(height: min(CGFloat(model.entries.count) * Self.rowHeight + 10, 320))
            }
            Divider()
            VStack(spacing: 0) {
                MenuActionRow(title: "New Notepad", systemImage: "plus", shortcut: "⌘N") {
                    library.create()
                    finish(.created)
                }
                TemplateMenuRow(workspace: workspace) { finish(.created) }
                if let note = library.selected {
                    MenuActionRow(title: "Rename “\(note.title)”…", systemImage: "pencil", shortcut: nil) { finish(.rename(note)) }
                    MenuActionRow(title: "Delete “\(note.title)”…", systemImage: "trash", shortcut: nil) { finish(.delete(note.id)) }
                }
            }
            .padding(5)
        }
        .frame(width: 290)
        .themed(theme)
        .themedBackground(theme)
    }

    private func row(_ entry: NotesMenuModel.Entry) -> some View {
        let highlighted = hovered == entry.id
        let secondary = highlighted ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.dimmed)
        return HStack(spacing: 0) {
            Button { choose(entry.id) } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .opacity(entry.isCurrent ? 1 : 0)
                        .frame(width: 14)
                    Text(entry.title)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 8)
                    if !highlighted {
                        Text(entry.modified, format: .relative(presentation: .named, unitsStyle: .abbreviated))
                            .font(.caption)
                            .foregroundStyle(secondary)
                            .lineLimit(1)
                    } else if let shortcut = shortcutLabel(entry) {
                        Text(shortcut).foregroundStyle(secondary)
                    }
                }
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(entry.isCurrent ? .isSelected : [])
            if highlighted {
                Button { finish(.delete(entry.id)) } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 22, height: Self.rowHeight)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Delete “\(entry.title)”…")
                .accessibilityLabel("Delete \(entry.title)")
            }
        }
        .foregroundStyle(highlighted ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .padding(.horizontal, 6)
        .frame(height: Self.rowHeight)
        .background {
            RoundedRectangle(cornerRadius: 5)
                .fill(highlighted ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear))
        }
        .onHover { hovered = $0 ? entry.id : (hovered == entry.id ? nil : hovered) }
        .contextMenu {
            Button("Rename…") {
                if let note = library.notes.first(where: { $0.id == entry.id }) { finish(.rename(note)) }
            }
            Divider()
            Button("Delete…", role: .destructive) { finish(.delete(entry.id)) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Rename") {
            if let note = library.notes.first(where: { $0.id == entry.id }) { finish(.rename(note)) }
        }
        .accessibilityAction(named: "Delete") { finish(.delete(entry.id)) }
    }

    /// Shows ⌘1–⌘9 beside the first nine notes, matching the Notepads menu. Hidden while searching.
    private func shortcutLabel(_ entry: NotesMenuModel.Entry) -> String? {
        guard query.isEmpty, let index = library.recentNotes.firstIndex(where: { $0.id == entry.id }),
              NoteShortcuts.digits.contains(index + 1) else { return nil }
        return "⌘\(index + 1)"
    }

    private func choose(_ id: UUID) {
        library.select(id)
        finish(.switched)
    }
}

private struct MenuActionRow: View {
    let title: String
    let systemImage: String
    let shortcut: String?
    let perform: () -> Void

    @State private var hovered = false

    var body: some View {
        Button(action: perform) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 14)
                Text(title).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 8)
                if let shortcut {
                    Text(shortcut)
                        .foregroundStyle(hovered ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.dimmed))
                }
            }
            .foregroundStyle(hovered ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 6)
            .frame(height: 26)
            .background {
                RoundedRectangle(cornerRadius: 5)
                    .fill(hovered ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

/// "New from Template" in the notes dropdown: a row like "New Notepad" that lists the templates as a menu.
private struct TemplateMenuRow: View {
    let workspace: TallyWorkspace
    let then: () -> Void

    @State private var hovered = false

    var body: some View {
        NoteTemplateMenu(place: .notesDropdown, workspace: workspace, then: then) {
            HStack(spacing: 6) {
                // The icon and chevron are decoration: without hiding them, accessibility lists the row as three
                // menu buttons with one label.
                Image(systemName: "doc.badge.plus")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 14)
                    .accessibilityHidden(true)
                Text("New from Template").lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(hovered ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.dimmed))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(hovered ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 6)
            .frame(height: 26)
            .background {
                RoundedRectangle(cornerRadius: 5)
                    .fill(hovered ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear))
            }
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .onHover { hovered = $0 }
        .accessibilityLabel("New from Template")
    }
}

/// ⌘1–⌘9 open the first nine notes in the dropdown's order.
enum NoteShortcuts {
    static let digits = 1...9

    /// The note a ⌘digit shortcut opens, or nil while Settings records a shortcut or past the list.
    @MainActor
    static func target(digit: Int, in library: NoteLibrary, isRecordingShortcut: Bool = false) -> UUID? {
        guard !isRecordingShortcut, digits.contains(digit) else { return nil }
        let recent = library.recentNotes
        return recent.indices.contains(digit - 1) ? recent[digit - 1].id : nil
    }

    static func keyEquivalent(for digit: Int) -> KeyEquivalent {
        KeyEquivalent(Character(String(digit)))
    }
}

/// Holds the note awaiting confirmation; nothing is deleted until `confirm()`.
@MainActor
@Observable
final class NoteDeletionFlow {
    struct Prompt: Equatable {
        let noteID: UUID
        let title: String
        let message: String
        let confirmLabel: String

        init(noteID: UUID, noteTitle: String) {
            self.noteID = noteID
            title = "Delete “\(noteTitle)”?"
            message = "The notepad moves to the Trash. You can restore its file from the Trash, but Tally won’t show it again unless you put it back in the Notes folder."
            confirmLabel = "Move to Trash"
        }
    }

    private let library: NoteLibrary
    private(set) var pendingID: UUID?

    init(library: NoteLibrary) {
        self.library = library
    }

    var prompt: Prompt? {
        guard let pendingID, let note = library.notes.first(where: { $0.id == pendingID }) else { return nil }
        return Prompt(noteID: pendingID, noteTitle: note.title)
    }

    var isPresented: Bool {
        get { prompt != nil }
        set { if !newValue { cancel() } }
    }

    func request(_ id: UUID) {
        guard library.notes.contains(where: { $0.id == id }) else { return }
        pendingID = id
    }

    func cancel() {
        pendingID = nil
    }

    /// Deletes the note the prompt named, even if the alert already cleared `pendingID`
    /// while dismissing. Returns whether a note was deleted.
    @discardableResult
    func confirm(_ prompt: Prompt) -> Bool {
        pendingID = nil
        return library.delete(prompt.noteID)
    }
}
