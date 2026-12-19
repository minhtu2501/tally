import AppKit
import Observation
import SwiftUI

/// Holds one rename session for a target notepad (current or non-current) with fresh draft state
/// on every open, avoiding stale text or empty SwiftUI alert fields.
@MainActor
@Observable
final class NoteRenameFlow {
    struct Session: Identifiable, Equatable {
        let id: UUID
        let noteID: UUID
        let originalTitle: String
    }

    private let library: NoteLibrary
    private(set) var session: Session?
    var draft = ""

    init(library: NoteLibrary) {
        self.library = library
    }

    var isPresented: Bool { session != nil }

    var canConfirm: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func begin(_ note: TallyNote) {
        let liveNote = library.notes.first(where: { $0.id == note.id }) ?? note
        draft = liveNote.title
        session = Session(id: UUID(), noteID: liveNote.id, originalTitle: liveNote.title)
    }

    func cancel() {
        session = nil
        draft = ""
    }

    /// Renames the target note when the trimmed draft is non-empty; blank input preserves the
    /// existing title. Always clears the active session.
    @discardableResult
    func confirm() -> Bool {
        guard let session else { return false }
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let note = library.notes.first(where: { $0.id == session.noteID }) else {
            cancel()
            return false
        }
        library.rename(note, to: trimmed)
        cancel()
        return true
    }
}

struct NoteRenameSheet: View {
    @Bindable var flow: NoteRenameFlow
    let theme: ColorTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Rename Notepad")
                .font(.headline)

            RenameTitleField(
                text: $flow.draft,
                placeholder: "Name",
                onSubmit: { _ = flow.confirm() },
                onCancel: { flow.cancel() }
            )
            .frame(height: 24)

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") {
                    flow.cancel()
                }
                .keyboardShortcut(.cancelAction)

                Button {
                    _ = flow.confirm()
                } label: {
                    Text("Rename")
                        .foregroundStyle(flow.canConfirm ? .white : .secondary)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!flow.canConfirm)
            }
        }
        .padding(18)
        .frame(width: 320)
        .themed(theme)
        .themedBackground(theme)
    }
}

/// Native NSTextField that prefills immediately, focuses and selects the entire title on open,
/// and forwards Return/Escape while leaving active IME composition (such as Vietnamese) intact.
struct RenameTitleField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let onSubmit: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> SelectAllTextField {
        let field = SelectAllTextField()
        field.placeholderString = placeholder
        field.isBordered = true
        field.isBezeled = true
        field.bezelStyle = .roundedBezel
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.lineBreakMode = .byTruncatingTail
        field.font = .systemFont(ofSize: NSFont.systemFontSize)
        field.delegate = context.coordinator
        field.stringValue = text
        field.setAccessibilityLabel("Notepad Name")
        return field
    }

    func updateNSView(_ field: SelectAllTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text {
            field.stringValue = text
        }
        field.placeholderString = placeholder
    }

    @MainActor
    final class SelectAllTextField: NSTextField {
        private var didRequestInitialFocus = false
        var didReceiveUserEdit = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil, !didRequestInitialFocus else { return }
            didRequestInitialFocus = true
            focusAndSelectAll()
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.didReceiveUserEdit else { return }
                self.focusAndSelectAll()
            }
        }

        func focusAndSelectAll() {
            guard let window else { return }
            if window.firstResponder !== currentEditor() {
                window.makeFirstResponder(self)
            }
            let length = (stringValue as NSString).length
            if let editor = currentEditor() as? NSTextView {
                editor.selectedRange = NSRange(location: 0, length: length)
            } else {
                selectText(nil)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: RenameTitleField

        init(_ parent: RenameTitleField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? SelectAllTextField else { return }
            field.didReceiveUserEdit = true
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            guard !textView.hasMarkedText() else { return false }
            switch commandSelector {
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
