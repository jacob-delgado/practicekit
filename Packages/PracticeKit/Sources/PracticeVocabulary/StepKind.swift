import Foundation

/// What a step of a guided session is for: how the session shows a step
/// of the method (``MethodStep/kind``) and how Progress and a report
/// group them.
public enum StepKind: String, CaseIterable, Sendable, Codable {
    /// Tune the guitar.
    case tune
    /// Listen to the part before playing it.
    case hearIt
    /// Finger warm-up from the weekly rotation.
    case warmUp
    /// The current scale on the scale path.
    case scale
    /// The song or part being learned.
    case song
    /// One-minute chord changes.
    case chordChanges
    /// Something learned before, played again.
    case review
    /// The item played with eyes closed.
    case eyesClosed
    /// Off the guitar.
    case rest

    /// Whether the step plays a song: hearing it, playing it, reviewing
    /// it, or eyes closed. Its reps keep their tempo as a share of the
    /// song's full speed (``RepTempo/song(speed:)``); any other step's
    /// play to the metronome (``RepTempo/metronome(bpm:)``).
    public var playsSong: Bool {
        switch self {
        case .hearIt, .song, .review, .eyesClosed: true
        case .tune, .warmUp, .scale, .chordChanges, .rest: false
        }
    }

    /// Whether the step takes minutes of the time the person chose, with a
    /// countdown, a chime and a pace: every step but tuning, which readies
    /// the guitar for practice rather than being practice, so its time is
    /// extra, and isn't counted as practiced either.
    public var isTimed: Bool {
        switch self {
        case .tune: false
        case .hearIt, .warmUp, .scale, .song, .chordChanges, .review, .eyesClosed, .rest: true
        }
    }

    /// Whether the step plays its session's song: the song, in any of its
    /// steps, or eyes closed; not hearing it, nor a review, which plays
    /// a song learned before. The journal's folds of held tempos, cold
    /// runs and passes read only such steps.
    public var playsTheSessionsSong: Bool {
        switch self {
        case .song, .eyesClosed: true
        case .tune, .hearIt, .warmUp, .scale, .chordChanges, .review, .rest: false
        }
    }
}

/// What a kept step's time is known to be, as the journal words a step
/// with nothing marked in it: minutes are said only of time paced.
public enum KeptStepTime: Equatable, Sendable {
    /// Paced as its session ended: the seconds it took, pauses left out.
    case paced(TimeInterval)
    /// Not paced, as for a step passed through in under 5 seconds, cut
    /// short by a stop, a Quit or its window closing, or left in a
    /// session the app crashed or was forced to quit in: at most these
    /// seconds, from its first start to when it was last left, pauses and
    /// any steps played between its visits included. Enough to say it
    /// took little (under a minute, or under half its plan where that is
    /// less), never how many minutes it took.
    case atMost(TimeInterval)
    /// Not known at all: the step a session was on as the app crashed or
    /// was forced to quit, ended at the next launch at the last moment it
    /// shows activity. A Quit ends the session in the app, leaving the
    /// step, so its time is at most its span.
    case unknown
}
