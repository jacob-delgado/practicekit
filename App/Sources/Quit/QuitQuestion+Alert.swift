import AppKit
import Library

extension QuitQuestion {
    /// Asks it in an alert, its first choice Return's and the one that
    /// stays Escape's.
    @MainActor
    func ask() -> Answer {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = text
        for choice in choices {
            alert.addButton(withTitle: choice.title).hasDestructiveAction = choice.isDestructive
        }
        let chosen =
            alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        return choices.indices.contains(chosen) ? choices[chosen].answer : .stay
    }
}
