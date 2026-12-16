import Foundation
import Journal
import Library
import Practice
import PracticeVocabulary

extension PracticeStep {
    /// What the step works on, in words, beside its kind: "Song A, Chorus",
    /// "Spider", "A minor pentatonic, box 1", "G to D", what the
    /// review is of, and "Song A, without looking" for eyes closed. Nil
    /// when the kind says it all. `pathScale` is the path's scale, a
    /// scale step following the path plays, `review` what a review step
    /// plays, `on` the day (for the warm-up), `songs` the library.
    func detail(
        pathScale: ScaleStep?, review: ReviewTarget?, on day: Date, songs: [Song]
    ) -> String? {
        switch self {
        case .hearIt, .coldRun, .song, .eyesClosed, .putBackTogether, .partMissedMost:
            return songDetail(in: songs)
        case .drill(.warmUp):
            return WarmUp.exercise(on: day).title
        case .drill(.scale(let choice)):
            return Self.name(of: choice, pathScale: pathScale)
        case .scaleFromMemory(let choice):
            return "\(Self.name(of: choice, pathScale: pathScale)): from memory, then phrases"
        case .drill(.changes(let choice)):
            return Self.name(of: choice)
        case .review:
            return review?.name(in: songs)
        case .tune, .rest:
            return nil
        }
    }

    /// What a step on a song works on, in words: "Song A, Chorus", "Song
    /// A, without looking".
    private func songDetail(in songs: [Song]) -> String? {
        switch self {
        case .hearIt(let song), .coldRun(let song), .song(let song):
            Self.name(of: song, in: songs)
        case .eyesClosed(let song):
            "\(Self.name(of: song, in: songs)), without looking"
        case .putBackTogether(let path):
            "\(Self.name(ofSong: path, in: songs)), start to finish"
        case .partMissedMost(.whole(let path)):
            "\(Self.name(ofSong: path, in: songs)), the part missed most today"
        case .partMissedMost(let song):
            Self.name(of: song, in: songs)
        default:
            nil
        }
    }

    /// The step's name in the plan and the session's steps: its kind's,
    /// but "Cold run" for a song's cold run alone and "Put it back
    /// together" for the whole song closing a long day, which the journal
    /// keeps as song steps, and "Play-through" for a review of a song not
    /// learned yet, as `review` is, which isn't a review.
    func title(review: ReviewTarget?) -> String {
        switch self {
        case .coldRun: "Cold run"
        case .putBackTogether: "Put it back together"
        case .review where review?.kind == .playThrough: StepKind.playThroughTitle
        default: kind.title
        }
    }

    /// The scale `choice` plays, the path's being `pathScale`: "A minor
    /// pentatonic, box 1".
    private static func name(of choice: Drill.ScaleChoice, pathScale: ScaleStep?) -> String {
        switch choice {
        case .chosen(let step): step.title
        case .nextOnPath: pathScale?.title ?? ScalePath.title
        }
    }

    /// The changes `choice` drills: "G to D", or the song's.
    private static func name(of choice: Drill.ChangeChoice) -> String {
        switch choice {
        case .fromSong: "The song's chords"
        case .pair(let change): "\(change.from.symbol) to \(change.to.symbol)"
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
/// scale and each review stand for, among the library's songs. A review
/// step's words depend on its place in the plan, as each plays the next
/// target (``PlanTargets/reviewTargets(of:)``).
struct StepNames {
    let targets: PlanTargets
    let songs: [Song]
    var day = Date.now

    /// The name of `step` of `plan`: "Song", "Cold run", "Play-through".
    func title(of step: PlannedStep, in plan: [PlannedStep]) -> String {
        step.step.title(review: review(of: step, in: plan))
    }

    /// What `step` of `plan` works on, beside its name; nil when the name
    /// says it all.
    func detail(of step: PlannedStep, in plan: [PlannedStep]) -> String? {
        step.step.detail(
            pathScale: targets.pathScale, review: review(of: step, in: plan), on: day,
            songs: songs)
    }

    /// The name of `step`, offered to add to the end of `plan`.
    func title(ofAdding step: PracticeStep, to plan: [PlannedStep]) -> String {
        step.title(review: review(ofAdding: step, to: plan))
    }

    /// What `step` works on, offered to add to the end of `plan`.
    func detail(ofAdding step: PracticeStep, to plan: [PlannedStep]) -> String? {
        step.detail(
            pathScale: targets.pathScale, review: review(ofAdding: step, to: plan), on: day,
            songs: songs)
    }

    private func review(of step: PlannedStep, in plan: [PlannedStep]) -> ReviewTarget? {
        guard let index = plan.firstIndex(where: { $0.id == step.id }) else { return nil }
        return targets.reviewTargets(of: plan.map(\.step))[index]
    }

    private func review(ofAdding step: PracticeStep, to plan: [PlannedStep]) -> ReviewTarget? {
        targets.reviewTargets(of: plan.map(\.step) + [step]).last.flatMap { $0 }
    }
}

extension StepKind {
    /// A review's name when it plays a song not learned yet.
    static let playThroughTitle = "Play-through"

    /// The name of a kept step of kind `kind`, as the session showed it:
    /// "Play-through" for a review whose run through, `runThrough`, was
    /// one.
    static func title(ofKept kind: String, runThrough: StepTally.RunThrough?) -> String {
        if runThrough?.rating.kind == .playThrough { return playThroughTitle }
        return StepKind(rawValue: kind)?.title ?? kind
    }
}
