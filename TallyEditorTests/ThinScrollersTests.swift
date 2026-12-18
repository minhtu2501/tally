import AppKit
import SwiftUI
import XCTest

/// The editor and notes dropdown keep thin, auto-hiding overlay scrollers even when macOS prefers legacy ones.
@MainActor
final class ThinScrollersTests: XCTestCase {
    private func makeEditor(lines: Int) -> (TallyEditorView, NSScrollView) {
        let view = TallyEditorView()
        view.frame = NSRect(x: 0, y: 0, width: 720, height: 400)
        view.setFont(.monospacedSystemFont(ofSize: 15, weight: .regular))
        view.replaceDocument(with: (0..<lines).map { "\($0) + 1" }.joined(separator: "\n"))
        view.layoutSubtreeIfNeeded()
        return (view, view.subviews.compactMap { $0 as? NSScrollView }[0])
    }

    private func assertThin(_ scrollView: NSScrollView, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(scrollView.scrollerStyle, .overlay, file: file, line: line)
        XCTAssertTrue(scrollView.autohidesScrollers, file: file, line: line)
        XCTAssertEqual(scrollView.verticalScroller?.scrollerStyle, .overlay, file: file, line: line)
        XCTAssertEqual(scrollView.verticalScroller?.controlSize, .small, file: file, line: line)
        // Overlay scrollers float over the content and reserve no width.
        XCTAssertEqual(scrollView.contentSize.width, scrollView.frame.width, accuracy: 0.5, file: file, line: line)
    }

    private func changePreference() {
        NotificationCenter.default.post(name: NSScroller.preferredScrollerStyleDidChangeNotification, object: nil)
        // The observers answer on the main queue, in order, so this block runs after them.
        var answered = false
        DispatchQueue.main.async { answered = true }
        waitUntil("the observers") { answered }
    }

    func testEditorUsesThinOverlayScroller() throws {
        let (view, scrollView) = makeEditor(lines: 1_000)
        assertThin(scrollView)
        XCTAssertFalse(scrollView.hasHorizontalScroller)
        XCTAssertGreaterThan(view.textView.frame.height, scrollView.contentSize.height)
        // The scroller fits in the text's trailing inset, so it never covers text or results.
        let scroller = try XCTUnwrap(scrollView.verticalScroller)
        XCTAssertLessThanOrEqual(scroller.frame.width, view.textView.textContainerInset.width)
    }

    func testEditorStaysThinAfterPreferenceChange() {
        let (_, scrollView) = makeEditor(lines: 1_000)
        changePreference()
        assertThin(scrollView)

        // What AppKit does when the preference becomes "Always".
        scrollView.scrollerStyle = .legacy
        assertThin(scrollView)
        changePreference()
        scrollView.layoutSubtreeIfNeeded()
        assertThin(scrollView)
    }

    func testSwiftUIScrollViewStaysThin() throws {
        let host = NSHostingView(rootView: ScrollView {
            Color.clear.frame(height: 2_000).background(ThinScrollersAttachment())
        })
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 290, height: 320), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        func find(_ view: NSView) -> NSScrollView? {
            view as? NSScrollView ?? view.subviews.lazy.compactMap(find).first
        }
        waitUntil("the scroll view") { find(host)?.verticalScroller?.controlSize == .small }
        let scrollView = try XCTUnwrap(find(host))
        assertThin(scrollView)
        scrollView.scrollerStyle = .legacy
        changePreference()
        assertThin(scrollView)
    }
}
