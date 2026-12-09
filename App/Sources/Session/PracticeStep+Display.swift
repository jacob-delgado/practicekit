import Foundation
import Library
import Practice

extension PracticeStep {
    /// What the step works on, in words, beside its kind: "Song A, Chorus",
    /// "Spider", "A minor pentatonic, position 1", "G to D", and what the
    /// review is of. Nil when the kind says it all. `targets` say what the
    /// path's scale and the review stand for, `on` the day (for the
    /// warm-up), `songs` the library.
    func detail(targets: PlanTargets, on day: Date, songs: [Song]) -> String? {
        switch self {
        case .hearIt(let song), .coldRun(let song), .song(let song), .eyesClosed(let song):
            let name = Self.name(ofSong: song.path, in: songs)
            return song.part.map { "\(name), \($0.name)" } ?? name
        case .drill(.warmUp):
            return WarmUp.exercise(on: day).title
        case .drill(.scale(.chosen(let step))):
            return step.title
        case .drill(.scale(.nextOnPath)):
            return targets.pathScale?.title ?? "Your scale path"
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
    /// as a song step.
    var title: String {
        switch self {
        case .coldRun: "Cold run"
        default: kind.title
        }
    }

    /// The name of the song at `path` in `songs`, or its folder's.
    fileprivate static func name(ofSong path: String, in songs: [Song]) -> String {
        songs.first { $0.relativePath == path }?.name ?? URL(filePath: path).lastPathComponent
    }
}

extension ReviewTarget {
    /// The song's name, of those in `songs`, or the scale's title.
    fileprivate func name(in songs: [Song]) -> String {
        switch self {
        case .song(let path): PracticeStep.name(ofSong: path, in: songs)
        case .scale(let step): step.title
        }
    }
}
