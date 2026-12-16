import Foundation
import PracticeVocabulary

/// One step of a session, with what it works on: a song step can't exist
/// without its song, and a drill carries its scale or chords.
public enum PracticeStep: Hashable, Sendable {
    /// Tune the guitar.
    case tune
    /// Listen to the song (or its part) before playing it.
    case hearIt(SongFocus)
    /// The song's (or its part's) cold run alone, before its own chord
    /// changes are drilled, so the drill doesn't warm it up. Shown as a
    /// song step.
    case coldRun(SongFocus)
    /// Play the song (or its part).
    case song(SongFocus)
    /// The whole song, played through after a day on it: the
    /// song step of a long plan's last stretch, which puts the parts
    /// worked on back together. Shown as a song step.
    case putBackTogether(SongID)
    /// The song's part missed most today, once found as the step starts,
    /// or the one chosen in it; until then, and with none missed, the
    /// whole song: the song step of a long plan's middle stretch. Shown
    /// as a song step.
    case partMissedMost(SongFocus)
    /// Something learned before, played again.
    case review
    /// The song (or its part) with eyes closed.
    case eyesClosed(SongFocus)
    /// A drill.
    case drill(Drill)
    /// The scale `choice` names, played once from memory, the neck hidden,
    /// then as short phrases over a drone, each ending on home: the scale
    /// step of a long plan's last stretch, the same scale on another job.
    /// Shown as a scale step.
    case scaleFromMemory(Drill.ScaleChoice)
    /// Off the guitar.
    case rest

    /// The step of the method it is, as the journal keeps it.
    public var methodStep: MethodStep {
        switch self {
        case .tune: .tune
        case .hearIt: .hearIt
        case .coldRun: .coldRun
        case .song: .song
        case .putBackTogether: .putBackTogether
        case .partMissedMost: .partMissedMost
        case .review: .review
        case .eyesClosed: .eyesClosed
        case .drill(.warmUp): .warmUp
        case .drill(.scale): .scale
        case .scaleFromMemory: .scaleFromMemory
        case .drill(.changes): .chordChanges
        case .rest: .rest
        }
    }

    /// The kind of step it is shown as.
    public var kind: StepKind { methodStep.kind }

    /// The song it works on, if any: what the player shows.
    public var song: SongFocus? {
        switch self {
        case .hearIt(let song), .coldRun(let song), .song(let song), .eyesClosed(let song),
            .partMissedMost(let song):
            song
        case .putBackTogether(let song): .whole(song)
        default: nil
        }
    }

    /// Whether it is a song's cold run alone.
    var isColdRun: Bool {
        if case .coldRun = self { true } else { false }
    }

    /// The drill it is, if any.
    public var drill: Drill? {
        if case .drill(let drill) = self { drill } else { nil }
    }

    /// The click's tempo for this step on `date`, when it is played to a
    /// click: the warm-up at its tempo (not on the loosening day), the scale
    /// at its gate's first tempo. The session starts the click at it.
    public func clickTempo(on date: Date) -> Int? {
        switch self {
        case .drill(.warmUp): WarmUp.exercise(on: date) == .loosening ? nil : WarmUp.tempoBPM
        case .drill(.scale), .scaleFromMemory: GatePart.oneNotePerClick.tempoBPM
        default: nil
        }
    }

    /// The scale it works on, when it is a scale drill.
    public var scaleChoice: Drill.ScaleChoice? {
        switch self {
        case .drill(.scale(let choice)), .scaleFromMemory(let choice): choice
        default: nil
        }
    }
}

extension PracticeStep {
    /// What counts as a clean run of it, said beside Clean and Miss: what
    /// goes wrong in what is played. Only a chord board marks strings ×;
    /// a review's run through is judged as a listener hears it.
    public var cleanMeans: String {
        switch self {
        case .drill(.scale):
            Self.clean("every note rings, no buzz, each one even, in time, no stops")
        // From memory, the shape kept is what's judged, as a passed
        // scale's run from memory is.
        case .scaleFromMemory:
            Self.clean("up and down without stopping, in the shape; one slipped note still counts")
        case .drill(.changes):
            Self.clean("every string of the new chord rings (those marked × stay silent)")
        case .drill(.warmUp): Self.clean("every note clear and even, in time, no stops")
        // Once through a whole song, a slip that's covered and played on
        // through isn't what fails it.
        case .review: Self.clean("nothing a listener would notice")
        default: Self.cleanMeansOfAnyRun
        }
    }

    /// What counts as clean in anything played: right notes, as a wrong
    /// chord played clearly isn't clean; no stray strings, the commonest
    /// fault of a strum.
    public static let cleanMeansOfAnyRun = clean(
        "right notes, each clear, no stray strings, in time, no stops")

    private static func clean(_ means: String) -> String {
        "Clean: \(means). Unsure? Call it a miss."
    }
}
