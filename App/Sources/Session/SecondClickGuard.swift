import AppKit

/// Finish and Save, kept from a double-click's second click: on the last
/// step it takes the place of the button onward under the pointer, so a
/// double-click on that button on the step before would finish the
/// session. The Mac counts the clicks by its double-click interval as
/// they happen, however late the app reads them, so the guard reads the
/// press's own event (`NSApp.currentEvent`). VoiceOver's and Voice
/// Control's presses bring no click of their own, and each Finish takes
/// them by `.accessibilityAction`, which runs in place of the button's
/// own action, so they never reach the guard: seen on macOS 27.3, not
/// documented.
struct SecondClickGuard {
    /// When the click it last ignored happened, so it's ignored once.
    private var ignoredClickTime: TimeInterval?

    /// Whether the press now is a double-click's second click, not
    /// ignored before: then it is ignored, once.
    @MainActor
    mutating func ignoresThisPress() -> Bool {
        guard let event = NSApp.currentEvent, [.leftMouseDown, .leftMouseUp].contains(event.type),
            event.clickCount > 1, event.timestamp != ignoredClickTime
        else { return false }
        ignoredClickTime = event.timestamp
        return true
    }
}
