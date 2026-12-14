/// What a step's cold run asks for: the song named, not warming up, as
/// it comes right after the warm-up, which warms the hands and not the
/// song; on a step on one part, the part.
public enum ColdRunPrompt {
    /// The cold run of `part` of the song called `song`, or of the whole
    /// song, where it can count toward playing the song alone: what that
    /// asks is said apart, with how the song is set up for it, and what a
    /// miss does after one.
    public static func toCount(song: String, part: SongFocus.Part?) -> String {
        "Cold run first: play \(played(song: song, part: part)) once, before practicing it."
    }

    /// The cold run of `part` of the song called `song`, or of the whole
    /// song, where it can't count: at `leftOffBPM`, where the song was
    /// left off, when that is known, which is what a cold run tests; and
    /// that a miss is normal, before one can feel like failing.
    public static func toPractice(
        song: String, part: SongFocus.Part?, leftOffBPM: Int?
    )
        -> String
    {
        let tempo = leftOffBPM.map { " Play it at \($0) BPM, where you left off." } ?? ""
        return toCount(song: song, part: part) + tempo
            + " A miss is normal: it shows what to work on today."
    }

    /// What to do on losing your place in a cold run, which can't be
    /// played again.
    public static let lostYourPlace =
        "Lost your place? Keep going: come back in at the next section, then mark it a miss."

    /// What the run plays: "Harbor Road", or "the Chorus of Harbor Road".
    private static func played(song: String, part: SongFocus.Part?) -> String {
        part.map { "the \($0.name) of \(song)" } ?? song
    }
}
