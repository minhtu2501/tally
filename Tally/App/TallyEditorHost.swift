import AppKit
import SwiftUI

/// Retained by the workspace for the life of a note's editing session.
@MainActor
final class TallyEditorHost: NSHostingView<TallyEditor> {
    private var noteUndoManager: UndoManager?
    private var isSelected = false
    private var pendingReveal: (range: NSRange, showIndicator: Bool)?

    override var undoManager: UndoManager? { noteUndoManager }

    required init(rootView: TallyEditor) {
        super.init(rootView: rootView)
        sizingOptions = []
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(rootView:)") }

    var editor: NSTextView? { findEditor(in: self) }

    override func layout() {
        super.layout()
        editor?.allowsUndo = false
        if pendingReveal != nil, isSelected, window != nil {
            DispatchQueue.main.async { [weak self] in
                self?.applyPendingRevealIfReady()
            }
        }
    }

    func useUndoManager(_ manager: UndoManager) {
        noteUndoManager = manager
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        focusIfSelected()
        applyPendingRevealIfReady()
    }

    func setSelected(_ selected: Bool) {
        guard isSelected != selected else {
            if selected { applyPendingRevealIfReady() }
            return
        }
        isSelected = selected
        if selected {
            focusIfSelected()
            applyPendingRevealIfReady()
        } else {
            pendingReveal = nil
        }
    }

    private func focusIfSelected() {
        guard isSelected, let window else { return }
        // The representable may lay out its NSTextView after this view is attached.
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, self.isSelected, let window, self.window === window, window.attachedSheet == nil else { return }
            self.focusEditor()
        }
    }

    func reveal(range: NSRange, showIndicator: Bool = true) {
        pendingReveal = (range, showIndicator)
        applyPendingRevealIfReady()
    }

    func clearPendingReveal() {
        pendingReveal = nil
    }

    private func applyPendingRevealIfReady() {
        guard let reveal = pendingReveal, isSelected, let window, window.attachedSheet == nil else { return }
        layoutSubtreeIfNeeded()
        guard let editorView = findEditorView(in: self), !editorView.bounds.isEmpty else { return }
        pendingReveal = nil
        editorView.revealRange(reveal.range, showIndicator: reveal.showIndicator)
        focusEditor()
        // A dismissing popover can briefly reclaim first responder after this turn; keep editor focused.
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, self.isSelected, let window, self.window === window, window.attachedSheet == nil else { return }
            self.focusEditor()
        }
    }

    func focusEditor() {
        layoutSubtreeIfNeeded()
        if let editor {
            editor.allowsUndo = false
            window?.makeFirstResponder(editor)
        }
    }

    func synchronize(_ text: String) {
        guard let view = findEditorView(in: self) else { return }
        view.textView.allowsUndo = false
        if !view.textView.string.utf16.elementsEqual(text.utf16) {
            view.replaceDocument(with: text)
        }
    }

    func insertCurrency(_ code: String) {
        guard let editor else { return }
        window?.makeFirstResponder(editor)
        editor.insertText(code, replacementRange: editor.selectedRange())
    }

    private func findEditor(in view: NSView) -> NSTextView? {
        findEditorView(in: view)?.textView
    }

    private func findEditorView(in view: NSView) -> TallyEditorView? {
        if let editor = view as? TallyEditorView { return editor }
        for child in view.subviews {
            if let editor = findEditorView(in: child) { return editor }
        }
        return nil
    }
}

struct NoteEditor: NSViewRepresentable {
    let host: TallyEditorHost
    let content: TallyEditor
    let text: String
    let isSelected: Bool
    var onSelect: ((TallyEditorHost) -> Void)? = nil

    func makeNSView(context: Context) -> TallyEditorHost { host }

    func updateNSView(_ view: TallyEditorHost, context: Context) {
        view.rootView = content
        view.synchronize(text)
        view.setSelected(isSelected)
        if isSelected { onSelect?(view) }
    }
}
