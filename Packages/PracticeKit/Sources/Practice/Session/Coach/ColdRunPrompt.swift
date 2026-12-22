import Foundation

/// What a step's cold run asks for: the song named, not warming up, as
/// it comes right after the warm-up, which warms the hands and not the
/// song; on a step on one part, the part, and where its loop comes into
/// it, as the part's first run says.
public enum ColdRunPrompt {
    /// The cold run of the song called `song`, or over `loop` of one of
    /// its parts, where it can count toward playing the song alone: what
    /// that asks is said apart, with how the song is set up for it, and
    /// what a miss does after one.
    public static func toCount(song: String, over loop: PartLoop?) -> String {
        guard let loop else { return "Cold run first: play \(song) once, before practicing it." }
        return "Cold run first: before practicing the \(loop.part.name) of \(song), play it once, "
            + "\(loop.comesInSaid)."
    }

    /// The cold run of the song called `song`, or over `loop` of one of
    /// its parts, where it can't count: at `leftOff`, where the song was
    /// left off, when that is known, which is what a cold run tests; and
    /// that a miss is normal, before one can feel like failing.
    public static func toPractice(song: String, over loop: PartLoop?, leftOff: LeftOff?) -> String {
        toCount(song: song, over: loop) + (leftOff.map(asked) ?? "")
            + " A miss is normal: it shows what to work on today."
    }

    /// What a run of the whole song counted in from `start` seconds into
    /// it, after `played` since the last run, says where a clean run can't
    /// count as the whole song's
    /// (``PlayedSinceLastRun/cleanRunCanBeTheWholeSong(playingOnFrom:)``):
    /// "From 1:30 a clean run won't count as the whole song. Go back to
    /// the start to count in from the top." Nil where it can. A miss is
    /// the whole song's however far it got, so only a clean run is
    /// named.
    public static func notTheWholeSong(
        from start: Double, after played: PlayedSinceLastRun
    ) -> String? {
        guard !played.cleanRunCanBeTheWholeSong(playingOnFrom: start) else { return nil }
        let clock = Duration.seconds(Int(max(start, 0))).formatted(.time(pattern: .minuteSecond))
        return "From \(clock) a clean run won't count as the whole song. "
            + "Go back to the start to count in from the top."
    }

    /// The tempo a cold run asks for: " Play it at 72 BPM, where you left
    /// off."; after a break, " It's been a while: try it at 80 BPM, the
    /// last tempo you held."
    private static func asked(_ leftOff: LeftOff) -> String {
        let ask =
            switch leftOff.source {
            case .heldLately, .playedLately: "Play it"
            case .heldBeforeABreak: "It's been a while: try it"
            }
        return " \(ask) at \(leftOff.bpm) BPM, \(leftOff.why)."
    }

    /// What to do on losing your place in a cold run of `part`, or of the
    /// whole song, which can't be played again.
    public static func lostYourPlace(over part: SongFocus.Part?) -> String {
        "Lost your place? Keep going: \(LostYourPlace.comeBackIn(over: part)), then mark it a miss."
    }
}

/// Where a run that can't stop picks up again once the person loses
/// their place: one phrase for the cold run and the review, which teach
/// the same skill, and what a novice listens for, not a chord they can't
/// yet hear coming.
public enum LostYourPlace {
    /// Where a run over `part`, or the whole song, picks up again: "come
    /// back in at the next verse or chorus", or over one part, where no
    /// other comes round, "come back in at the next line of the Chorus".
    public static func comeBackIn(over part: SongFocus.Part?) -> String {
        part.map { "come back in at the next line of the \($0.name)" }
            ?? "come back in at the next verse or chorus"
    }
}
