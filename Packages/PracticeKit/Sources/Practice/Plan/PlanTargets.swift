import Foundation
import PracticeVocabulary

/// What a plan's open steps stand for on the day it is planned: the next
/// scale on the person's path, for a scale step that follows it, and what
/// the reviews play.
public struct PlanTargets: Equatable, Sendable {
    /// The next scale on the person's path.
    public var pathScale: ScaleStep?
    /// What the review steps play, in turn: the plan's first review step
    /// the first.
    public var reviews: [ReviewTarget]

    /// The targets `pathScale` and `reviews`.
    public init(pathScale: ScaleStep? = nil, reviews: [ReviewTarget] = []) {
        self.pathScale = pathScale
        self.reviews = reviews
    }

    /// What each of `steps` reviews, in step order: the review steps take
    /// ``reviews`` in turn, so each stretch's review plays a different
    /// piece, starting over with more review steps than targets. Nil for
    /// any other step, and for every step with nothing to review.
    public func reviewTargets(of steps: [PracticeStep]) -> [ReviewTarget?] {
        var played = 0
        return steps.map { step in
            guard step == .review, !reviews.isEmpty else { return nil }
            defer { played += 1 }
            return reviews[played % reviews.count]
        }
    }

    /// What each of `steps` works on, as the journal keeps it beside the
    /// step (``PracticeStep/item(pathScale:review:)``), each review step
    /// its own target's.
    public func items(of steps: [PracticeStep]) -> [String?] {
        zip(steps, reviewTargets(of: steps)).map { step, review in
            step.item(pathScale: pathScale, review: review)
        }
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

        /// The song at `path`, with its reviews among `runs` since it was
        /// learned at `learnedAt`, when known: a song moved back to Working
        /// On and learned again starts over.
        public init(path: String, runs: [Run], learnedAt: Date? = nil) {
            let since = learnedAt ?? .distantPast
            let reviews = runs.filter { $0.path == path && $0.playedAt >= since }
                .sorted { $0.playedAt < $1.playedAt }
            self.init(
                path: path, lastReviewed: reviews.last?.playedAt,
                stoppedInARow: reviews.reversed().prefix { $0.stopped }.count)
        }

        /// Whether its last review stopped before the end.
        public var stoppedLastTime: Bool { stoppedInARow > 0 }

        /// Whether it stopped often enough in a row under `rules` that it
        /// is worth working on again: a learned song fading.
        public func isFading(rules: PracticeRules) -> Bool {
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

extension ReviewTarget.Kind {
    /// The tempo a run through of this kind plays at: a play-through
    /// where its song was left off, `leftOffBPM`, though never past its
    /// full speed `fullSpeedBPM`; nil for a review, at full speed, and
    /// for a song whose left-off tempo isn't known.
    public func runTempoBPM(leftOffBPM: Int?, fullSpeedBPM: Int?) -> Int? {
        guard self == .playThrough, let leftOffBPM, leftOffBPM > 0 else { return nil }
        guard let fullSpeedBPM, fullSpeedBPM > 0 else { return leftOffBPM }
        return min(leftOffBPM, fullSpeedBPM)
    }

    /// How fast a run through of this kind plays, over its song's full
    /// speed `fullSpeedBPM`: a review at full speed; a play-through at
    /// ``runTempoBPM(leftOffBPM:fullSpeedBPM:)``, when both are known.
    public func runSpeed(leftOffBPM: Int?, fullSpeedBPM: Int?) -> Double {
        guard let fullSpeedBPM, fullSpeedBPM > 0,
            let tempo = runTempoBPM(leftOffBPM: leftOffBPM, fullSpeedBPM: fullSpeedBPM)
        else { return 1 }
        return Double(tempo) / Double(fullSpeedBPM)
    }
}

/// The part of its song a review plays once through when its step has
/// time for one part only, and why that one.
public struct ReviewPart: Equatable, Sendable {
    /// Why a review plays the part it does.
    public enum Reason: Equatable, Sendable {
        /// The song's last run slipped in it.
        case slippedLastTime
        /// It comes after the part played last time, without a slip: the
        /// parts take turns.
        case after(SongFocus.Part)
        /// Nothing says otherwise: the song's first part.
        case first
    }

    /// The part to play.
    public let part: SongFocus.Part
    /// Why it is that one.
    public let reason: Reason

    /// `part`, played for `reason`.
    public init(part: SongFocus.Part, reason: Reason) {
        self.part = part
        self.reason = reason
    }

    /// The part among `parts`, in the song's order, that a review plays:
    /// the one its last run slipped in, `lastSlippedID`; or else the one
    /// after the part it last played, `lastPlayedID`, and after the last,
    /// the first; or else the first. Nil for a song with no parts.
    public init?(among parts: [SongFocus.Part], lastSlippedID: String?, lastPlayedID: String?) {
        guard let first = parts.first else { return nil }
        if let slipped = parts.first(where: { $0.id == lastSlippedID }) {
            self.init(part: slipped, reason: .slippedLastTime)
        } else if let played = parts.firstIndex(where: { $0.id == lastPlayedID }) {
            self.init(part: parts[(played + 1) % parts.count], reason: .after(parts[played]))
        } else {
            self.init(part: first, reason: .first)
        }
    }
}

/// A review's song as its step plays it: how long it lasts and its full
/// speed, as its player shows it, and where it was left off and what its
/// last review played, as the journal kept them.
public struct ReviewSong: Equatable, Sendable {
    /// How long the whole song lasts at full speed, in seconds.
    public let seconds: Double
    /// Its full speed, when known.
    public let fullSpeedBPM: Int?
    /// The tempo it was left off at, when known.
    public let leftOffBPM: Int?
    /// The part its last review slipped in, by its identity.
    public let lastSlippedPartID: String?
    /// The one part its last review played, by its identity; nil when it
    /// played the whole song.
    public let lastPlayedPartID: String?

    /// A song lasting `seconds` at `fullSpeedBPM`, left off at
    /// `leftOffBPM`, whose last review slipped in the part
    /// `lastSlippedPartID` and played `lastPlayedPartID`.
    public init(
        seconds: Double, fullSpeedBPM: Int?, leftOffBPM: Int?, lastSlippedPartID: String?,
        lastPlayedPartID: String?
    ) {
        self.seconds = seconds
        self.fullSpeedBPM = fullSpeedBPM
        self.leftOffBPM = leftOffBPM
        self.lastSlippedPartID = lastSlippedPartID
        self.lastPlayedPartID = lastPlayedPartID
    }
}

extension ReviewPart {
    /// The part a review of `kind` plays of `song`, among its `parts`
    /// marked, in a step of `stepMinutes`: none while the step has the
    /// minutes the whole song takes at the speed the review plays it, and
    /// one to set it up (docs/design.md, *Plan templates by length*);
    /// otherwise as ``init(among:lastSlippedID:lastPlayedID:)`` picks it.
    public init?(
        of song: ReviewSong, among parts: [SongFocus.Part], reviewedAs kind: ReviewTarget.Kind,
        inMinutes stepMinutes: Int
    ) {
        let speed = kind.runSpeed(leftOffBPM: song.leftOffBPM, fullSpeedBPM: song.fullSpeedBPM)
        guard stepMinutes < RunThroughLength(seconds: song.seconds / speed).minutes else {
            return nil
        }
        self.init(
            among: parts, lastSlippedID: song.lastSlippedPartID,
            lastPlayedID: song.lastPlayedPartID)
    }
}
