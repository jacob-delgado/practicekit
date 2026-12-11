import AppKit
import Observation

/// Whether a text field in the key window has the keyboard, followed as
/// the key window and its keyboard's owner change: a menu item whose key a
/// field uses (⌘⌫ deletes to the start of the line) is dimmed while one
/// does, so the key goes to the field.
@MainActor
@Observable
final class TextFieldTyping {
    /// The app's one, followed from its first use.
    static let shared = TextFieldTyping()

    /// Whether a text field has the keyboard.
    private(set) var isTyping = false
    @ObservationIgnored private var firstResponder: NSKeyValueObservation?
    @ObservationIgnored private var keyWindows: (any NSObjectProtocol)?

    private init() {
        keyWindows = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
        ) { [weak self] note in
            let window = note.object as? NSWindow
            MainActor.assumeIsolated { self?.follow(window) }
        }
        follow(NSApp.keyWindow)
    }

    /// Follows what has `window`'s keyboard, which AppKit says as it
    /// changes (`firstResponder` is KVO compliant).
    private func follow(_ window: NSWindow?) {
        let changed: ResponderChange = { [weak self] window, _ in
            MainActor.assumeIsolated { self?.note(typing: window.firstResponder is NSText) }
        }
        firstResponder = window?.observe(
            \.firstResponder, options: [.initial, .new], changeHandler: changed)
    }

    private typealias ResponderChange =
        @Sendable (NSWindow, NSKeyValueObservedChange<NSResponder?>) -> Void

    /// Notes whether a field types, changing nothing when it is as it was:
    /// a change redraws the menu bar.
    private func note(typing: Bool) {
        if isTyping != typing { isTyping = typing }
    }
}
