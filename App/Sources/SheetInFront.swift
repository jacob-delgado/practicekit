import AppKit
import Observation

/// Whether the key window shows a sheet (one of the app's, a panel, an
/// alert), followed as sheets come and go and the key window changes:
/// a command that would show another is dimmed while one does, as a
/// window shows one sheet at a time, and one asked for meanwhile stays
/// asked for, keeping the first from closing or opening on its own once
/// it did. Observed, so the menus redraw as it changes, as
/// ``TextFieldTyping`` is.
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
