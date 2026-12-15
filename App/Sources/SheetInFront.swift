import AppKit
import Observation

/// Whether the key window shows a sheet (one of the app's, a panel, an
/// alert), followed as sheets come and go and the key window changes:
/// a command that would show another is dimmed while one does, as a
/// window shows one sheet at a time, and one asked for meanwhile stays
/// asked for, keeping the first from closing or opening on its own once
/// it did. Observed, so the menus redraw as it changes, as
/// ``TextFieldTyping`` is. A question that comes with nothing done in a
/// window waits for that window's own sheet instead (``SheetInWindow``).
@MainActor
@Observable
final class SheetInFront {
    /// The app's one, followed from its first use.
    static let shared = SheetInFront()

    /// Whether the key window shows a sheet.
    private(set) var isShowing = false
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    /// Whether the key window shows a sheet this moment: for a command's
    /// action, which a key can reach before the menu redraws.
    static var isShowingNow: Bool { NSApp.keyWindow?.sheetParent != nil }

    /// Does `show`, a command's action, unless the key window shows a
    /// sheet already, as a key may reach a command before its menu
    /// redraws.
    static func unlessShowing(_ show: () -> Void) {
        guard !isShowingNow else { return }
        show()
    }

    private init() {
        let changes = [
            NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
            NSWindow.willBeginSheetNotification, NSWindow.didEndSheetNotification,
        ]
        let noteChange: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.note() }
        }
        observers = changes.map {
            NotificationCenter.default.addObserver(
                forName: $0, object: nil, queue: .main, using: noteChange)
        }
        note()
    }

    /// Notes whether a sheet shows, changing nothing when it is as it was:
    /// a change redraws the menu bar.
    private func note() {
        let showing = Self.isShowingNow
        if isShowing != showing { isShowing = showing }
    }
}

/// Whether one window shows a sheet (one of the app's, a panel, an
/// alert), followed as its sheets come and go: for a question the window
/// asks with nothing done in it, which waits until the window shows none,
/// whichever window is key, or none is, as when the app is in the
/// background. Asked for under a sheet, it would come up as that one
/// closed, or keep it from closing. The commands follow the key window's
/// (``SheetInFront``).
@MainActor
@Observable
final class SheetInWindow {
    /// Whether the window shows a sheet.
    private(set) var isShowing = false
    @ObservationIgnored private weak var window: NSWindow?
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    isolated deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    /// Follows the sheets of `window`, the one the asking view is drawn in.
    func follow(_ window: NSWindow) {
        guard window !== self.window else { return }
        self.window = window
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        // A sheet ending lets the next one asked for begin, which says so.
        let changes = [
            (NSWindow.willBeginSheetNotification, true), (NSWindow.didEndSheetNotification, false),
        ]
        observers = changes.map { name, showing in
            let noteChange: @Sendable (Notification) -> Void = { [weak self] _ in
                MainActor.assumeIsolated { self?.note(showing: showing) }
            }
            return NotificationCenter.default.addObserver(
                forName: name, object: window, queue: .main, using: noteChange)
        }
        note(showing: window.attachedSheet != nil)
    }

    /// Notes whether a sheet shows, changing nothing when it is as it was.
    private func note(showing: Bool) {
        if isShowing != showing { isShowing = showing }
    }
}
