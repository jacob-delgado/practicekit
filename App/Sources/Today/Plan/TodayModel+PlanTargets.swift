import Audio
import Foundation
import Journal
import Library
import Practice

/// Where the review's run through is timed from: its song's file and the
/// share of full speed it plays at.
struct ReviewRunSource: Hashable {
    /// A stem of the song, all of which last as long as the song.
    let stem: URL
    /// The tempo played over the song's own: 1 at full speed.
    let speed: Double
}

/// What the plan's open steps stand for, and how long the review's run
/// through takes, for the plan to give it.
extension TodayModel {
    /// What the plan's open steps stand for: the path's scale, and the
    /// review, of a song in `songs` that can still play.
    func targets(songs: [Song]) -> PlanTargets {
        let playable = Set(songs.filter(\.isPlayable).map(\.relativePath))
        let reviews = ReviewTarget.inOrder(
            learned: learnedSongs.filter { playable.contains($0.path) },
            recentSongs: recentSongPaths.filter(playable.contains), todaysSong: songPath)
        return PlanTargets(pathScale: pathScale, review: reviews.first)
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

    /// What the review among `songs` is timed from: a review at full
    /// speed, a play-through where its song was left off, the tempo it
    /// last held clean in a row or else was last played at, as the
    /// session sets it. Nil with no review, or one whose song can't play.
    func reviewRunSource(in songs: [Song]) -> ReviewRunSource? {
        guard let review = targets(songs: songs).review,
            let song = songs.first(where: { $0.relativePath == review.path }),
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

    /// Reads how long the run through from `source` takes, or forgets it
    /// with none.
    func readReviewLength(from source: ReviewRunSource?) async {
        guard let source else {
            reviewLength = nil
            return
        }
        do {
            // Off the main actor: a header is quick to read, but a song on
            // a slow or sleeping disk isn't Today's to wait for.
            let seconds = try await Task.detached(priority: .utility) {
                try AudioFile.durationSeconds(of: source.stem)
            }.value
            reviewLength = RunThroughLength(seconds: seconds / source.speed)
        } catch {
            // Unread, the review keeps the minutes the method gives it,
            // and plays one part of the song if they are too few.
            reviewLength = nil
        }
    }
}
