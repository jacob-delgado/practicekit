import AppKit

/// Finish and Save, kept from a double-click's second click: on the last
/// step it takes the place of the button onward under the pointer, so a
/// double-click on that button on the step before would finish the
/// session. The Mac counts the clicks by its double-click interval as
/// they happen, however late the app reads them. A press that brings no
/// event of its own, VoiceOver's or Voice Control's, finds the last one
/// the app read: after a double-click this Finish never saw (two steps
/// before the last, elsewhere in the app, or in another copy of the
/// button), one such press is dropped, and the next finishes.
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
