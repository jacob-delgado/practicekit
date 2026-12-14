import AppKit

/// Quit's question: what quitting now would lose, asked in an alert with
/// what can be done about it.
struct QuitQuestion: Equatable {
    /// The saves that failed, said as the banner says them
    /// (``LibraryProblems/lostAtQuit``); nil with none.
    let notSaved: String?
    /// What each review window would lose of its reply
    /// (``ReviewModel/lostAtQuit``).
    let replies: [String]
    /// Whether a reply sent couldn't be kept, which Try Again may keep.
    let repliesNotKept: Bool

    /// The person's answer.
    enum Answer {
        case tryAgain, quitAnyway, stay
    }

    /// Whether quitting would lose nothing.
    var isEmpty: Bool { notSaved == nil && replies.isEmpty }

    /// Whether Try Again could save some of it.
    private var canTryAgain: Bool { notSaved != nil || repliesNotKept }

    /// Asks it in an alert: Try Again first when it could help; otherwise
    /// Cancel, as quitting would lose what was written.
    @MainActor
    func ask() -> Answer {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText =
            canTryAgain
            ? "Some changes couldn't be saved"
            : replies.count == 1 ? "Your reply isn't sent" : "Your replies aren't sent"
        alert.informativeText = ([notSaved].compactMap(\.self) + replies).joined(separator: "\n\n")
        // The first is Return's; Escape's is the one titled Cancel.
        let choices: [(title: String, answer: Answer)] =
            canTryAgain
            ? [("Try Again", .tryAgain), ("Quit Anyway", .quitAnyway), ("Cancel", .stay)]
            : [("Cancel", .stay), ("Quit Anyway", .quitAnyway)]
        for choice in choices {
            alert.addButton(withTitle: choice.title).hasDestructiveAction =
                choice.answer == .quitAnyway
        }
        let chosen =
            alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        return choices.indices.contains(chosen) ? choices[chosen].answer : .stay
    }
}
