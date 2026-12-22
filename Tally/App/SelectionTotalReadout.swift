import SwiftUI

/// `3 lines · Sum 500.000 ₫ · Avg 166.666,67 ₫` in a footer, for the lines selected in the open note.
/// Reads the workspace itself, so a new selection redraws only this view.
struct SelectionTotalReadout: View {
    let workspace: TallyWorkspace
    let surface: TallyWorkspace.Surface

    var body: some View {
        if let note = workspace.library.selectedID, let total = workspace.selectionTotal(on: surface) {
            // A click or a menu item runs later; it copies what the readout holds then, if anything.
            SelectionTotalLabel(total: total) { name in
                workspace.copySelectionTotal(named: name, on: surface, of: note)
            }
        }
    }
}

/// As wide as the narrowest form of the readout, and never drawn. The footer keeps this much room for it.
struct SelectionTotalRoom: View {
    let workspace: TallyWorkspace
    let surface: TallyWorkspace.Surface

    var body: some View {
        if let narrowest = workspace.selectionTotal(on: surface)?.layouts.last {
            Text(SelectionTotal.text(of: narrowest)).fixedSize().hidden()
        }
    }
}

struct SelectionTotalLabel: View {
    let total: SelectionTotal
    /// Copies the value named `sum` or `average`.
    let copy: (_ name: String) -> Void

    var body: some View {
        // Narrow footers drop the count, then the average. The tooltip and the context menu keep both values.
        let layouts = total.layouts
        ViewThatFits(in: .horizontal) {
            ForEach(layouts.indices, id: \.self) { index in
                readout(layouts[index], isLast: index == layouts.count - 1)
            }
        }
        .lineLimit(1)
        .help(total.help())
        .contextMenu {
            ForEach(total.copies, id: \.name) { value in
                Button(value.title) { copy(value.name) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(total.accessibilityText)
    }

    /// The last layout is shortened with `…` rather than overflowing the space between its neighbours.
    @ViewBuilder
    private func readout(_ pieces: [SelectionTotal.Piece], isLast: Bool) -> some View {
        let row = HStack(spacing: 4) {
            ForEach(pieces.indices, id: \.self) { index in
                if index > 0 { Text("·").accessibilityHidden(true) }
                piece(pieces[index])
            }
        }
        if isLast {
            row.truncationMode(.middle)
        } else {
            row.fixedSize()
        }
    }

    @ViewBuilder
    private func piece(_ piece: SelectionTotal.Piece) -> some View {
        switch piece {
        case .text(let text):
            Text(text)
        case .copy(let value):
            Button {
                copy(value.name)
            } label: {
                Text("\(value.label) ").foregroundStyle(.dimmed) + Text(value.value).foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .help(total.help())
            .accessibilityLabel("\(value.name.capitalized), \(value.value)")
            .accessibilityHint("Copies the \(value.name)")
            // Clicking a footer button must leave the caret and selection in the editor.
            .focusable(false)
        }
    }
}
