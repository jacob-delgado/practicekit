import Audio
import Foundation
import Journal
import Library
import Practice
import PracticeVocabulary

/// Where a review's run through is timed from: its song's file and the
/// share of full speed it plays at.
struct ReviewRunSource: Hashable {
    /// A stem of the song, all of which last as long as the song.
    let stem: URL
    /// The tempo played over the song's own: 1 at full speed.
    let speed: Double
}

/// What the plan's open steps stand for, and how long each review's run
/// through takes, for the plan to give it.
extension TodayModel {
    /// What the plan's open steps stand for: the path's scale, and what
    /// the reviews play in turn, songs in `songs` that can still play.
    func targets(songs: [Song]) -> PlanTargets {
        let playable = Set(songs.filter(\.isPlayable).map(\.id))
        let reviews = ReviewTarget.inOrder(
            learned: learnedSongs.filter { playable.contains($0.song) },
            recentSongs: recentSongs.filter(playable.contains), todaysSong: songID)
        return PlanTargets(pathScale: pathScale, reviews: reviews)
    }

    /// What the plan's reviews are timed from, one for each target its
    /// review steps play, in turn (``PlanTargets/reviewTargets(of:)``):
    /// nil for one whose song in `songs` can't play.
    func reviewRunSources(in songs: [Song]) -> [ReviewRunSource?] {
        let reviewSteps = draft?.steps.filter { $0.kind == .review }.count ?? 0
        return targets(songs: songs).reviews.prefix(reviewSteps).map {
            runSource(of: $0, in: songs)
        }
    }

    /// What `review` among `songs` is timed from: a review at full speed,
    /// a play-through where its song was left off, the tempo it last held
    /// clean in a row or else was last played at, as the session sets it.
    /// Nil when its song can't play.
    private func runSource(of review: ReviewTarget, in songs: [Song]) -> ReviewRunSource? {
        guard let song = songs.first(where: { $0.id == review.song }),
            let stems = song.stems
        else { return nil }
        let speed = review.kind.runSpeed(
            leftOffBPM: leftOffTempos[review.song], fullSpeedBPM: song.tempo.fullSpeedBPM)
        return ReviewRunSource(stem: stems.url(for: .drums), speed: speed)
    }

    /// Reads how long each run through from `sources` takes; dropped once
    /// cancelled, as the plan's reviews have changed since and a newer
    /// read is under way.
    func readReviewLengths(from sources: [ReviewRunSource?]) async {
        var lengths: [RunThroughLength?] = []
        for source in sources {
            lengths.append(await Self.length(of: source))
        }
        guard !Task.isCancelled else { return }
        reviewLengths = lengths
    }

    /// How long the run through from `source` takes; nil with no source,
    /// or a song whose length can't be read.
    private static func length(of source: ReviewRunSource?) async -> RunThroughLength? {
        guard let source else { return nil }
        do {
            // Off the main actor: a header is quick to read, but a song on
            // a slow or sleeping disk isn't Today's to wait for.
            let seconds = try await Task.detached(priority: .utility) {
                try AudioFile.durationSeconds(of: source.stem)
            }.value
            return RunThroughLength(seconds: seconds / source.speed)
        } catch {
            // Unread, the review keeps the minutes the method gives it,
            // and plays one part of the song if they are too few.
            return nil
        }
    }
}

/// The songs a person can play, as the review order reads them.
extension TodayModel {
    /// The songs `person` can play, each with its reviews of the whole
    /// song before `now` since it came into Able to Play or Mastered:
    /// moving from one to the other keeps them. Their latest reviews are
    /// read together, in one read.
    static func learnedSongs(
        of person: Person, in journal: Journal, now: Date
    ) throws -> [ReviewTarget.LearnedSong] {
        let learnedAt = try journal.canPlayDates(for: person)
        let learned = try journal.statuses(for: person).filter(\.value.canPlay).keys
        let reviews = try journal.wholeReviews(
            ofSongs: Dictionary(uniqueKeysWithValues: learned.map { ($0, learnedAt[$0]) }),
            for: person, before: now)
        return learned.sorted { $0.folderName < $1.folderName }.map { song in
            ReviewTarget.LearnedSong(
                song: song, lastReviewed: reviews[song]?.lastReviewed,
                stoppedInARow: reviews[song]?.stoppedInARow ?? 0)
        }
    }
}
