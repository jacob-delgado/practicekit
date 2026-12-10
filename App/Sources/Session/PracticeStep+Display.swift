import Foundation
import Library
import Practice

extension PracticeStep {
    /// What the step works on, in words, beside its kind: "Song A, Chorus",
    /// "Spider", "A minor pentatonic, box 1", "G to D", what the
    /// review is of, and "Song A, without looking" for eyes closed. Nil when the kind says it all. `targets` say what the
    /// path's scale and the review stand for, `on` the day (for the
    /// warm-up), `songs` the library.
    func detail(targets: PlanTargets, on day: Date, songs: [Song]) -> String? {
        switch self {
        case .hearIt(let song), .coldRun(let song), .song(let song):
            return Self.name(of: song, in: songs)
        case .eyesClosed(let song):
            return "\(Self.name(of: song, in: songs)), without looking"
        case .drill(.warmUp):
            return WarmUp.exercise(on: day).title
        case .drill(.scale(.chosen(let step))):
            return step.title
        case .drill(.scale(.nextOnPath)):
            return targets.pathScale?.title ?? ScalePath.title
        case .drill(.changes(.fromSong)):
            return "The song's chords"
        case .drill(.changes(.pair(let change))):
            return "\(change.from.symbol) to \(change.to.symbol)"
        case .review:
            return targets.review?.name(in: songs)
        case .tune, .rest:
            return nil
        }
    }

    /// The step's name in the plan and the session's steps: its kind's,
    /// but "Cold run" for a song's cold run alone, which the journal keeps
    /// as a song step, and "Play-through" for a review of a song not
    /// learned yet, as `review` is, which isn't a review.
    func title(review: ReviewTarget?) -> String {
        switch self {
        case .coldRun: "Cold run"
        case .review where review?.kind == .playThrough: "Play-through"
        default: kind.title
        }
    }

    /// The name of the song at `path` in `songs`, or its folder's.
    fileprivate static func name(ofSong path: String, in songs: [Song]) -> String {
        songs.first { $0.relativePath == path }?.name ?? URL(filePath: path).lastPathComponent
    }

    /// The song in `songs` and the part `focus` works on: "Song A,
    /// Chorus", or the song's name for the whole song.
    private static func name(of focus: SongFocus, in songs: [Song]) -> String {
        let name = name(ofSong: focus.path, in: songs)
        return focus.part.map { "\(name), \($0.name)" } ?? name
    }
}

extension ReviewTarget {
    /// The song's name, of those in `songs`.
    fileprivate func name(in songs: [Song]) -> String {
        PracticeStep.name(ofSong: path, in: songs)
    }
}

/// A plan's steps in words, on the day they are planned: what the path's
/// scale and the review stand for, among the library's songs.
struct StepNames {
    let targets: PlanTargets
    let songs: [Song]
    var day = Date.now

    /// The step's name: "Song", "Cold run", "Play-through".
    func title(of step: PracticeStep) -> String { step.title(review: targets.review) }

    /// What the step works on, beside its name; nil when the name says it
    /// all.
    func detail(of step: PracticeStep) -> String? {
        step.detail(targets: targets, on: day, songs: songs)
    }
}
