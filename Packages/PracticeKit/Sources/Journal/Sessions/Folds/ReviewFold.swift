import Foundation

/// A song's whole reviews since it came into Can play, as its progress
/// keeps them: when the whole song was last reviewed, and how many of
/// those reviews, newest first, stopped before the end.
public struct ReviewFacts: Equatable, Sendable {
    /// When the whole song was last reviewed; nil if it wasn't.
    public var lastWholeReviewAt: Date?
    /// How many of the latest whole reviews stopped, in a row.
    public var stoppedInARow: Int

    /// Whole reviews last at `lastWholeReviewAt`, the latest
    /// `stoppedInARow` of them stopped.
    public init(lastWholeReviewAt: Date? = nil, stoppedInARow: Int = 0) {
        self.lastWholeReviewAt = lastWholeReviewAt
        self.stoppedInARow = stoppedInARow
    }

    /// No whole review.
    public static let none = ReviewFacts()
}

/// The one rule of a song's review facts, over its runs through: a whole
/// review (a review of the whole song, no part) played at or after the
/// moment the song came into Can play counts, the newest is the last,
/// and the stopped count is how many of the newest stopped before one
/// that didn't. A song that never came into Can play counts none. Two
/// ways in, which agree: on from the facts kept, with runs newer than
/// all they hold, or from scratch, newest first. Total: no throws, no
/// preconditions, no calendar.
public enum ReviewFold {
    /// `stored`, the facts of the runs before `runs`, with `runs` added,
    /// oldest first, each newer than every run `stored` holds; those
    /// before `since` count for nothing, and all of them with no `since`.
    public static func `continue`(
        _ stored: ReviewFacts, with runs: some Sequence<RunFacts>, since: Date?
    ) -> ReviewFacts {
        guard let since else { return .none }
        return runs.reduce(into: stored) { facts, run in
            guard counts(run, since: since) else { return }
            facts.lastWholeReviewAt = run.playedAt
            facts.stoppedInARow = stopped(run) ? facts.stoppedInARow + 1 : 0
        }
    }

    /// The facts of `runs`, newest first, from none: the newest whole
    /// review since `since` is the last, and the stopped count runs to
    /// the first that didn't stop. Reads no further than that.
    public static func fromScratch(
        newestFirst runs: some Sequence<RunFacts>, since: Date?
    ) -> ReviewFacts {
        guard let since else { return .none }
        var facts = ReviewFacts.none
        for run in runs where isWholeReview(run) {
            guard run.playedAt >= since else { break }
            facts.lastWholeReviewAt = facts.lastWholeReviewAt ?? run.playedAt
            guard stopped(run) else { break }
            facts.stoppedInARow += 1
        }
        return facts
    }

    /// Whether ``continue(_:with:since:)`` may take `runs` onto `stored`:
    /// every one that counts is newer than the last whole review `stored`
    /// holds. One that isn't belongs among those, which only a fold from
    /// scratch puts in its place.
    public static func canContinue(
        _ stored: ReviewFacts, with runs: some Sequence<RunFacts>, since: Date?
    ) -> Bool {
        guard let since, let last = stored.lastWholeReviewAt else { return true }
        return runs.allSatisfy { !counts($0, since: since) || $0.playedAt > last }
    }

    /// Whether `runs`, every run played after `moment` among them, settle
    /// the facts, so no run played at `moment` or before can change them:
    /// `since` leaves every such run out, or a whole review since `since`
    /// that didn't stop is among them, at `moment` or after.
    public static func isSettled(_ runs: [RunFacts], since: Date?, past moment: Date) -> Bool {
        guard let since else { return true }
        return since > moment
            || runs.contains { counts($0, since: since) && !stopped($0) && $0.playedAt >= moment }
    }

    /// A review of the whole song: what says it was kept up, or is
    /// fading.
    private static func isWholeReview(_ run: RunFacts) -> Bool {
        run.kind == .review && run.part == nil
    }

    private static func counts(_ run: RunFacts, since: Date) -> Bool {
        isWholeReview(run) && run.playedAt >= since
    }

    /// Whether it stopped before the end: a miss the person said they
    /// stopped in. A clean run never did, whatever was kept of a miss.
    private static func stopped(_ run: RunFacts) -> Bool {
        !run.isClean && run.miss == .stopped
    }
}
