import Metronome
import Testing

/// Every event, in every order, from every start, carried out by the
/// hand-off's own steps and holds (``ClickOwners``), as the app carries
/// them out: never two clicks heard, and the button says Stop exactly
/// while one is.
@MainActor
struct ClickHandOffSequenceTests {
    /// What owns the clicks as an event leaves them: a song open or none,
    /// the metronome, and the step.
    private struct World: Equatable, CustomStringConvertible {
        var song: ClickHandOff.Song?
        var songIsHeld = false
        var metronomeIsRunning = false
        var metronomeIsHeld = false
        var stepTempoBPM: Int?
        /// The click the step started, for its end.
        var stepStarted = ClickHandOff.StepClick.none

        var handOff: ClickHandOff {
            ClickHandOff(
                song: song, metronomeIsRunning: metronomeIsRunning, stepTempoBPM: stepTempoBPM)
        }

        /// Clicks heard now: the metronome and the song's own, each unless
        /// held silent.
        var heard: Int { (metronomeIsHeard ? 1 : 0) + (songsIsHeard ? 1 : 0) }

        /// Whether the metronome is heard: running, unless held silent.
        var metronomeIsHeard: Bool { metronomeIsRunning && !metronomeIsHeld }

        /// Whether the song's own click is heard: on its found beats, as it
        /// plays or played on while paused, unless held silent.
        var songsIsHeard: Bool {
            guard let song, song.beatsFound, !songIsHeld else { return false }
            return song.isPlaying ? song.click != .off : song.click == .playsOnWhilePaused
        }

        var description: String {
            "\(String(describing: song)), held \(songIsHeld), metronome \(metronomeIsRunning) "
                + "held \(metronomeIsHeld), step \(String(describing: stepTempoBPM))"
        }
    }

    /// The song open, as the app's player has it.
    private final class Song {
        var click: ClickHandOff.Song
        var isHeld: Bool

        init(_ click: ClickHandOff.Song, isHeld: Bool) {
            self.click = click
            self.isHeld = isHeld
        }
    }

    /// The click's owners as the app's metronome model is: each step
    /// changes one thing, as the app's do, and the most clicks heard
    /// between any two steps is kept.
    private final class Owners: ClickOwners {
        var songsBeside = SongsBeside<Song>()
        var ownClickHeard = OwnClickHeard<Song>()
        var stepTempoBPM: Int?
        var metronomeIsRunning: Bool
        var metronomeIsHeld: Bool
        let isLeadingIn = false
        let song: Song?
        var stepStarted: ClickHandOff.StepClick
        /// The most clicks heard at once after any step.
        private(set) var mostHeard = 0
        /// Whether the metronome was heard after any step.
        private(set) var metronomeWasHeard = false

        init(_ world: World) {
            song = world.song.map { Song($0, isHeld: world.songIsHeld) }
            metronomeIsRunning = world.metronomeIsRunning
            metronomeIsHeld = world.metronomeIsHeld
            stepTempoBPM = world.stepTempoBPM
            stepStarted = world.stepStarted
            if let song { songsBeside.open(song) }
        }

        var world: World {
            World(
                song: song?.click, songIsHeld: song?.isHeld ?? false,
                metronomeIsRunning: metronomeIsRunning, metronomeIsHeld: metronomeIsHeld,
                stepTempoBPM: stepTempoBPM, stepStarted: stepStarted)
        }

        func handOffSong(_ song: Song) -> ClickHandOff.Song { song.click }

        func isClickHeld(_ song: Song) -> Bool { song.isHeld }

        /// Each step as the app's metronome model and player take it.
        func carryOut(_ step: ClickStep<Song>) {
            switch step {
            case .metronome(let step, _): carryOut(step)
            case .song(let song, let step): carryOut(step, on: song)
            }
            mostHeard = max(mostHeard, world.heard)
            metronomeWasHeard = metronomeWasHeard || world.metronomeIsHeard
        }

        private func carryOut(_ step: MetronomeStep) {
            switch step {
            case .start: metronomeIsRunning = true
            case .stop: metronomeIsRunning = false
            case .hold: metronomeIsHeld = true
            case .letGo: metronomeIsHeld = false
            }
        }

        private func carryOut(_ step: SongClickStep, on song: Song) {
            switch step {
            case .turnOn: if song.click.click == .off { song.click.click = .on }
            case .turnOff: song.click.click = .off
            case .playOn:
                if !song.click.isPlaying, song.click.click != .off {
                    song.click.click = .playsOnWhilePaused
                }
            case .stopPlayingOn:
                if song.click.click == .playsOnWhilePaused { song.click.click = .on }
            case .hold: song.isHeld = true
            case .letGo: song.isHeld = false
            }
        }
    }

    /// What a person, a step or a sound does.
    @MainActor
    private enum Event: CaseIterable {
        case press, play, pause, songClickOn, songClickOff, soundGivesBack
        case stepBegins, stepEnds, beatsFound

        /// `world` after the event, and the most clicks heard on the way.
        func happen(to world: World) -> (world: World, mostHeard: Int) {
            let owners = Owners(world)
            happen(to: owners)
            return (owners.world, owners.mostHeard)
        }

        /// Whether the metronome is heard on the way through the event
        /// from `world`.
        func letsTheMetronomeBeHeard(from world: World) -> Bool {
            let owners = Owners(world)
            happen(to: owners)
            return owners.metronomeWasHeard
        }

        private func happen(to owners: Owners) {
            let song = owners.song
            switch self {
            case .press: owners.make(owners.handOff(beside: song).pressed(), beside: song)
            case .play, .pause, .beatsFound: song.map { happen(to: $0, of: owners) }
            case .songClickOn, .songClickOff:
                guard let song else { return }
                owners.make(
                    owners.handOff(beside: song).songClickSet(on: self == .songClickOn),
                    beside: song)
            case .soundGivesBack:
                owners.make(owners.handOff(beside: song).clickAskedFor(), beside: song)
            case .stepBegins:
                // A later step keeps what an earlier one started.
                let started = owners.stepBegan(atBPM: 80)
                if started != .none { owners.stepStarted = started }
            case .stepEnds:
                owners.stepsEnded(started: owners.stepStarted)
                owners.stepStarted = .none
            }
        }

        /// Play, pause or beats found, as the app's player tells the
        /// metronome model of them.
        private func happen(to song: Song, of owners: Owners) {
            switch self {
            case .play:
                // A click played on while paused becomes the song's own,
                // and with found beats the click hands over to it, all in
                // Play's own call.
                song.click.isPlaying = true
                if song.click.click == .playsOnWhilePaused { song.click.click = .on }
                if song.click.beatsFound { owners.songStartedPlaying(song) }
            case .pause:
                // A step's click held silent as the song played comes back.
                song.click.isPlaying = false
                owners.holdTheClicks()
            case .beatsFound:
                song.click.beatsFound = true
                if song.click.isPlaying { owners.songStartedPlaying(song) }
            default: return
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

    /// Every world reached by up to `depth` events from `starts`, with the
    /// most clicks heard on the way to it.
    private static func reached(depth: Int) -> [(world: World, mostHeard: Int)] {
        var frontier = starts.map { (world: $0, mostHeard: $0.heard) }
        var seen = frontier
        for _ in 0..<depth {
            frontier = frontier.flatMap { reached in
                Event.allCases.map { $0.happen(to: reached.world) }
            }
            .filter { next in !seen.contains { $0.world == next.world } }
            seen += frontier
            frontier = frontier.reduce(into: []) { unique, next in
                if !unique.contains(where: { $0.world == next.world }) { unique.append(next) }
            }
        }
        return seen
    }

    /// `world` after `events`, one after another.
    private static func after(_ events: [Event], from world: World) -> World {
        events.reduce(world) { $1.happen(to: $0).world }
    }

    @Test func noEventsEverLeaveTwoClicksHeard() {
        // Act
        let worlds = Self.reached(depth: 6)

        // Assert
        for (world, _) in worlds {
            #expect(world.heard <= 1, "two clicks: \(world)")
        }
    }

    /// Every step one at a time, as the audio threads may take each up
    /// in a block of its own: no block hears two clicks.
    @Test func noStepOfAnEventEverHasTwoClicksHeard() {
        // Arrange
        let worlds = Self.reached(depth: 5)

        // Act
        let events = worlds.flatMap { reached in
            Event.allCases.map { (reached.world, $0, $0.happen(to: reached.world).mostHeard) }
        }

        // Assert
        for (world, event, mostHeard) in events {
            #expect(mostHeard <= 1, "\(event) from \(world)")
        }
    }

    /// The person's metronome ran beside a song with found beats before a
    /// step with a tempo began; the song plays in the step, its own click
    /// heard and the metronome held.
    @Test func aStepEndingAsTheSongPlaysNeverLetsTheMetronomeClick() {
        // Arrange
        let playing = World(
            song: .init(beatsFound: true, isPlaying: true, click: .on),
            metronomeIsRunning: true, metronomeIsHeld: true, stepTempoBPM: 80)

        // Act
        let heard = Event.stepEnds.letsTheMetronomeBeHeard(from: playing)

        // Assert: the song's own click hands over straight from the step
        #expect(!heard)
        #expect(Self.after([.stepEnds], from: playing).songsIsHeard)
    }

    @Test func theButtonSaysStopExactlyWhileAClickIsHeard() {
        // Act
        let worlds = Self.reached(depth: 6)

        // Assert
        for (world, _) in worlds {
            #expect(world.handOff.isClicking == (world.heard > 0), "\(world)")
        }
    }

    @Test func aPressOverAPausedSongThenPlayLeavesOnlyTheSongsClick() {
        // Arrange: paused, its click off
        let paused = World(song: .init(beatsFound: true, isPlaying: false, click: .off))

        // Act
        let pressed = Self.after([.press], from: paused)
        let playing = Self.after([.play], from: pressed)

        // Assert: its own click played on, then its own as it plays
        #expect(pressed.song?.click == .playsOnWhilePaused)
        #expect(!pressed.metronomeIsRunning)
        #expect(playing.song?.click == .on)
        #expect(!playing.metronomeIsRunning)
        #expect(playing.heard == 1)
    }

    @Test func playBesideTheMetronomeHandsOverInPlaysOwnCall() {
        // Arrange: the metronome started beside the song before its beats
        // were found; the song paused, its click on
        let start = World(song: .init(beatsFound: false, isPlaying: false, click: .on))
        let paused = Self.after([.press, .beatsFound], from: start)

        // Act
        let playing = Self.after([.play], from: paused)

        // Assert: the metronome until Play, the song's own from it, and
        // nothing left for a later turn to switch
        #expect(paused.metronomeIsRunning && paused.heard == 1)
        #expect(!playing.metronomeIsRunning)
        #expect(playing.songsIsHeard && playing.heard == 1)
        #expect(playing.handOff.songStartedPlaying().isEmpty)
    }

    @Test func aStepsClickGivesWayToTheSongsWhileItPlaysAndComesBackAtPause() {
        // Arrange: a song paused, its click on; a step with a tempo begins
        let start = World(song: .init(beatsFound: true, isPlaying: false, click: .on))
        let begun = Self.after([.stepBegins], from: start)

        // Act: play, then pause
        let playing = Self.after([.play], from: begun)
        let paused = Self.after([.pause], from: playing)

        // Assert: the step's, then the song's own alone, then the step's
        #expect(begun.metronomeIsHeard && begun.heard == 1)
        #expect(playing.songsIsHeard && playing.heard == 1)
        #expect(paused.metronomeIsHeard && paused.heard == 1)
    }

    @Test func whileASongPlaysOnItsBeatsInAStepOnlyItsOwnClickIsEverHeard() {
        // Act
        let worlds = Self.reached(depth: 6)

        // Assert
        for (world, _) in worlds {
            guard world.stepTempoBPM != nil, let song = world.song, song.beatsFound,
                song.isPlaying
            else { continue }
            #expect(!world.metronomeIsHeard, "\(world)")
            #expect(world.songsIsHeard == (song.click != .off), "\(world)")
        }
    }
}
