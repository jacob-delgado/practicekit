/// How the step's song is played, as the players that show it say: what
/// shows it now, and what the last of them to close showed, so a run
/// marked on any screen, by a key or a pedal, is credited with how it was
/// played (``runMarked(livePlayed:)``), and the coach reads the song as
/// it plays (``playing``).
///
/// The players are the session's screen's and the song's own page's, one
/// at a time in a window. The one showing the step's song keeps what it
/// plays since the last run itself, and hands it over as a run is marked
/// (`livePlayed`); one closing hands it over here.
///
/// Generic over how a song plays (`Playing`): the app reads it off its
/// player in the journal's terms, which this module doesn't import.
public struct StepPlaying<Playing: Equatable & Sendable>: Equatable, Sendable {
    /// What shows the step's song now.
    private enum Showing: Equatable, Sendable {
        /// Nothing: no player has shown it, or the window has gone to
        /// another screen or song.
        case nothing
        /// A player, the song playing as `Playing` says.
        case player(Playing)
        /// The click, in place of the song's separated tracks, which are
        /// gone.
        case click(Playing)
    }

    /// What a player showed of the step's song as it closed, loaded.
    private struct Closed: Equatable, Sendable {
        /// The step it showed.
        let step: Int
        /// How the song played as it closed.
        let playing: Playing
        /// What was played since the last run; nil when nothing was, or
        /// once a run is marked, a set-up forgets it or the step changes.
        var played: PlayedSinceLastRun?
        /// What the review's run through played as it closed.
        let runThrough: RunThrough.Played
    }

    /// How a run marked was played: as `playing`, nil when nothing is
    /// known of it, over what was `played` since the last run.
    public struct Credit: Equatable, Sendable {
        /// How the song played; nil when nothing showed it.
        public let playing: Playing?
        /// What was played since the last run; nil when nothing was.
        public let played: PlayedSinceLastRun?
    }

    /// The step on now: the session run's, which the app's session model
    /// tells it of as it moves (``stepChanged(to:)``).
    private var step: Int
    /// What shows the step's song now.
    private var showing = Showing.nothing
    /// What the last player to close on a step's song showed, kept for
    /// that step, for a run marked once the window shows another screen.
    private var closed: Closed?

    /// Nothing shown yet, on step `step`.
    public init(step: Int) {
        self.step = step
    }

    /// A player shows the step's song, as `playing`: newly, or playing it
    /// otherwise (a loop, the speed, the guitar, Key).
    public mutating func playerShows(_ playing: Playing) {
        showing = .player(playing)
    }

    /// No player shows the step's song: the window shows another screen,
    /// or another song. The click, standing in for the song's tracks,
    /// goes on showing it.
    public mutating func noPlayerShows() {
        if case .player = showing { showing = .nothing }
    }

    /// The click shows in place of the song's tracks, as `playing`.
    public mutating func clickShows(_ playing: Playing) {
        showing = .click(playing)
    }

    /// The click no longer stands in for the song's tracks: they are
    /// back.
    public mutating func clickEnded() {
        if case .click = showing { showing = .nothing }
    }

    /// The session's screen's player closed, loaded, showing the step's
    /// song: as `playing`, set up for the step, having played `played`
    /// since the last run, after what an earlier player on this step
    /// played, and its run through as `runThrough`.
    public mutating func sessionScreenPlayerClosed(
        _ playing: Playing, played: PlayedSinceLastRun?, runThrough: RunThrough.Played
    ) {
        closed = Closed(
            step: step, playing: playing, played: playedBefore(played), runThrough: runThrough)
    }

    /// The song's own page closed, loaded, showing the step's song as
    /// `playing`, having played `played` since the last run, after what
    /// an earlier player on this step played. Having played nothing, it
    /// leaves how an earlier player showed the step, as the page isn't
    /// set up for it (no loop, the guitar heard); with none earlier, it
    /// is all there is. The run through is worked out over the page's
    /// parts (`runThrough`), as the person may have renamed them there.
    public mutating func songPageClosed(
        _ playing: Playing, played: PlayedSinceLastRun?,
        runThrough: (Playing) -> RunThrough.Played
    ) {
        let shown: Playing
        if played == nil, let earlier = closedOnThisStep {
            shown = earlier.playing
        } else {
            shown = playing
        }
        closed = Closed(
            step: step, playing: shown, played: playedBefore(played),
            runThrough: runThrough(shown))
    }

    /// The song was set up for what comes next (a tempo, a loop, the
    /// test): what every player of the step played before is none of the
    /// next run.
    public mutating func playedForgotten() {
        closed?.played = nil
    }

    /// A run was marked: how it was played. A player showing the step's
    /// song, having played `livePlayed` since the last run after what the
    /// players closed on this step played, says; or the click in place of
    /// the song's tracks, with nothing of the song played; with neither,
    /// the last to close on this step, as it closed. What was played is
    /// forgotten, so the next run starts afresh.
    public mutating func runMarked(livePlayed: PlayedSinceLastRun?) -> Credit {
        let earlier = closedOnThisStep
        let played = playedBefore(livePlayed)
        closed?.played = nil
        switch showing {
        case .player(let playing):
            return Credit(playing: playing, played: played)
        case .click(let playing):
            return Credit(playing: playing, played: nil)
        case .nothing:
            return earlier.map(Self.credit) ?? Credit(playing: nil, played: nil)
        }
    }

    /// Another step, `step`, begins: what was played before it is none of
    /// its runs, and the click played the step left's song, not its own.
    /// How a player showed the step left stays, for coming back to it.
    public mutating func stepChanged(to step: Int) {
        guard step != self.step else { return }
        self.step = step
        closed?.played = nil
        clickEnded()
    }

    /// How the step's song plays, as the coach reads it: as the player or
    /// the click showing it plays; with nothing showing it, as the last
    /// player to close on this step showed it, as a run marked now is
    /// credited; nil with none.
    public var playing: Playing? {
        switch showing {
        case .player(let playing), .click(let playing): playing
        case .nothing: closedOnThisStep?.playing
        }
    }

    /// What the last player to close on the step on now showed.
    private var closedOnThisStep: Closed? {
        guard let closed, closed.step == step else { return nil }
        return closed
    }

    /// What the review's run through plays, as the last player to close
    /// on this step showed it, while no player shows the step's song; nil
    /// while one does, whose parts the app reads.
    public var closedRunThrough: RunThrough.Played? {
        if case .player = showing { return nil }
        return closedOnThisStep?.runThrough
    }

    /// What the players closed on this step played since the last run,
    /// followed by `later`, played since on another.
    private func playedBefore(_ later: PlayedSinceLastRun?) -> PlayedSinceLastRun? {
        guard let earlier = closedOnThisStep?.played else { return later }
        return later.map(earlier.followed(by:)) ?? earlier
    }

    /// A run credited as `closed` showed it.
    private static func credit(_ closed: Closed) -> Credit {
        Credit(playing: closed.playing, played: closed.played)
    }
}
