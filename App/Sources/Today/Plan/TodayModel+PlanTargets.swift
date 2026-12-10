import Audio
import Foundation
import Journal
import Library
import Practice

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
        let playable = Set(songs.filter(\.isPlayable).map(\.relativePath))
        let reviews = ReviewTarget.inOrder(
            learned: learnedSongs.filter { playable.contains($0.path) },
            recentSongs: recentSongPaths.filter(playable.contains), todaysSong: songPath)
        return PlanTargets(pathScale: pathScale, reviews: reviews)
    }

    /// Each song's tempo when last practiced in its own step, by path,
    /// among `sessions`, oldest first.
    static func lastTempos(in sessions: [PracticeSession]) -> [String: Int] {
        var tempos: [String: Int] = [:]
        for session in sessions {
            if let path = session.songPath, let bpm = session.songTempoBPM { tempos[path] = bpm }
        }
        return tempos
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
        guard let song = songs.first(where: { $0.relativePath == review.path }),
            let stems = song.stems
        else { return nil }
        let leftOff = heldLines?.songs[review.path]?.last?.bpm ?? lastSongTempos[review.path]
        let speed =
            switch (review.kind, leftOff, song.info.fullSpeedBPM) {
            case (.playThrough, let leftOff?, let fullSpeed?) where leftOff > 0 && fullSpeed > 0:
                Double(leftOff) / Double(fullSpeed)
            default: 1.0
            }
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
    /// song since it reached Able to Play or Mastered.
    static func learnedSongs(
        of person: Person, in journal: Journal
    ) throws -> [ReviewTarget.LearnedSong] {
        let reviews = Journal.songReviews(among: try journal.reviewRuns(for: person))
        let learnedAt = try journal.statusDates(for: person)
        return try journal.statuses(for: person).filter(\.value.canPlay).keys.sorted().map {
            ReviewTarget.LearnedSong(path: $0, runs: reviews, learnedAt: learnedAt[$0])
        }
    }
}
