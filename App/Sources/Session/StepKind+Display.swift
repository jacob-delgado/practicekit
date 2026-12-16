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
        case .oneItem: "One item"
        }
    }
}
