import Practice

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

    /// What to do, in a sentence, until the step has a view of its own.
    var instructions: String {
        switch self {
        case .tune: "Tune all six strings. Use your own tuner until the built-in one arrives."
        case .hearIt: "Listen to the part all the way through before you play it."
        case .warmUp:
            "Spider: one finger per fret on frets 1 to 4, string by string. Slow and even, with the least pressure that rings."
        case .scale: "Play your current scale slowly, one note per click."
        case .song: "Play the part. The first try is your cold run."
        case .chordChanges: "Switch between two chords from the song. Count each clean change."
        case .review: "Play something you learned before, start to finish."
        case .eyesClosed: "Play the part with your eyes closed."
        case .rest:
            "Put the guitar down. Stretch your hands and shoulders, and stay off your phone."
        case .oneItem: "One item, five clean in a row. The first try is your cold run."
        }
    }

    /// Whether the coach counts reps in this step.
    var countsReps: Bool {
        switch self {
        case .tune, .hearIt, .rest: false
        default: true
        }
    }

    /// Whether the step starts with a cold run.
    var startsWithColdRun: Bool { self == .song || self == .oneItem }

    /// Whether the main view shows the song player.
    var showsSong: Bool {
        switch self {
        case .hearIt, .song, .oneItem, .review, .eyesClosed: true
        default: false
        }
    }
}
