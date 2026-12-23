import Journal
import Practice
import PracticeVocabulary

extension StepKind {
    /// The step's name in the steps panel.
    var title: String {
        switch self {
        case .tune: "Tune"
        case .hearIt: "Hear it first"
        case .warmUp: "Warm-up"
        case .scale: "Scale"
        case .song: "Song"
        case .chordChanges: "Chord changes"
        case .review: "Review"
        case .eyesClosed: "Eyes closed"
        case .rest: "Break"
        }
    }

    /// What a plan says of a step's `minutes`: "5 min", or for Tune, which
    /// takes none of the time chosen, "Not timed".
    func minutesSaid(_ minutes: Int) -> String {
        isTimed ? "\(minutes) min" : "Not timed"
    }

    /// The same as VoiceOver says it: "1 minute", "5 minutes", "not timed".
    func minutesSpoken(_ minutes: Int) -> String {
        guard isTimed else { return "not timed" }
        return minutes == 1 ? "1 minute" : "\(minutes) minutes"
    }
}

extension SessionStep {
    /// Its planned minutes as the steps panel says them: "5 min", or "Not
    /// timed" for Tune.
    var minutesSaid: String { kind.minutesSaid(plannedMinutes) }
}
