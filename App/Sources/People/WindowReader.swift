import AppKit
import SwiftUI

/// Hands `found` the window it is drawn in as it moves into one, for what
/// SwiftUI can't do with a window: bring it forward, or name it.
struct WindowReader: View {
    let found: (NSWindow) -> Void

    var body: some View {
        // No size: behind the window's content and as big as it, the
        // AppKit view took the clicks meant for the content.
        WindowReporter(found: found).frame(width: 0, height: 0)
    }
}

/// The AppKit view that says which window it moved into.
private struct WindowReporter: NSViewRepresentable {
    let found: (NSWindow) -> Void

    func makeNSView(context: Context) -> Reporter {
        Reporter(found: found)
    }

    func updateNSView(_ view: Reporter, context: Context) {}

    /// An empty view that says which window it moved into.
    final class Reporter: NSView {
        private let found: (NSWindow) -> Void

        init(found: @escaping (NSWindow) -> Void) {
            self.found = found
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { found(window) }
        }
    }
}

extension View {
    /// Names the popover this view fills, for VoiceOver to say what opened
    /// and for Apple's accessibility audit, which fails a popover with no
    /// description: SwiftUI leaves a popover's own window without a name,
    /// and a label on what it holds doesn't give it one.
    func popoverNamed(_ name: String) -> some View {
        background(WindowReader { $0.setAccessibilityLabel(name) })
    }
}

#Preview("Behind a view, drawing nothing") {
    Text("The window this is in is read, and nothing more is drawn.")
        .padding()
        .background(WindowReader { _ in })
}
