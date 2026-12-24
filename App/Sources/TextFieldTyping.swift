import AppKit
import Observation

/// Whether a text field in the key window has the keyboard, followed as
/// the key window and its keyboard's owner change: a menu item whose key a
/// field uses (⌘⌫ deletes to the start of the line) is dimmed while one
/// does, so the key goes to the field.
///
/// The key window may be a helper the system shows over a field as it
/// types, hanging from the field's window (`parent`): AutoFill's menu,
/// which takes key while the keys still reach the field. The window it
/// hangs from is followed too, so the field still counts.
@MainActor
@Observable
final class TextFieldTyping {
    /// The app's one, followed from its first use.
    static let shared = TextFieldTyping()

    /// Whether a text field has the keyboard.
    private(set) var isTyping = false
    @ObservationIgnored private var firstResponders: [NSKeyValueObservation] = []
    @ObservationIgnored private var keyWindows: (any NSObjectProtocol)?

    /// Whether a text field has the keyboard this moment: for a key's
    /// action, which can come before the menus redraw.
    static var isTypingNow: Bool {
        windows(from: NSApp.keyWindow).contains { $0.firstResponder is NSText }
    }

    private init() {
        keyWindows = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
        ) { [weak self] note in
            let window = note.object as? NSWindow
            MainActor.assumeIsolated { self?.follow(window) }
        }
        follow(NSApp.keyWindow)
    }

    /// `window`, then each window it hangs from.
    private static func windows(from window: NSWindow?) -> [NSWindow] {
        var windows: [NSWindow] = []
        var next = window
        while let current = next {
            windows.append(current)
            next = current.parent
        }
        return windows
    }

    /// Follows what has the keyboard in `window` and each window it hangs
    /// from, which AppKit says as it changes (`firstResponder` is KVO
    /// compliant).
    private func follow(_ window: NSWindow?) {
        let changed: ResponderChange = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.note(typing: Self.isTypingNow) }
        }
        firstResponders = Self.windows(from: window).map {
            $0.observe(\.firstResponder, options: [.initial, .new], changeHandler: changed)
        }
    }

    private typealias ResponderChange =
        @Sendable (NSWindow, NSKeyValueObservedChange<NSResponder?>) -> Void

    /// Notes whether a field types, changing nothing when it is as it was:
    /// a change redraws the menu bar.
    private func note(typing: Bool) {
        if isTyping != typing { isTyping = typing }
    }
}
