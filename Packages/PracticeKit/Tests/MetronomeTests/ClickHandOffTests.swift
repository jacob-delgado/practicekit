import Metronome
import Testing

/// Which click the bar, ⌘K and the Metronome window start and stop, read
/// from what owns the clicks.
struct ClickHandOffTests {
    typealias Song = ClickHandOff.Song

    private static func song(
        playing: Bool, click: Song.Click = .off, beatsFound: Bool = true
    ) -> Song {
        Song(beatsFound: beatsFound, isPlaying: playing, click: click)
    }

    @Test(arguments: [false, true])
    func withNoSongItIsTheMetronome(isRunning: Bool) {
        // Act
        let read = ClickHandOff(song: nil, metronomeIsRunning: isRunning)

        // Assert
        #expect(read == .metronome(isRunning: isRunning))
    }

    @Test(arguments: [(false, false), (true, false), (false, true), (true, true)])
    func aSongWithoutBeatsFoundIsTheMetronomes(isPlaying: Bool, isRunning: Bool) {
        // Arrange: still sought, or none found
        let song = Self.song(playing: isPlaying, beatsFound: false)

        // Act
        let read = ClickHandOff(song: song, metronomeIsRunning: isRunning)

        // Assert
        #expect(read == .metronomeBesideASongWithoutBeats(isRunning: isRunning))
    }

    @Test(arguments: [Song.Click.off, .on])
    func aSongPlayingOnItsBeatsShowsItsClick(click: Song.Click) {
        // Act
        let read = ClickHandOff(
            song: Self.song(playing: true, click: click), metronomeIsRunning: false)

        // Assert
        #expect(read == .songPlaying(clickIsOn: click == .on))
    }

    @Test(arguments: [
        (Song.Click.off, ClickHandOff.PausedClick.off), (.on, .waitsForPlay),
        (.playsOnWhilePaused, .playsOn),
    ])
    func aPausedSongShowsItsClick(click: Song.Click, paused: ClickHandOff.PausedClick) {
        // Act
        let read = ClickHandOff(
            song: Self.song(playing: false, click: click), metronomeIsRunning: false)

        // Assert
        #expect(read == .songPaused(paused))
    }

    @Test(arguments: [false, true])
    func theMetronomeRunningBesideASongWithBeatsIsShown(isPlaying: Bool) {
        // Act
        let read = ClickHandOff(song: Self.song(playing: isPlaying), metronomeIsRunning: true)

        // Assert
        #expect(read == .metronomeBesideASongWithBeats)
    }

    @Test(arguments: [(false, true), (true, true), (true, false)])
    func aStepWithATempoOfItsOwnHasTheClickBesideASongNotPlayingOnItsBeats(
        isRunning: Bool, beatsFound: Bool
    ) {
        // Arrange: paused, or playing without beats
        let song = Self.song(playing: !beatsFound, click: .on, beatsFound: beatsFound)

        // Act
        let read = ClickHandOff(song: song, metronomeIsRunning: isRunning, stepTempoBPM: 80)

        // Assert
        #expect(read == .stepsClick(bpm: 80, isRunning: isRunning))
    }

    @Test(arguments: [(Song.Click.on, false), (.off, true)])
    func aSongPlayingOnItsBeatsInAStepHasItsOwnClick(click: Song.Click, isRunning: Bool) {
        // Act
        let read = ClickHandOff(
            song: Self.song(playing: true, click: click), metronomeIsRunning: isRunning,
            stepTempoBPM: 80)

        // Assert: the step's click kept for when it pauses
        #expect(
            read == .songPlayingInAStep(bpm: 80, clickIsOn: click == .on, stepClickIsOn: isRunning))
        #expect(read.stepTempoBesideTheSong == 80)
        #expect(read.holdsTheMetronome)
        #expect(!read.holdsTheSongsOwnClick)
        #expect(read.showsTheSongsClick)
    }

    @Test(arguments: [
        (true, [ClickHandOff.Change.turnSongClickOff, .stopMetronome]),
        (false, [.turnSongClickOn, .startMetronomeAtTheStepsTempo(bpm: 80)]),
    ])
    func aPressWhileTheSongPlaysInAStepTurnsBothClicksOnOrOff(
        clickIsOn: Bool, changes: [ClickHandOff.Change]
    ) {
        // Arrange
        let handOff = ClickHandOff.songPlayingInAStep(
            bpm: 80, clickIsOn: clickIsOn, stepClickIsOn: clickIsOn)

        // Act & Assert: the song's now, the step's at pause
        #expect(handOff.pressed() == changes)
    }

    /// A paused song whose click is on is heard only once it plays: the
    /// button says Start, and the bar says the click comes in then.
    @Test(arguments: [
        (ClickHandOff.songPaused(.waitsForPlay), false), (.songPaused(.playsOn), true),
        (.songPaused(.off), false), (.songPlaying(clickIsOn: true), true),
        (.songPlaying(clickIsOn: false), false), (.metronomeBesideASongWithBeats, true),
        (.stepsClick(bpm: 80, isRunning: false), false),
        (.songPlayingInAStep(bpm: 80, clickIsOn: false, stepClickIsOn: true), false),
        (.songPlayingInAStep(bpm: 80, clickIsOn: true, stepClickIsOn: false), true),
    ])
    func theButtonSaysStopOnlyWhileAClickIsHeard(handOff: ClickHandOff, isClicking: Bool) {
        // Act & Assert
        #expect(handOff.isClicking == isClicking)
    }

    @Test(arguments: [
        (
            ClickHandOff.songPaused(.off),
            [ClickHandOff.Change.turnSongClickOn, .playSongClickWhilePaused]
        ),
        (.songPaused(.waitsForPlay), [.playSongClickWhilePaused]),
        (.songPaused(.playsOn), [.stopSongClickWhilePaused, .turnSongClickOff]),
    ])
    func overAPausedSongAPressPlaysItsOwnClickOnOrStopsIt(
        handOff: ClickHandOff, changes: [ClickHandOff.Change]
    ) {
        // Act & Assert: never the metronome over its beats
        #expect(handOff.pressed() == changes)
    }

    @Test(arguments: [
        (
            ClickHandOff.stepsClick(bpm: 80, isRunning: false),
            ClickHandOff.Change.startMetronomeAtTheStepsTempo(bpm: 80)
        ),
        (.stepsClick(bpm: 80, isRunning: true), .stopMetronome),
        (.metronomeBesideASongWithoutBeats(isRunning: false), .startMetronomeAtTheSongsTempo),
        (.metronome(isRunning: false), .startMetronome),
        (.metronomeBesideASongWithBeats, .stopMetronome),
    ])
    func awayFromASongsBeatsAPressStartsOrStopsTheMetronome(
        handOff: ClickHandOff, change: ClickHandOff.Change
    ) {
        // Act & Assert
        #expect(handOff.pressed() == [change])
    }

    @Test func aStepsTempoIsSaidWhileItsClickIsOff() {
        // Act & Assert
        #expect(ClickHandOff.stepsClick(bpm: 80, isRunning: false).stepTempoUnheard == 80)
        #expect(ClickHandOff.stepsClick(bpm: 80, isRunning: true).stepTempoUnheard == nil)
        #expect(ClickHandOff.songPaused(.off).stepTempoUnheard == nil)
    }

    @Test func aStepStartsTheMetronomeAtItsTempoAndSaysSo() {
        // Arrange
        let handOff = ClickHandOff(song: nil, metronomeIsRunning: false, stepTempoBPM: 80)

        // Act
        let start = handOff.stepBegan()

        // Assert
        #expect(start.changes == [.startMetronomeAtTheStepsTempo(bpm: 80)])
        #expect(start.started == .metronome)
    }

    @Test func aStepBegunWithTheClickOnStartsNothingAndEndsNothing() {
        // Arrange: the person's click on as the step begins
        let begun = ClickHandOff(song: nil, metronomeIsRunning: true, stepTempoBPM: 80).stepBegan()

        // Act: the step ends
        let ended = ClickHandOff(song: nil, metronomeIsRunning: true).stepEnded(
            started: begun.started)

        // Assert
        #expect(begun.started == .none)
        #expect(ended.isEmpty)
    }

    @Test func aStepNeverTurnsAPausedSongsClickOnOrOff() {
        // Arrange: a song paused with found beats, its click off
        let handOff = ClickHandOff(
            song: Self.song(playing: false), metronomeIsRunning: false, stepTempoBPM: 80)

        // Act
        let changes = handOff.stepBegan().changes + handOff.pressed() + handOff.clickAskedFor()

        // Assert
        #expect(!changes.contains(.turnSongClickOn))
        #expect(!changes.contains(.turnSongClickOff))
    }

    @Test func aSongStartingBesideTheMetronomeTakesTheClick() {
        // Act & Assert
        #expect(
            ClickHandOff.metronomeBesideASongWithBeats.songStartedPlaying()
                == [.stopMetronome, .turnSongClickOn])
        #expect(ClickHandOff.stepsClick(bpm: 80, isRunning: true).songStartedPlaying().isEmpty)
    }

    @Test func aStepBegunAsTheSongPlaysStartsItsClickForThePause() {
        // Arrange
        let handOff = ClickHandOff(
            song: Self.song(playing: true, click: .on), metronomeIsRunning: false,
            stepTempoBPM: 80)

        // Act
        let start = handOff.stepBegan()

        // Assert: held silent until then
        #expect(start.changes == [.startMetronomeAtTheStepsTempo(bpm: 80)])
        #expect(start.started == .metronome)
    }

    /// A lead-in, a sound's click given back, or the person's: whatever
    /// starts the metronome holds the song's own click silent.
    @Test(arguments: [
        (ClickHandOff.metronome(isRunning: true), true),
        (.metronomeBesideASongWithBeats, true),
        (.stepsClick(bpm: 80, isRunning: false), true),
        (.songPlaying(clickIsOn: true), false),
        (.songPaused(.playsOn), false),
        (.metronomeBesideASongWithoutBeats(isRunning: false), false),
    ])
    func theMetronomeClickingHoldsTheSongsOwnSilent(handOff: ClickHandOff, holds: Bool) {
        // Act & Assert
        #expect(handOff.holdsTheSongsOwnClick == holds)
    }
}

/// Every event, in every order, from every start: never two clicks heard,
/// and the button says Stop exactly while one is.
struct ClickHandOffSequenceTests {
    /// What owns the clicks, as the app holds them.
    private struct World: Equatable, CustomStringConvertible {
        var song: ClickHandOff.Song?
        var metronomeIsRunning = false
        var stepTempoBPM: Int?
        /// The click the step started, for its end.
        var stepStarted = ClickHandOff.StepClick.none

        var handOff: ClickHandOff {
            ClickHandOff(
                song: song, metronomeIsRunning: metronomeIsRunning, stepTempoBPM: stepTempoBPM)
        }

        /// Clicks heard now: the metronome, and the song's own unless the
        /// hand-off holds it silent.
        var heard: Int {
            (metronomeIsHeard ? 1 : 0) + (songsIsHeard ? 1 : 0)
        }

        /// Whether the metronome is heard: running, unless held silent.
        var metronomeIsHeard: Bool { metronomeIsRunning && !handOff.holdsTheMetronome }

        /// Whether the song's own click is heard.
        var songsIsHeard: Bool {
            guard let song, song.beatsFound, !handOff.holdsTheSongsOwnClick else { return false }
            return song.isPlaying ? song.click != .off : song.click == .playsOnWhilePaused
        }

        var description: String {
            "\(String(describing: song)), metronome \(metronomeIsRunning), step \(String(describing: stepTempoBPM))"
        }

        /// Does `change` as the app's Click does.
        mutating func make(_ change: ClickHandOff.Change) {
            switch change {
            case .startMetronome, .startMetronomeAtTheSongsTempo, .startMetronomeAtTheStepsTempo:
                metronomeIsRunning = true
            case .stopMetronome: metronomeIsRunning = false
            case .turnSongClickOn: if song?.click == .off { song?.click = .on }
            case .turnSongClickOff: song?.click = .off
            case .playSongClickWhilePaused:
                if song?.isPlaying == false, song?.click != .off {
                    song?.click = .playsOnWhilePaused
                }
            case .stopSongClickWhilePaused:
                if song?.click == .playsOnWhilePaused { song?.click = .on }
            }
        }

        mutating func make(_ changes: [ClickHandOff.Change]) {
            changes.forEach { make($0) }
        }

        /// Play: a click played on while paused becomes the song's own,
        /// and a song's beats take over from the metronome, all in Play's
        /// own call, as the app's Play does.
        mutating func play() {
            guard var playing = song else { return }
            playing.isPlaying = true
            if playing.click == .playsOnWhilePaused { playing.click = .on }
            song = playing
            make(handOff.songStartedPlaying())
        }

        /// A step with a tempo of its own begins; a later step keeps what
        /// an earlier one started.
        mutating func beginStep() {
            stepTempoBPM = 80
            let start = handOff.stepBegan()
            make(start.changes)
            if start.started != .none { stepStarted = start.started }
        }
    }

    /// What a person, a step or a sound does.
    private enum Event: CaseIterable {
        case press, play, pause, songClickOn, songClickOff, soundGivesBack
        case stepBegins, stepEnds, beatsFound

        func happen(to world: inout World) {
            switch self {
            case .press: world.make(world.handOff.pressed())
            case .play: world.play()
            case .pause: world.song?.isPlaying = false
            case .songClickOn, .songClickOff:
                guard world.song != nil else { return }
                world.make(world.handOff.songClickSet(on: self == .songClickOn))
            case .soundGivesBack: world.make(world.handOff.clickAskedFor())
            case .stepBegins: world.beginStep()
            case .stepEnds:
                world.stepTempoBPM = nil
                world.make(world.handOff.stepEnded(started: world.stepStarted))
                world.stepStarted = .none
            case .beatsFound:
                world.song?.beatsFound = true
                if world.song?.isPlaying == true { world.make(world.handOff.songStartedPlaying()) }
            }
        }
    }

    private static let starts: [World] = [
        World(),
        World(song: .init(beatsFound: true, isPlaying: false, click: .off)),
        World(song: .init(beatsFound: true, isPlaying: false, click: .on)),
        World(song: .init(beatsFound: false, isPlaying: false, click: .off)),
        World(song: .init(beatsFound: false, isPlaying: false, click: .on)),
    ]

    /// Every world reached by up to `depth` events from `starts`.
    private static func reached(depth: Int) -> [World] {
        var frontier = starts
        var seen = starts
        for _ in 0..<depth {
            frontier = frontier.flatMap { world in
                Event.allCases.map { event in
                    var next = world
                    event.happen(to: &next)
                    return next
                }
            }
            .filter { !seen.contains($0) }
            seen += frontier
            seen = seen.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
            frontier = frontier.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        }
        return seen
    }

    @Test func noEventsEverLeaveTwoClicksHeard() {
        // Act
        let worlds = Self.reached(depth: 6)

        // Assert
        for world in worlds {
            #expect(world.heard <= 1, "two clicks: \(world)")
        }
    }

    @Test func theButtonSaysStopExactlyWhileAClickIsHeard() {
        // Act
        let worlds = Self.reached(depth: 6)

        // Assert
        for world in worlds {
            #expect(world.handOff.isClicking == (world.heard > 0), "\(world)")
        }
    }

    @Test func aPressOverAPausedSongThenPlayLeavesOnlyTheSongsClick() {
        // Arrange: paused, its click off
        var world = World(song: .init(beatsFound: true, isPlaying: false, click: .off))

        // Act
        Event.press.happen(to: &world)
        let pressed = world
        Event.play.happen(to: &world)

        // Assert: its own click played on, then its own as it plays
        #expect(pressed.song?.click == .playsOnWhilePaused)
        #expect(!pressed.metronomeIsRunning)
        #expect(world.song?.click == .on)
        #expect(!world.metronomeIsRunning)
        #expect(world.heard == 1)
    }

    @Test func playBesideTheMetronomeHandsOverInPlaysOwnCall() {
        // Arrange: the metronome started beside the song before its beats
        // were found; the song paused, its click on
        var world = World(song: .init(beatsFound: false, isPlaying: false, click: .on))
        Event.press.happen(to: &world)
        Event.beatsFound.happen(to: &world)
        let paused = world

        // Act
        Event.play.happen(to: &world)

        // Assert: the metronome until Play, the song's own from it, and
        // nothing left for a later turn to switch
        #expect(paused.metronomeIsRunning && paused.heard == 1)
        #expect(!world.metronomeIsRunning)
        #expect(world.songsIsHeard && world.heard == 1)
        #expect(world.handOff.songStartedPlaying().isEmpty)
    }

    @Test func aStepsClickGivesWayToTheSongsWhileItPlaysAndComesBackAtPause() {
        // Arrange: a song paused, its click on; a step with a tempo begins
        var world = World(song: .init(beatsFound: true, isPlaying: false, click: .on))
        Event.stepBegins.happen(to: &world)
        let begun = world

        // Act: play, then pause
        Event.play.happen(to: &world)
        let playing = world
        Event.pause.happen(to: &world)

        // Assert: the step's, then the song's own alone, then the step's
        #expect(begun.metronomeIsHeard && begun.heard == 1)
        #expect(playing.songsIsHeard && playing.heard == 1)
        #expect(world.metronomeIsHeard && world.heard == 1)
    }

    @Test func whileASongPlaysOnItsBeatsInAStepOnlyItsOwnClickIsEverHeard() {
        // Act
        let worlds = Self.reached(depth: 6)

        // Assert
        for world in worlds {
            guard world.stepTempoBPM != nil, let song = world.song, song.beatsFound,
                song.isPlaying
            else { continue }
            #expect(!world.metronomeIsHeard, "\(world)")
            #expect(world.songsIsHeard == (song.click != .off), "\(world)")
        }
    }
}
