/// The metronome and the songs open beside it, a window each: what the
/// click hand-off (``ClickHandOff``) reads which click plays from, and
/// what carries out its changes, one step at a time (``carryOut(_:)``).
/// The app's metronome model is one, and the hand-off's sequence tests
/// have their own, so both run this extension's events and holds.
@MainActor
public protocol ClickOwners<Song>: AnyObject {
    /// A song open, held by identity.
    associatedtype Song: AnyObject

    /// The songs open beside the metronome, a window each.
    var songsBeside: SongsBeside<Song> { get set }
    /// Which song's own click is heard of several on at once.
    var ownClickHeard: OwnClickHeard<Song> { get set }
    /// The tempo of the session's step, while it has one of its own.
    var stepTempoBPM: Int? { get set }
    /// Whether the metronome runs, for the person, a step or a lead-in.
    var metronomeIsRunning: Bool { get }
    /// Whether a lead-in counts alone, every song's own click held.
    var isLeadingIn: Bool { get }
    /// Whether the metronome is held silent, running or not.
    var metronomeIsHeld: Bool { get }

    /// `song` as the hand-off sees it.
    func handOffSong(_ song: Song) -> ClickHandOff.Song
    /// Whether `song`'s own click is held silent.
    func isClickHeld(_ song: Song) -> Bool
    /// Changes the one thing `step` says, and calls nothing back.
    func carryOut(_ step: ClickStep<Song>)
}

/// One thing the click's owners change on its own
/// (``ClickOwners/carryOut(_:)``).
public enum ClickStep<Song: AnyObject> {
    /// The metronome changes as `step` says, beside `song`, the song in
    /// the window it was started from, if any.
    case metronome(MetronomeStep, beside: Song?)
    /// `song`'s own click changes as `step` says.
    case song(Song, SongClickStep)
}

/// What changes of the metronome.
public enum MetronomeStep: Equatable, Sendable {
    /// It starts, at the tempo `start` says.
    case start(MetronomeStart)
    /// It stops.
    case stop
    /// It is held silent, running or not.
    case hold
    /// It is heard again: running, from a bar's first beat.
    case letGo
}

/// What changes of a song's own click: made only here, by the click
/// hand-off (``ClickOwners``), so a song's click changes by no other way
/// and nothing changes it around the hand-off. Its owner reads
/// ``change``.
public struct SongClickStep: Equatable, Sendable {
    /// What changes.
    public enum Change: Equatable, Sendable {
        /// It is turned on.
        case turnOn
        /// It is turned off.
        case turnOff
        /// It plays on while the song is paused.
        case playOn
        /// It stops playing on while the song is paused, still on for when
        /// it plays.
        case stopPlayingOn
        /// It is held silent, as set and unsaved.
        case hold
        /// It is heard again as it is set.
        case letGo
    }

    /// What changes.
    public let change: Change

    /// Turns it on.
    static let turnOn = Self(change: .turnOn)
    /// Turns it off.
    static let turnOff = Self(change: .turnOff)
    /// Plays it on while the song is paused.
    static let playOn = Self(change: .playOn)
    /// Stops playing it on while the song is paused.
    static let stopPlayingOn = Self(change: .stopPlayingOn)
    /// Holds it silent.
    static let hold = Self(change: .hold)
    /// Lets go of a hold.
    static let letGo = Self(change: .letGo)
}

/// The tempo the metronome starts at.
public enum MetronomeStart: Equatable, Sendable {
    /// Its own.
    case own
    /// The song's beside it, whose beats weren't found, at the speed it
    /// plays (``TempoFromSong``).
    case songs
    /// The session's step's, `bpm`.
    case step(bpm: Int)
}

extension ClickOwners {
    /// The song beside the click: the one opened last, still open.
    public var songBeside: Song? { songsBeside.last }

    /// The hand-off beside `song` as things stand; with none, the
    /// metronome's or the step's.
    public func handOff(beside song: Song?) -> ClickHandOff {
        ClickHandOff(
            song: song.map(handOffSong), metronomeIsRunning: metronomeIsRunning,
            stepTempoBPM: stepTempoBPM)
    }

    /// Carries out `changes`, worked out beside `song`, then holds the
    /// clicks as they stand after them (``holdTheClicks()``).
    public func make(_ changes: [ClickHandOff.Change], beside song: Song?) {
        changes.forEach { carryOut($0, beside: song) }
        holdTheClicks()
    }

    /// `song` opened, or shown again: the song beside the click.
    public func songOpened(_ song: Song) {
        songsBeside.open(song)
        holdTheClicks()
    }

    /// `song` closed: no click follows it any more, its click played on
    /// stops, so none is heard from a song no window shows, and the song
    /// opened before it is beside the click if it was.
    public func songClosed(_ song: Song) {
        carryOut(.song(song, .stopPlayingOn))
        songsBeside.close(song)
        holdTheClicks()
        if isClickHeld(song) { carryOut(.song(song, .letGo)) }
    }

    /// `song` started playing on its found beats, or they were found as
    /// it plays: its own click takes over from a metronome running beside
    /// it, in the same call (``ClickHandOff/songStartedPlaying()``),
    /// unless that was started beside another song still open, whose it
    /// is (``SongsBeside/takesTheClick(_:)``).
    public func songStartedPlaying(_ song: Song) {
        if songsBeside.takesTheClick(song) {
            make(handOff(beside: song).songStartedPlaying(), beside: song)
        }
        if handOffSong(song).click != .off { hearOwnClick(of: song) }
        holdTheClicks()
    }

    /// `song` plays with its own click on: that one is heard, and another
    /// song's played on while it is paused, out of time with it, stops,
    /// on still for its own Play.
    private func hearOwnClick(of song: Song) {
        for other in songsBeside.all
        where other !== song && handOffSong(other).click == .playsOn {
            carryOut(.song(other, .stopPlayingOn))
        }
        ownClickHeard.prefer(song)
    }

    /// A session step with a tempo of its own, `bpm`, began: returns the
    /// click it started, for ``stepsEnded(started:)``.
    public func stepBegan(atBPM bpm: Int) -> ClickHandOff.StepClick {
        stepTempoBPM = bpm
        holdTheClicks()
        let start = handOff(beside: songBeside).stepBegan()
        make(start.changes, beside: songBeside)
        return start.started
    }

    /// The steps with a tempo of their own ended, the click a step
    /// started `started`: that one stops, while the step's tempo is still
    /// known, so a click it held silent stops unheard, never one the
    /// person started; and a song playing on its beats keeps its own. One
    /// change, held once after it: the metronome held as the song played
    /// is never let go to click before the song's takes over from it.
    public func stepsEnded(started: ClickHandOff.StepClick) {
        handOff(beside: songBeside).stepEnded(started: started)
            .forEach { carryOut($0, beside: songBeside) }
        stepTempoBPM = nil
        for song in songsBeside.all
        where handOffSong(song).isPlaying && songsBeside.takesTheClick(song) {
            handOff(beside: song).songStartedPlaying().forEach { carryOut($0, beside: song) }
        }
        holdTheClicks()
    }

    /// The song whose click a window showing `song` shows and acts on:
    /// `song`, unless nothing is heard from it as another's own click is,
    /// for now (``OwnClickHeard``).
    public func songHeard(over song: Song?) -> Song? {
        guard let song, !isLeadingIn, isClickHeld(song), let heard = ownClickHeard.heard,
            heard !== song, songsBeside.all.contains(where: { $0 === heard })
        else { return song }
        let handOff = handOff(beside: song)
        let heldForAnother = handOff.showsTheSongsClick && handOff.isClicking
        return heldForAnother ? heard : song
    }

    /// Holds each song's own click silent, unsaved, while its hand-off
    /// says so (``ClickHandOff/holdsTheSongsOwnClick``), through a
    /// lead-in, which counts alone, and while another song's own click is
    /// heard, the one that came on last (``OwnClickHeard``); and the
    /// metronome while a song plays on its beats in a step
    /// (``ClickHandOff/holdsTheMetronome``), though never through a
    /// lead-in. Every click to hold is held before any is let go, so no
    /// two are heard between one step and the next.
    public func holdTheClicks() {
        let holds = clicksToHold()
        for (song, holds) in holds.songs where holds && !isClickHeld(song) {
            carryOut(.song(song, .hold))
        }
        if holds.metronome, !metronomeIsHeld { carryOut(.metronome(.hold, beside: nil)) }
        for (song, holds) in holds.songs where !holds && isClickHeld(song) {
            carryOut(.song(song, .letGo))
        }
        if !holds.metronome, metronomeIsHeld { carryOut(.metronome(.letGo, beside: nil)) }
    }

    /// Which clicks are to be held silent as things stand: each song's
    /// own, and the metronome.
    private func clicksToHold() -> (songs: [(Song, Bool)], metronome: Bool) {
        // Every song open, whichever window is in front.
        let handOffs = songsBeside.all.map { ($0, handOff(beside: $0)) }
        let ownClickOn = handOffs.filter { $0.1.showsTheSongsClick && $0.1.isClicking }.map(\.0)
        let heard = ownClickHeard.choose(among: ownClickOn)
        let songs = handOffs.map { song, handOff in
            let heldForAnother = ownClickOn.contains { $0 === song } && song !== heard
            return (song, handOff.holdsTheSongsOwnClick || isLeadingIn || heldForAnother)
        }
        let metronome = handOffs.contains { $0.1.holdsTheMetronome } && !isLeadingIn
        return (songs, metronome)
    }

    /// Carries out `change`, worked out beside `song`.
    private func carryOut(_ change: ClickHandOff.Change, beside song: Song?) {
        switch change {
        case .startMetronome: start(.own, beside: song)
        case .startMetronomeAtTheSongsTempo: start(.songs, beside: song)
        case .startMetronomeAtTheStepsTempo(let bpm): start(.step(bpm: bpm), beside: song)
        case .stopMetronome: if metronomeIsRunning { carryOut(.metronome(.stop, beside: song)) }
        case .turnSongClickOn: song.map { carryOut(.song($0, .turnOn)) }
        case .turnSongClickOff: song.map { carryOut(.song($0, .turnOff)) }
        case .playSongClickWhilePaused: song.map { carryOut(.song($0, .playOn)) }
        case .stopSongClickWhilePaused: song.map { carryOut(.song($0, .stopPlayingOn)) }
        }
    }

    /// Starts the metronome at `tempo` beside `song`, unless it runs
    /// already: a song in another window starting to play leaves it
    /// running (``SongsBeside/takesTheClick(_:)``).
    private func start(_ tempo: MetronomeStart, beside song: Song?) {
        guard !metronomeIsRunning else { return }
        songsBeside.metronomeStarted(beside: song)
        carryOut(.metronome(.start(tempo), beside: song))
    }
}
