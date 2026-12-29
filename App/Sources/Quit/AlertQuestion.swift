import AppKit
import Library
import SwiftUI

/// A question asked in an alert, the app waiting on the answer, as Quit
/// and choosing another library ask theirs: its buttons in order, the
/// first Return's, and Escape choosing the one given, whatever it is
/// called.
@MainActor
enum AlertQuestion {
    /// One of the alert's buttons.
    struct Button {
        let title: String
        /// Whether it loses what the question names, drawn as such.
        let isDestructive: Bool
    }

    /// Asks `title`, then `text`, with `buttons`, Escape choosing the one
    /// at `escape`, if any; returns the index of the one chosen, or nil
    /// for none.
    static func ask(title: String, text: String, buttons: [Button], escape: Int?) -> Int? {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = text
        for button in buttons {
            alert.addButton(withTitle: button.title).hasDestructiveAction = button.isDestructive
        }
        let first = NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        // NSAlert gives Escape only to a button titled Cancel; staying is
        // named for what it keeps going, Keep Importing, and is Return's.
        // Its key equivalent is Return, and a button holds only one.
        let monitor = escapes(to: escape.map { NSApplication.ModalResponse(rawValue: first + $0) })
        defer { monitor.map(NSEvent.removeMonitor) }
        let chosen = alert.runModal().rawValue - first
        return buttons.indices.contains(chosen) ? chosen : nil
    }

    /// Ends the alert showing with `response` as Escape is pressed, until
    /// the monitor returned is removed; nothing with no `response`.
    private static func escapes(to response: NSApplication.ModalResponse?) -> Any? {
        guard let response else { return nil }
        return NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.charactersIgnoringModifiers == "\u{1b}" else { return event }
            NSApp.stopModal(withCode: response)
            return nil
        }
    }
}

#if DEBUG
    /// `question`'s words, as ``LeavingQuestion/ask()`` asks it
    /// (``AlertWords``).
    @MainActor
    private func leavingWords(_ question: LeavingQuestion) -> some View {
        AlertWords(
            title: question.title, message: question.text, buttons: question.choices.map(\.title),
            destructive: question.choices.first(where: \.isDestructive)?.title)
    }

    #Preview("Quit while a song imports") {
        leavingWords(
            LeavingQuestion(
                .quitting, songsImporting: ["Harbor Road"], everythingElseIsSaved: true))
    }

    #Preview("Quit with a change not saved") {
        let lost = "Couldn't save Harbor Road's speed. If you quit now, the change is lost."
        leavingWords(
            LeavingQuestion(
                .quitting, notSaved: LeavingQuestion.Lost(lost, ids: [UUID()]),
                everythingElseIsSaved: true))
    }

    #Preview("Choose another library mid-session") {
        leavingWords(
            LeavingQuestion(
                .choosingAnotherLibrary, goingOn: ["your practice session"],
                everythingElseIsSaved: true))
    }
#endif
