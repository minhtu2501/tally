import SwiftUI

/// The bottom of the full window: the save status, the selection readout, and the Rates and Prices button.
struct TallyWindowFooter: View {
    let workspace: TallyWorkspace

    var body: some View {
        TallyFooter(workspace: workspace, surface: .workspace, spacing: 6) {
            if let status = workspace.exportStatus {
                Label(status.message, systemImage: status.symbol)
            } else if workspace.library.selected != nil, !workspace.library.hasUnsavedNotes {
                Label("Saved on this Mac", systemImage: "checkmark.circle")
            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 10)
    }
}

/// The row at the bottom of the full window and of the quick notepad: a message, the selection readout, and
/// the Rates and Prices button.
struct TallyFooter<Message: View>: View {
    let workspace: TallyWorkspace
    let surface: TallyWorkspace.Surface
    let spacing: CGFloat
    @ViewBuilder let message: Message

    var body: some View {
        // The stacks make each part one view, also while it is empty.
        FooterLayout(spacing: spacing) {
            HStack { message }
                .lineLimit(1)
            ZStack { SelectionTotalReadout(workspace: workspace, surface: surface) }
            ZStack { SelectionTotalRoom(workspace: workspace, surface: surface) }
            MarketStatusControl(workspace: workspace, surface: surface)
                .fixedSize()
        }
        .font(.caption)
        .foregroundStyle(.dimmed)
    }
}

/// Places the message, the readout, the room the readout needs at least, and the button. The button keeps its
/// full width at the trailing edge. The message is at the leading edge and the readout is centered between
/// the two, so nothing moves when it comes and goes. Only when the readout would get less than it needs is
/// the message shortened.
private struct FooterLayout: Layout {
    let spacing: CGFloat
    /// Between the message and the button while there is no readout.
    private let gap: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        // Without the readout, which must not make the window ask for more when it appears.
        let ideal = sizes[0].width + gap + sizes[3].width + 2 * spacing
        return CGSize(width: max(proposal.width ?? ideal, sizes[3].width), height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let message = subviews[0], readout = subviews[1], room = subviews[2], button = subviews[3]
        button.place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)

        let end = bounds.maxX - button.sizeThatFits(.unspecified).width - spacing
        let free = end - bounds.minX - spacing - max(gap, room.sizeThatFits(.unspecified).width.rounded(.up))
        let width = min(message.sizeThatFits(.unspecified).width, max(message.sizeThatFits(.zero).width, free))
        message.place(
            at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: width, height: nil)
        )

        let start = bounds.minX + (width > 0 ? width + spacing : 0)
        readout.place(
            at: CGPoint(x: (start + end) / 2, y: bounds.midY), anchor: .center,
            proposal: ProposedViewSize(width: max(0, end - start), height: nil)
        )
        room.place(at: bounds.origin, proposal: .zero)
    }
}

/// The footer's Rates and Prices button, at the trailing edge of the full window and of the quick notepad.
/// Its icon warns when something the note uses isn't current; a click shows the status lines.
struct MarketStatusControl: View {
    let workspace: TallyWorkspace
    let surface: TallyWorkspace.Surface

    var body: some View {
        let status = workspace.marketStatus(on: surface)
        HStack(spacing: 8) {
            // CoinGecko's terms ask for its credit beside its data, so it doesn't wait for a click.
            if status.showsCoinGeckoCredit {
                CoinGeckoCredit()
            }
            MarketStatusButton(content: status.button) {
                workspace.toggleMarketStatus(on: surface)
            }
            .popover(
                isPresented: Binding(
                    get: { workspace.marketStatusSurface == surface },
                    set: { if !$0, workspace.marketStatusSurface == surface { workspace.marketStatusSurface = nil } }
                ),
                arrowEdge: .top
            ) {
                MarketStatusDetails(workspace: workspace, surface: surface)
            }
        }
    }
}

struct MarketStatusButton: View {
    let content: MarketStatusSummary.Button
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: content.symbol)
                .imageScale(.medium)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .help(content.summary)
        .accessibilityLabel(content.label)
        .accessibilityValue(content.summary)
    }
}

/// The popover the Rates and Prices button opens: one row per status line, then where the data comes from.
struct MarketStatusDetails: View {
    /// A long list of missing prices scrolls beyond this, so the popover fits on any screen with the link
    /// and the button in view.
    static let tallestRows: CGFloat = 420

    let workspace: TallyWorkspace
    let surface: TallyWorkspace.Surface

    var body: some View {
        let status = workspace.marketStatus(on: surface)
        let theme = workspace.preferences.colorTheme
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .vertical) {
                rows(of: status)
                ScrollView { rows(of: status) }
            }
            .frame(maxHeight: Self.tallestRows)
            Divider()
            HStack {
                Link("Data sources and privacy", destination: URL(string: "https://github.com/minhtu2501/tally#data-sources-and-privacy")!)
                Spacer()
                Button("Refresh Rates") {
                    workspace.refreshRates()
                    workspace.checkMarketPrices()
                }
                .disabled(workspace.isRefreshing)
            }
        }
        .font(.callout)
        .padding(16)
        .frame(width: 380, alignment: .leading)
        .themed(theme)
        .themedBackground(theme)
    }

    private func rows(of status: MarketStatusSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(status.rows) { row in
                MarketStatusRow(row: row)
            }
            if let hint = status.coinHint {
                Text(hint)
                    .foregroundStyle(.dimmed)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One status line in the popover, with the same words, icon and help as the footer line it replaces.
struct MarketStatusRow: View {
    let row: MarketStatusSummary.Row

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: row.symbol)
                .foregroundStyle(.dimmed)
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(row.title)
                    .fontWeight(.medium)
                    .fixedSize(horizontal: false, vertical: true)
                if row.showsCoinGeckoCredit {
                    CoinGeckoCredit()
                }
                ForEach(row.details, id: \.self) { detail in
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.dimmed)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .help(row.help)
        .accessibilityElement(children: .contain)
    }
}
