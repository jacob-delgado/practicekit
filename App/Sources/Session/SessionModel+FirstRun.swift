import Journal
import Practice

/// How the first run went: the day's cold run, or a later sitting's.
extension SessionModel {
    /// The step whose first run the session names: the one that played
    /// the day's cold run when it did, else the first that has a first run.
    /// By place, not by order of steps: a person can skip ahead to a later
    /// song step for the cold run and come back to an earlier one warm.
    private var namedFirstRunStep: Int? {
        run.coaches.firstIndex { $0.coldRun != nil }
            ?? run.coaches.firstIndex { $0.firstRun != nil }
    }

    /// The day's cold run, or, after it, this session's first run.
    var firstRun: Rep? { namedFirstRunStep.flatMap { run.coaches[$0].firstRun } }

    /// How `firstRun` went, as played: "clean at 72 of 92 BPM, with the
    /// guitar off"; nil before it is played.
    var firstRunSaid: String? {
        guard let step = namedFirstRunStep, let first = run.coaches[step].firstRun else {
            return nil
        }
        return (firstRuns[step] ?? HowPlayed()).said(first)
    }

    /// How the step's first run went, as played, once played: "Cold run:
    /// clean at 72 of 92 BPM", or a later sitting's "First run: …".
    var stepFirstRunLine: String? {
        guard let first = coach.firstRun else { return nil }
        let label = coach.coldRun == nil ? "First run" : "Cold run"
        return "\(label): \((firstRuns[run.index] ?? HowPlayed()).said(first))"
    }
}

/// How a run was played, or the session's song plays: its tempo at the
/// player's speed and the song's own (full speed), when known, and whether
/// the song's guitar part was heard.
struct HowPlayed: Equatable {
    var tempoBPM: Int?
    var fullSpeedBPM: Int?
    var guitar = GuitarPart.heard
    var covering = RepCoverage.wholeSong

    /// "clean at 72 of 92 BPM", "not clean, at full speed (92 BPM), with
    /// the guitar off".
    func said(_ rep: Rep) -> String {
        rep.said(atBPM: tempoBPM, fullSpeedBPM: fullSpeedBPM)
            + (guitar == .silent ? ", with the guitar off" : "")
    }
}
