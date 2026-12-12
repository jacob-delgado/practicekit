import Metronome
import Testing

/// Two songs' own clicks, a window each, carried out by the hand-off's
/// own steps and holds (``ClickOwners``): one heard at a time, which each
/// window shows and acts on, and Play hears the song that plays.
@MainActor
struct ClickOwnersTwoWindowsTests {
    /// A song open in a window, as the app's player has it.
    private final class Song {
        var click: ClickHandOff.Song
        var isHeld = false

        init() {
            click = ClickHandOff.Song(beatsFound: true, isPlaying: false, click: .off)
        }

        /// Whether its own click is heard: on its found beats, as it plays
        /// or played on while paused, unless held silent.
        var isHeard: Bool {
            guard !isHeld else { return false }
            return click.isPlaying ? click.click != .off : click.click == .playsOnWhilePaused
        }
    }

    /// The click's owners as the app's metronome model is, the metronome
    /// never started here.
    private final class Owners: ClickOwners {
        var songsBeside = SongsBeside<Song>()
        var ownClickHeard = OwnClickHeard<Song>()
        var stepTempoBPM: Int?
        let metronomeIsRunning = false
        let isLeadingIn = false
        let metronomeIsHeld = false

        func handOffSong(_ song: Song) -> ClickHandOff.Song { song.click }

        func isClickHeld(_ song: Song) -> Bool { song.isHeld }

        func carryOut(_ step: ClickStep<Song>) {
            guard case .song(let song, let step) = step else { return }
            switch step {
            case .turnOn: if song.click.click == .off { song.click.click = .on }
            case .turnOff: song.click.click = .off
            case .playOn: if !song.click.isPlaying { song.click.click = .playsOnWhilePaused }
            case .stopPlayingOn:
                if song.click.click == .playsOnWhilePaused { song.click.click = .on }
            case .hold: song.isHeld = true
            case .letGo: song.isHeld = false
            }
        }

        /// The bar's button, or ⌘K, in the window showing `song`.
        func press(in song: Song) {
            let shown = songHeard(over: song)
            make(handOff(beside: shown).pressed(), beside: shown)
        }

        /// Play in the window showing `song`, as the app's player does it.
        func play(_ song: Song) {
            song.click.isPlaying = true
            if song.click.click == .playsOnWhilePaused { song.click.click = .on }
            songStartedPlaying(song)
        }
    }

    /// Two songs open, a window each: `first`, then `second`.
    @MainActor
    private struct TwoWindows {
        let owners = Owners()
        let first = Song()
        let second = Song()

        init() {
            owners.songOpened(first)
            owners.songOpened(second)
        }
    }

    @Test func playHearsItsSongsClickAndStopsAnotherPlayedOn() {
        // Arrange: ⌘K over the first, paused, then over the second, paused:
        // the second's heard, the first's held
        let windows = TwoWindows()
        let owners = windows.owners
        let first = windows.first
        let second = windows.second
        owners.press(in: first)
        owners.press(in: second)
        #expect(second.isHeard && !first.isHeard)

        // Act
        owners.play(first)

        // Assert: the first's own heard as it plays; the second's on for
        // its Play
        #expect(first.isHeard)
        #expect(!second.isHeard)
        #expect(second.click.click == .on)
    }

    @Test func aWindowWhoseSongsClickIsHeldShowsTheClickHeard() {
        // Arrange: the first playing with its own click on
        let windows = TwoWindows()
        let owners = windows.owners
        let first = windows.first
        let second = windows.second
        first.click.click = .on
        owners.play(first)

        // Act: ⌘K over the second, paused
        owners.press(in: second)

        // Assert
        #expect(first.isHeld)
        #expect(owners.songHeard(over: first) === second)
        #expect(owners.songHeard(over: second) === second)
    }

    @Test func stopInTheWindowOfAHeldClickStopsTheClickHeard() {
        // Arrange: the first playing with its own click on, then ⌘K over
        // the second, paused
        let windows = TwoWindows()
        let owners = windows.owners
        let first = windows.first
        let second = windows.second
        first.click.click = .on
        owners.play(first)
        owners.press(in: second)

        // Act: Stop in the first's window
        owners.press(in: first)

        // Assert: the second's off; the first's own as set, heard again
        #expect(second.click.click == .off)
        #expect(first.click.click == .on)
        #expect(first.isHeard)
    }

    @Test func aSongClosedStopsItsClickPlayedOnAndTheOtherIsHeardAgain() {
        // Arrange: the first playing with its own click on, then ⌘K over
        // the second, paused: the second's heard, the first's held
        let windows = TwoWindows()
        let owners = windows.owners
        let first = windows.first
        let second = windows.second
        first.click.click = .on
        owners.play(first)
        owners.press(in: second)

        // Act
        owners.songClosed(second)

        // Assert: none heard from a song no window shows
        #expect(second.click.click == .on)
        #expect(!second.isHeld)
        #expect(first.isHeard)
        #expect(owners.songBeside === first)
    }
}
