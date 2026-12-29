import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing
import Theory

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()

/// Each person's setup of a song in the player, kept in the journal: the
/// mix, the speed, the key, tuning correction and the click, theirs
/// alone; and the song's bar, the same for everyone.
@MainActor
struct SongSetupTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)

    /// No guitar, three quarters speed, down a whole step, the recording's
    /// tuning as it is, and the click on, quieter.
    private static var practiceSetup: SongSettings {
        var settings = SongSettings()
        var guitar = StemSettings()
        guitar.isMuted = true
        var bass = StemSettings()
        bass.volume = 0.4
        bass.placement = .left
        bass.isSoloed = true
        settings.strips = [.other: guitar, .bass: bass, .drums: StemSettings()]
        settings.speed = 0.75
        settings.keyShift = .down(2)
        settings.correctsTuning = false
        settings.click = SongClickSetting(volume: 0.3)
        return settings
    }

    @Test func aSongNeverSetUpPlaysAsRecorded() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let settings = try journal.songSettings(of: songA, for: sam)

        // Assert: the defaults, and reading kept nothing
        #expect(settings == SongSettings())
        #expect(try journal.rowCounts()["SongSetup"] == 0)
    }

    @Test func aSetupReadsBackAsKept() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.setSongSettings(Self.practiceSetup, of: songA, for: sam, at: Self.monday)

        // Assert
        #expect(try journal.songSettings(of: songA, for: sam) == Self.practiceSetup)
    }

    /// A click set quieter and turned off comes back on at that level.
    @Test func aClickTurnedOffKeepsItsLevel() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var settings = SongSettings()
        settings.click = SongClickSetting(volume: 0.3)
        settings.click.turnOff()

        // Act
        try journal.setSongSettings(settings, of: songA, for: sam, at: Self.monday)
        var click = try journal.songSettings(of: songA, for: sam).click
        click.turnOn()

        // Assert
        #expect(click.volume == 0.3)
    }

    /// Two people practicing one song on one Mac each keep their own:
    /// the guitarist's "no guitar, 75%" isn't the singer's.
    @Test func eachPersonKeepsTheirOwnSetup() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        var alexs = SongSettings()
        alexs.speed = 0.5

        // Act
        try journal.setSongSettings(Self.practiceSetup, of: songA, for: sam, at: Self.monday)
        let alexBefore = try journal.songSettings(of: songA, for: alex)
        try journal.setSongSettings(alexs, of: songA, for: alex, at: Self.monday)

        // Assert
        #expect(alexBefore == SongSettings())
        #expect(try journal.songSettings(of: songA, for: alex) == alexs)
        #expect(try journal.songSettings(of: songA, for: sam) == Self.practiceSetup)
    }

    /// A setup kept again changes the one row, and a stem it leaves out
    /// plays at its defaults again.
    @Test func aSetupKeptAgainChangesItsOneRow() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setSongSettings(Self.practiceSetup, of: songA, for: sam, at: Self.monday)
        var changed = Self.practiceSetup
        changed.strips[.bass] = nil
        changed.strips[.vocals] = StemSettings()
        changed.speed = 0.6

        // Act
        try journal.setSongSettings(changed, of: songA, for: sam, at: Self.monday + 60)

        // Assert
        #expect(try journal.songSettings(of: songA, for: sam) == changed)
        let rows = try journal.rowCounts()
        #expect(rows["SongSetup"] == 1)
        #expect(rows["StemStrip"] == 3)
        #expect(try journal.invariantViolations() == [])
    }

    /// A refused write's strips are no strips: on macOS 27.0.x its
    /// rollback left them in the setup's list in hand, for the next
    /// write to keep; on 27.0.1 it trapped putting the bass back, the
    /// setup's columns set before a strip went and one came.
    @Test func stripsWhoseWriteWasRefusedAreNoStrips() throws {
        // Arrange
        let store = RefusingStore()
        let journal = try store.journal()
        try journal.know(songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setSongSettings(Self.practiceSetup, of: songA, for: sam, at: Self.monday)
        var refused = Self.practiceSetup
        refused.strips[.bass] = nil
        refused.strips[.vocals] = StemSettings()
        store.refusing {
            try journal.setSongSettings(refused, of: songA, for: sam, at: Self.monday + 60)
        }
        var slower = Self.practiceSetup
        slower.speed = 0.5

        // Act
        try journal.setSongSettings(slower, of: songA, for: sam, at: Self.monday + 120)

        // Assert
        #expect(try journal.songSettings(of: songA, for: sam) == slower)
        #expect(try journal.rowCounts()["StemStrip"] == 3)
    }

    /// Down to a quarter: a beginner learning a fast passage note by note
    /// needs slower than half. A speed past the slider's ends is kept at
    /// the end, and one that is no number as recorded.
    @Test(arguments: [
        (0.0, 0.25), (9.0, 1.25), (-2.0, 0.25), (0.3, 0.3), (.nan, 1), (.infinity, 1),
    ])
    func aSpeedKeptReadsWithinTheSlidersRange(kept: Double, read: Double) throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var settings = SongSettings()
        settings.speed = kept

        // Act
        try journal.setSongSettings(settings, of: songA, for: sam, at: Self.monday)

        // Assert
        let speed = try journal.songSettings(of: songA, for: sam).speed
        #expect(speed == read)
        #expect(SongSettings.speedRange.contains(speed))
    }

    /// Key moves a song an octave either way at most.
    @Test(arguments: [(20, 12), (-15, -12), (-3, -3)])
    func aKeyKeptReadsWithinWhatKeyOffers(kept: Int, read: Int) throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var settings = SongSettings()
        settings.keyShift = KeyShift(semitones: kept)

        // Act
        try journal.setSongSettings(settings, of: songA, for: sam, at: Self.monday)

        // Assert
        let shift = try journal.songSettings(of: songA, for: sam).keyShift
        #expect(shift == KeyShift(semitones: read))
    }

    /// A fader's volume is silent, 0, or louder: one below is silent, and
    /// one that is no number as separated.
    @Test(arguments: [
        (Float(-1), Float(0)), (.nan, 1), (.infinity, 1), (0.4, 0.4), (1.5, 1.5),
    ])
    func aVolumeKeptIsAGainFromSilent(kept: Float, read: Float) throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var bass = StemSettings()
        bass.volume = kept
        var settings = SongSettings()
        settings.strips = [.bass: bass]

        // Act
        try journal.setSongSettings(settings, of: songA, for: sam, at: Self.monday)

        // Assert
        let strips = try journal.songSettings(of: songA, for: sam).strips
        #expect(strips[.bass]?.volume == read)
    }

    @Test func eachSongKeepsItsOwnSetup() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        var songBs = SongSettings()
        songBs.keyShift = .up(3)
        try journal.setSongSettings(Self.practiceSetup, of: songA, for: sam, at: Self.monday)
        try journal.setSongSettings(songBs, of: songB, for: sam, at: Self.monday)
        try journal.setSongSettings(SongSettings(), of: songB, for: alex, at: Self.monday)
        let unknown = SongID()

        // Act
        let settings = try journal.songSettings(ofSongs: [songA, songB, unknown], for: sam)

        // Assert: each song asked for, as recorded where none was kept
        #expect(settings == [songA: Self.practiceSetup, songB: songBs, unknown: SongSettings()])
    }

    @Test func aSetupOfASongTheJournalDoesntKnowIsRefused() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.setSongSettings(Self.practiceSetup, of: songA, for: sam, at: Self.monday)
        }
        #expect(try journal.rowCounts()["SongSetup"] == 0)
    }

    @Test func aSetupForSomeoneBeingRemovedIsRefused() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        try journal.beginRemoving(sam)

        // Act & Assert
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.setSongSettings(Self.practiceSetup, of: songA, for: sam, at: Self.monday)
        }
        #expect(try journal.rowCounts()["SongSetup"] == 0)
    }

    /// A setup kept before their removal began is theirs as it was: the
    /// refusal holds for a row there already.
    @Test func aSetupKeptForSomeoneBeingRemovedIsNotChanged() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        try journal.setSongSettings(Self.practiceSetup, of: songA, for: sam, at: Self.monday)
        try journal.beginRemoving(sam)

        // Act & Assert
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.setSongSettings(SongSettings(), of: songA, for: sam, at: Self.monday + 60)
        }
        #expect(try journal.songSettings(of: songA, for: sam) == Self.practiceSetup)
    }

    /// A song in the Trash is no song to set up, though a setup of it
    /// was kept before it went.
    @Test func aSetupKeptOfASongInTheTrashIsNotChanged() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setSongSettings(Self.practiceSetup, of: songA, for: sam, at: Self.monday)
        try journal.moveToTrash(songA, to: URL(filePath: "/Trash/Song A"))

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.setSongSettings(SongSettings(), of: songA, for: sam, at: Self.monday + 60)
        }
        #expect(try journal.songSettings(of: songA, for: sam) == Self.practiceSetup)
    }

    @Test func aRemovalTakesThePersonsSetupsAndLeavesTheOthers() async throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.setSongSettings(Self.practiceSetup, of: songA, for: sam, at: Self.monday)
        try journal.setSongSettings(Self.practiceSetup, of: songA, for: alex, at: Self.monday)

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert
        let rows = try journal.rowCounts()
        #expect(rows["SongSetup"] == 1)
        #expect(rows["StemStrip"] == 3)
        #expect(try journal.songSettings(of: songA, for: alex) == Self.practiceSetup)
        #expect(try journal.invariantViolations() == [])
    }

    /// Whether the disk is full: each save fails while it is.
    private final class Disk {
        var isFull = false
    }

    private struct DiskFull: Error {}

    /// A setup that fails to save closes the journal, as any failed save
    /// does, and reads as kept before it: no failure of its own waits to
    /// be saved again as the song opens, or to go to the Trash with it,
    /// as practice.json's did (#445.39, #445.40).
    @Test func aSetupThatFailedToSaveClosesTheJournalAndReadsAsBefore() throws {
        // Arrange
        let disk = Disk()
        let journal = try Journal.inMemory(knowing: songA) {
            if disk.isFull { throw DiskFull() }
        }
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setSongSettings(Self.practiceSetup, of: songA, for: sam, at: Self.monday)
        disk.isFull = true

        // Act
        #expect(throws: Journal.Failure.closed) {
            try journal.setSongSettings(SongSettings(), of: songA, for: sam, at: Self.monday + 60)
        }

        // Assert
        #expect(try journal.songSettings(of: songA, for: sam) == Self.practiceSetup)
    }

    /// The bar is the song's: a waltz is a waltz whoever plays it.
    @Test func theBarIsTheSongsForEveryone() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let waltz = SongBar(beats: 3, accentOffset: 1)

        // Act
        try journal.setBar(waltz, ofSong: songA)

        // Assert
        #expect(try journal.songs(withIDs: [songA])[songA]?.bar == waltz)
    }

    /// A bar no click can play is four beats accented on the first, and
    /// an accent before the first click is on it; one moved past a
    /// shorter bar is kept as moved, for the longer bar it came from.
    @Test(arguments: [
        (SongBar(beats: 0, accentOffset: 2), SongBar()),
        (SongBar(beats: -3, accentOffset: 0), SongBar()),
        (SongBar(beats: 3, accentOffset: -1), SongBar(beats: 3, accentOffset: 0)),
        (SongBar(beats: 2, accentOffset: 3), SongBar(beats: 2, accentOffset: 3)),
    ])
    func aBarKeptIsOneAClickCanPlay(kept: SongBar, read: SongBar) throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)

        // Act
        try journal.setBar(kept, ofSong: songA)

        // Assert
        #expect(try journal.songs(withIDs: [songA])[songA]?.bar == read)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func aSongNeverGivenABarHasFourBeatsAccentedOnTheFirst() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)

        // Act
        let bar = try journal.songs(withIDs: [songA])[songA]?.bar

        // Assert
        #expect(bar == SongBar(beats: 4, accentOffset: 0))
    }
}
