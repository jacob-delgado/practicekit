import Foundation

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

/// What a session's review plays, once through, start to finish: a song
/// (docs/design.md, *The method*). A song the person can play is a
/// review, of something learned before; any other is a play-through,
/// played once as a performance, which isn't a review yet.
public struct ReviewTarget: Hashable, Sendable {
    /// What playing it once through is for.
    public enum Kind: Hashable, Sendable {
        /// A song the person can play, played to keep it.
        case review
        /// A song not yet learned, or today's, played once through as a
        /// performance.
        case playThrough
    }

    /// One past review's run through its song.
    public struct Run: Equatable, Sendable {
        /// The song's path in the library.
        public let path: String
        /// When it was played.
        public let playedAt: Date
        /// Whether it stopped before the end.
        public let stopped: Bool

        /// The run of the song at `path` at `playedAt`, stopped or not.
        public init(path: String, playedAt: Date, stopped: Bool) {
            self.path = path
            self.playedAt = playedAt
            self.stopped = stopped
        }
    }

    /// A song the person can play, with how its reviews went.
    public struct LearnedSong: Equatable, Sendable {
        /// The song's path in the library.
        public let path: String
        /// When it was last reviewed; nil if never.
        public let lastReviewed: Date?
        /// How many of its latest reviews stopped before the end, in a row.
        public let stoppedInARow: Int

        /// The song at `path`, last reviewed at `lastReviewed`, its latest
        /// `stoppedInARow` reviews stopped.
        public init(path: String, lastReviewed: Date?, stoppedInARow: Int = 0) {
            self.path = path
            self.lastReviewed = lastReviewed
            self.stoppedInARow = stoppedInARow
        }

        /// The song at `path`, with its reviews among `runs`.
        public init(path: String, runs: [Run]) {
            let reviews = runs.filter { $0.path == path }.sorted { $0.playedAt < $1.playedAt }
            self.init(
                path: path, lastReviewed: reviews.last?.playedAt,
                stoppedInARow: reviews.reversed().prefix { $0.stopped }.count)
        }

        /// Whether its last review stopped before the end.
        public var stoppedLastTime: Bool { stoppedInARow > 0 }

        /// Whether it stopped often enough in a row under `rules` that it
        /// is worth working on again: a learned song slipping away.
        public func isSlipping(rules: PracticeRules) -> Bool {
            stoppedInARow >= rules.stopsToMoveBack
        }
    }

    /// The song's path in the library.
    public let path: String
    /// Whether it is a review or a play-through.
    public let kind: Kind

    /// The song at `path`, played as `kind`.
    public init(path: String, kind: Kind) {
        self.path = path
        self.kind = kind
    }

    /// The item its reps count toward.
    public var item: PracticeItem { .song(path: path) }

    /// What a session on `todaysSong` reviews, in turn: the songs of
    /// `learned` other than today's, one whose last review stopped first,
    /// then the one reviewed longest ago (never, first); then the others
    /// of `recentSongs` (most recent first) as play-throughs; then today's
    /// song, as one. Empty with no song at all.
    public static func inOrder(
        learned: [LearnedSong], recentSongs: [String], todaysSong: String?
    ) -> [ReviewTarget] {
        let others = learned.filter { $0.path != todaysSong }.sorted(by: comesFirst)
        let learnedPaths = Set(learned.map(\.path))
        let reviews = others.map { ReviewTarget(path: $0.path, kind: .review) }
        let playThroughs = recentSongs.filter { $0 != todaysSong && !learnedPaths.contains($0) }
            .map { ReviewTarget(path: $0, kind: .playThrough) }
        let today = todaysSong.map { [ReviewTarget(path: $0, kind: .playThrough)] } ?? []
        return reviews + playThroughs + today
    }

    /// Whether `left` is reviewed before `right`: stopped last time first,
    /// then reviewed longest ago, never reviewed before either.
    private static func comesFirst(_ left: LearnedSong, _ right: LearnedSong) -> Bool {
        if left.stoppedLastTime != right.stoppedLastTime { return left.stoppedLastTime }
        return (left.lastReviewed ?? .distantPast) < (right.lastReviewed ?? .distantPast)
    }
}

/// How long a review's run through its song takes: the song, at the
/// tempo it is played, and a minute to set it up.
public struct RunThroughLength: Equatable, Sendable {
    /// Whole minutes: the song's, rounded up, and one more.
    public let minutes: Int

    /// A run through a song lasting `seconds` at the tempo it is played.
    public init(seconds: Double) {
        let songMinutes = (max(0, seconds) / 60).rounded(.up)
        minutes = Int(songMinutes) + 1
    }
}
