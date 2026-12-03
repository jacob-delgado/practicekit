import AppKit
import SwiftUI

extension View {
    /// Remembers the window's position and size under `name`, so it reopens
    /// where the person left it, as Mac windows do. Not under UI test, so
    /// test runs never move the person's own windows.
    func windowFrameAutosave(_ name: String) -> some View {
        background(WindowFrameAutosave(name: name))
    }
}

private struct WindowFrameAutosave: NSViewRepresentable {
    let name: String

    func makeNSView(context: Context) -> AutosavingView {
        AutosavingView(name: name)
    }

    func updateNSView(_ nsView: AutosavingView, context: Context) {}
}

/// Names its window's frame for autosave once it is in a window.
private final class AutosavingView: NSView {
    private let name: String

    init(name: String) {
        self.name = name
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window, !Self.isUITest, window.frameAutosaveName != name else { return }
        window.setFrameUsingName(name)
        window.setFrameAutosaveName(name)
    }

    private static var isUITest: Bool {
        #if DEBUG
            UITestLibrary.isActive
        #else
            false
        #endif
    }
}
