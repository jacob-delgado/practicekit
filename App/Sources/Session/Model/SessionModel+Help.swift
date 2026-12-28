import Foundation
import Journal
import Practice
import PracticeVocabulary

/// Help: offered, asked for, taken and put away, each recorded.
extension SessionModel {
    /// The help showing, if any: the coach's, where its stage offers
    /// help for its reason (``CoachStage/offersHelp(for:)``), so an I'm
    /// Stuck card opened before a scale's review began, as Review Now
    /// or Choose Scale starts it, doesn't follow into its run from
    /// memory or the free play after it.
    var help: Help? {
        guard case .offered(let reason, let suggestions, let taken) = run.coach.help,
            coachStage.offersHelp(for: reason)
        else { return nil }
        return Help(reason: reason, suggestions: suggestions, taken: taken)
    }

    /// The person asked for help; nothing where the coach offers none for
    /// `reason` (``CoachStage/offersHelp(for:)``).
    func askForHelp(_ reason: HelpReason) {
        guard coachStage.offersHelp(for: reason) else { return }
        do { try run.askForHelp(reason) } catch { return Self.nothingToDo(error) }
        noteHelpShown()
    }

    func dismissHelp() {
        run.dismissHelp()
    }

    /// Records that the person is trying `suggestion` (docs/design.md:
    /// every suggestion taken is recorded).
    func take(_ suggestion: Suggestion) {
        do {
            try run.take(suggestion)
        } catch {
            // The help has gone (put away, or the session ended) or never
            // offered it: there is nothing to take.
            return
        }
        let date = Date.now
        let share = suggestion.slowDownShare(ofFullSpeed: songPlaying.fullSpeedBPM)
        problems.attempt(.notSaved("the help you tried")) { [journal, record] in
            try journal.recordHelpTaken(
                suggestion.kind, slowDownShare: share, in: record, at: date)
        }
    }

    /// Each time help appears, why is recorded (docs/design.md, *Coach per
    /// step*).
    func noteHelpShown() {
        guard let help else { return }
        let date = Date.now
        problems.attempt(.notSaved("why help was offered")) { [journal, record] in
            try journal.recordHelpShown(help.reason, in: record, at: date)
        }
    }
}
