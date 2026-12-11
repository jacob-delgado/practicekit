import Foundation
import Journal
import Practice

/// Help: offered, asked for, taken and put away, each recorded.
extension SessionModel {
    /// The help showing, if any.
    var help: Help? {
        guard case .offered(let reason, let suggestions, let taken) = run.coach.help else {
            return nil
        }
        return Help(reason: reason, suggestions: suggestions, taken: taken)
    }

    /// The person asked for help.
    func askForHelp(_ reason: HelpReason) {
        do { try run.askForHelp(reason) } catch { return Self.nothingToDo(error) }
        noteHelpShown()
    }

    func dismissHelp() {
        run.dismissHelp()
    }

    /// Records that the person is trying `suggestion` (docs/design.md:
    /// every suggestion taken is recorded).
    func take(_ suggestion: Suggestion) {
        guard let person = record.person else { return }
        do {
            try run.take(suggestion)
        } catch {
            // The help has gone (put away, or the session ended) or never
            // offered it: there is nothing to take.
            return
        }
        let date = Date.now
        problems.attempt(.notSaved("the help you tried")) { [journal, record] in
            try journal.recordHelpTaken(suggestion.text, in: record, for: person, at: date)
        }
    }

    /// Each time help appears, why is recorded (docs/design.md, *Coach per
    /// step*).
    func noteHelpShown() {
        guard let help, let person = record.person else { return }
        let date = Date.now
        problems.attempt(.notSaved("why help was offered")) { [journal, record] in
            try journal.recordHelpShown(help.title, in: record, for: person, at: date)
        }
    }
}
