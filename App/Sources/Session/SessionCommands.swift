import SwiftUI

extension FocusedValues {
    /// The session running in the window in front, for the Session menu.
    @Entry var session: SessionModel?
}

/// The Session menu: Clean and Miss on Return and Delete, so a page-turner
/// pedal can send them, and the step and timer controls (HIG: every shortcut
/// in the menu bar).
struct SessionCommands: Commands {
    @FocusedValue(\.session) private var session

    var body: some Commands {
        CommandMenu("Session") {
            Button("Clean") { session?.record(.clean) }
                .keyboardShortcut(.return, modifiers: [])
                .disabled(session?.step.countsReps != true)
            Button("Miss") { session?.record(.miss) }
                .keyboardShortcut(.delete, modifiers: [])
                .disabled(session?.step.countsReps != true)
            Divider()
            Button("Previous Step") { session?.previous() }
                .keyboardShortcut(.leftArrow, modifiers: .command)
                .disabled(session?.canGoBack != true)
            Button("Next Step") { session?.next() }
                .keyboardShortcut(.rightArrow, modifiers: .command)
                .disabled(session?.canGoForward != true)
            Button(session?.clock.isPaused == true ? "Resume Session" : "Pause Session") {
                session?.togglePause()
            }
            .keyboardShortcut("p", modifiers: [.command, .option])
            .disabled(session == nil)
            Button(session?.isFocused == true ? "Leave Focus" : "Focus") {
                session?.isFocused.toggle()
            }
            .keyboardShortcut("f", modifiers: [.command, .shift])
            .disabled(session == nil)
            Button("Finish Session") { session?.finish() }
                .disabled(session == nil)
        }
    }
}
