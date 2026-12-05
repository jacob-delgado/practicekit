import Journal
import Observation
import Practice

/// The window's guided session, from Start to the summary's close: one per
/// window, so the session's clock, chime, menu and summary work on every
/// screen, not only while its own screen shows. Nil is the only idle; every
/// other mode is the session's run (``SessionRun/State``).
@MainActor
@Observable
final class SessionFlow {
    /// The session, from Start until its summary closes.
    private(set) var session: SessionModel?
    /// Why the last Start failed, as a sentence; nil once it's seen.
    var problem: String?

    /// Starts a session for `person` with what Today chose: the length,
    /// the song and the plan.
    func start(journal: Journal?, person: Person?, today: TodayModel) {
        guard let journal, let person, let minutes = today.minutes else {
            problem = "Choose who's practicing and how long, then start."
            return
        }
        do {
            session = try SessionModel(
                journal: journal, person: person, minutes: minutes, songPath: today.songPath,
                plan: today.plan, rules: today.rules)
            problem = nil
        } catch {
            problem = "The session couldn't be saved to the journal, so it didn't start. Try again."
        }
    }

    /// Whether a session is underway: started and not yet ended.
    var isUnderway: Bool { session.map { !$0.isEnded } ?? false }

    /// Closes the ended session's summary.
    func close() {
        session = nil
    }

    /// Keeps the session's time each second, wherever the window is, until
    /// the session ends or the task is cancelled.
    func keepTime() async {
        while let session, !session.isEnded {
            session.tick()
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }
        }
    }
}
