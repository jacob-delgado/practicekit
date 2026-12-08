/// What a plan's open steps stand for on the day it is planned: the next
/// scale on the person's path, for a scale step that follows it, and what
/// the review plays.
public struct PlanTargets: Equatable, Sendable {
    /// The next scale on the person's path.
    public var pathScale: ScaleStep?
    /// What the review step plays.
    public var review: ReviewTarget?

    /// The targets `pathScale` and `review`.
    public init(pathScale: ScaleStep? = nil, review: ReviewTarget? = nil) {
        self.pathScale = pathScale
        self.review = review
    }
}

/// What a session's review plays, start to finish: something learned
/// before (docs/design.md, *The method*).
public enum ReviewTarget: Hashable, Sendable {
    /// A song, whole, by its path in the library.
    case song(path: String)
    /// A scale passed before.
    case scale(ScaleStep)

    /// The review for a session on `todaysSong`: the song practiced most
    /// recently that isn't it, of `recentSongs` (most recent first); else
    /// `lastPassedScale`; else today's song, whole. Nil with none of them.
    public init?(recentSongs: [String], todaysSong: String?, lastPassedScale: ScaleStep?) {
        if let other = recentSongs.first(where: { $0 != todaysSong }) {
            self = .song(path: other)
        } else if let lastPassedScale {
            self = .scale(lastPassedScale)
        } else if let todaysSong {
            self = .song(path: todaysSong)
        } else {
            return nil
        }
    }

    /// The item its reps count toward.
    public var item: PracticeItem {
        switch self {
        case .song(let path): .song(path: path)
        case .scale(let step): .scale(id: step.id)
        }
    }
}
