import Coaching
import Foundation
import Journal
import Practice

/// Stopping, finishing and saving how it went.
extension SessionModel {
    /// Whether Stop was asked and awaits an answer.
    var isAskingToStop: Bool {
        if case .askingToStop = run.state { true } else { false }
    }

    /// How the session ended, once it has.
    var ending: SessionRun.Ending? {
        if case .ended(let ending, _) = run.state { ending } else { nil }
    }

    /// Whether this is the last step, where the session finishes and saves.
    var isOnLastStep: Bool { run.isOnLastStep }

    /// Seconds practiced, tuning and pauses left out: the session's, once
    /// its end is kept; until then the run's clock.
    var practicedSeconds: Double { record.practicedSeconds ?? elapsed }

    /// Asks to stop: time stands still until the person answers.
    func askToStop() {
        let date = Date.now
        do { try run.askToStop(at: date) } catch { return Self.nothingToDo(error) }
        holdMinutes(at: date)
        now = date
    }

    /// Keeps practicing, as it was before Stop was asked.
    func cancelStop() {
        let date = Date.now
        do { try run.cancelStop(at: date) } catch { return Self.nothingToDo(error) }
        wakeLock.hold(run.isRunning)
        holdMinutes(at: date)
        now = date
        // A part found as Stop was asked waits for practice to go on.
        findThePartMissedMostIfDue()
    }

    /// Stops as of the moment Stop was asked; what was practiced is kept.
    func stop() {
        do { try run.stop() } catch { return Self.nothingToDo(error) }
        end(at: .now)
    }

    /// Ends the session because the app, the window or the person is going
    /// away; what was practiced is kept.
    func interrupt() {
        let date = Date.now
        do { try run.interrupt(at: date) } catch { return Self.nothingToDo(error) }
        end(at: date)
    }

    /// The Mac is going to sleep: time asleep isn't practice, so the session
    /// pauses, saying why, until the person resumes it.
    func macWillSleep() {
        let date = Date.now
        do { try run.pause(.macSlept, at: date) } catch { return Self.nothingToDo(error) }
        holdMinutes(at: date)
        wakeLock.hold(false)
        now = date
    }

    /// Finishes on the last step and saves; the summary asks how it felt.
    func finish() {
        let date = Date.now
        do { try run.finish(at: date) } catch { return Self.nothingToDo(error) }
        end(at: date)
    }

    /// Writes the ended run to the journal: the step left, how it ended, the
    /// time paused and tuning, and each paced step's time, in one save.
    private func end(at date: Date) {
        guard case .ended(let ending, let endedAt) = run.state else { return }
        now = date
        Self.announce(dropTheTestSetUp(onStep: run.index, as: .stepLeft))
        stepClick.sessionEnded()
        let left = record.orderedSteps[run.index]
        let paused = run.paused(at: endedAt)
        let paced = run.pacedSeconds
        let tuning = run.tuningSeconds
        problems.attempt(.notSaved("the end of the session")) { [journal, record] in
            try journal.leave(left, at: endedAt)
            try journal.end(
                record, as: PracticeSession.Ending(rawValue: ending.rawValue) ?? .finished,
                at: endedAt,
                measured: .init(pausedSeconds: paused, tuningSeconds: tuning, stepSeconds: paced))
        }
        checkOffGoalsMet(asOf: endedAt)
        longestCleanRun = journal.longestCleanRun(in: record, passingAt: rules.cleanToPass)
        wakeLock.hold(false)
    }

    /// Checks off the goals of the session's day that it met, before the
    /// summary that counts them draws (``goalsToday``).
    private func checkOffGoalsMet(asOf endedAt: Date) {
        let (person, day, cleanToPass) = (record.person, record.startedAt, rules.cleanToPass)
        problems.attempt(.notSaved("the goals this session met")) { [journal] in
            try journal.checkOffGoalsMet(
                journal.goals(for: person, on: day), of: person, onDayOf: day, asOf: endedAt,
                cleanToPass: cleanToPass)
        }
    }

    /// Saves how the session felt and its note, as either changes.
    func save(feeling: PracticeSession.Feeling?, note: String) {
        problems.attempt(.notSaved("how the session felt", of: record.id)) { [journal, record] in
            try journal.rate(record, feeling: feeling, note: note)
        }
    }
}
