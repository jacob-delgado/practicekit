import AppKit
import Library

extension QuitQuestion {
    /// Asks it in an alert, its first choice Return's, and Escape staying.
    @MainActor
    func ask() -> Answer {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = text
        for choice in choices {
            alert.addButton(withTitle: choice.title).hasDestructiveAction = choice.isDestructive
        }
        let first = NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        // NSAlert gives Escape only to a button titled Cancel; staying is
        // named for what it keeps going, Keep Importing, and is Return's.
        let escape = Self.escape(
            to: escapeChoice.flatMap(choices.firstIndex(of:)).map {
                NSApplication.ModalResponse(rawValue: first + $0)
            })
        defer { escape.map(NSEvent.removeMonitor) }
        let chosen = alert.runModal().rawValue - first
        return choices.indices.contains(chosen) ? choices[chosen].answer : .stay
    }

    /// Ends the alert showing with `response` as Escape is pressed, until
    /// the monitor returned is removed; nothing with no `response`.
    @MainActor
    private static func escape(to response: NSApplication.ModalResponse?) -> Any? {
        guard let response else { return nil }
        return NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.charactersIgnoringModifiers == "\u{1b}" else { return event }
            NSApp.stopModal(withCode: response)
            return nil
        }
    }
}
