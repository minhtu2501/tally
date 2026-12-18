import AppKit
import SwiftUI

/// Keeps a scroll view on a thin vertical overlay scroller that shows while scrolling, fades when idle
/// and stays away when the content fits, whatever macOS prefers.
///
/// With a mouse connected, or "Show scroll bars: Always", AppKit puts scroll views back on the wide
/// legacy style, both at creation and whenever that preference changes. Legacy scrollers also reserve
/// width, so the style is restored as soon as it changes.
@MainActor
final class ThinScrollers {
    private weak var scrollView: NSScrollView?
    private var styleObservation: NSKeyValueObservation?
    private var preferenceObserver: (any NSObjectProtocol)?

    init(_ scrollView: NSScrollView) {
        self.scrollView = scrollView
        apply()
        styleObservation = scrollView.observe(\.scrollerStyle) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.apply() }
        }
        preferenceObserver = NotificationCenter.default.addObserver(
            forName: NSScroller.preferredScrollerStyleDidChangeNotification, object: nil, queue: nil
        ) { [weak self] _ in
            // AppKit observes the same notification, possibly after this observer.
            DispatchQueue.main.async { self?.apply() }
        }
    }

    deinit {
        if let preferenceObserver { NotificationCenter.default.removeObserver(preferenceObserver) }
    }

    func apply() {
        guard let scrollView else { return }
        if scrollView.scrollerStyle != .overlay { scrollView.scrollerStyle = .overlay }
        if !scrollView.autohidesScrollers { scrollView.autohidesScrollers = true }
        if let scroller = scrollView.verticalScroller, scroller.controlSize != .small { scroller.controlSize = .small }
    }
}

/// Place behind the content of a SwiftUI `ScrollView` to give it the editor's scrollers.
struct ThinScrollersAttachment: NSViewRepresentable {
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) { view.attach() }

    final class Probe: NSView {
        private var scrollers: ThinScrollers?
        private weak var attached: NSScrollView?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            attach()
        }

        override func layout() {
            super.layout()
            attach()
        }

        func attach() {
            guard let scrollView = enclosingScrollView else { return }
            if scrollView !== attached {
                attached = scrollView
                scrollers = ThinScrollers(scrollView)
            } else {
                scrollers?.apply()
            }
        }
    }
}
