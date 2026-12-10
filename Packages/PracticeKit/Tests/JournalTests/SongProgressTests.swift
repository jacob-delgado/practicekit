import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct SongProgressTests {
    private static let start = Date(timeIntervalSince1970: 1_796_342_400)

    @Test func eachPersonPlacesSongsInTheirOwnGroups() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)

        // Act
        try journal.setStatus(.workingOn, of: "Song A", for: sam)
        try journal.setStatus(.wantToLearn, of: "Song B", for: sam)
        try journal.setStatus(.fullyLearned, of: "Song A", for: alex)

        // Assert
        #expect(try journal.statuses(for: sam) == ["Song A": .workingOn, "Song B": .wantToLearn])
        #expect(try journal.statuses(for: alex) == ["Song A": .fullyLearned])
    }

    @Test func timeOnASongSplitsPracticeFromJustPlaying() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 10, songPath: "Song A", steps: [("song", 10)], at: Self.start)
        try journal.finish(session, at: Self.start + 600, pausedSeconds: 0)
        try journal.recordPlay(of: "Song A", for: sam, from: Self.start + 1_000, seconds: 180)
        try journal.recordPlay(of: "Song B", for: sam, from: Self.start + 2_000, seconds: 999)

        // Act
        let time = try journal.time(on: "Song A", for: sam)

        // Assert
        #expect(time.practiceSeconds == 600)
        #expect(time.playingSeconds == 180)
    }

    @Test func comingBackAfterCanPlayIsARevisit() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.recordPlay(of: "Song A", for: sam, from: Self.start, seconds: 60)
        try journal.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start + 100)
        try journal.setStatus(.fullyLearned, of: "Song A", for: sam, at: Self.start + 200)

        // Act
        try journal.recordPlay(of: "Song A", for: sam, from: Self.start + 86_400, seconds: 60)
        try journal.recordPlay(of: "Song A", for: sam, from: Self.start + 2 * 86_400, seconds: 60)

        // Assert: counted from the first time it could be played
        #expect(try journal.time(on: "Song A", for: sam).revisits == 2)
    }

    @Test func aMomentOfPlayingIsNotRecorded() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.recordPlay(of: "Song A", for: sam, from: Self.start, seconds: 0.4)

        // Assert
        #expect(try journal.time(on: "Song A", for: sam).playingSeconds == 0)
    }

    @Test func eachStatusSaysWhenItWasReached() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setStatus(.workingOn, of: "Song A", for: sam, at: Self.start)

        // Act: mastered ten days later
        try journal.setStatus(.fullyLearned, of: "Song A", for: sam, at: Self.start + 864_000)
        let since = try journal.statusDates(for: sam)

        // Assert
        #expect(since == ["Song A": Self.start + 864_000])
    }

    @Test func aSongCanBePlayedFromWhenItReachedAbleToPlayThoughFullyLearnedLater() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setStatus(.workingOn, of: "Song A", for: sam, at: Self.start)
        try journal.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start + 100)

        // Act
        try journal.setStatus(.fullyLearned, of: "Song A", for: sam, at: Self.start + 200)

        // Assert
        #expect(try journal.canPlayDates(for: sam) == ["Song A": Self.start + 100])
    }

    @Test func aSongMovedBackAndLearnedAgainCanBePlayedFromTheSecondTime() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start)
        try journal.setStatus(.workingOn, of: "Song A", for: sam, at: Self.start + 100)

        // Act
        try journal.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start + 200)

        // Assert: its playing before starts over
        #expect(try journal.canPlayDates(for: sam) == ["Song A": Self.start + 200])
    }

    @Test func revisitsCountFromTheFirstTimeThoughLearnedAgain() throws {
        // Arrange: played the day after it could be, then moved back
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start)
        try journal.recordPlay(of: "Song A", for: sam, from: Self.start + 86_400, seconds: 60)
        try journal.setStatus(.workingOn, of: "Song A", for: sam, at: Self.start + 2 * 86_400)

        // Act
        try journal.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start + 3 * 86_400)

        // Assert
        #expect(try journal.time(on: "Song A", for: sam).revisits == 1)
    }
}

/// A song's place and its Can play date, from backups made before and
/// after the date was kept, and on more than one Mac.
@MainActor
struct SongProgressRestoreTests {
    private static let start = Date(timeIntervalSince1970: 1_796_342_400)

    @Test func aSongThatCouldBePlayedBeforeItsDateWasKeptCountsFromItsLastChange() throws {
        // Arrange: a backup from before the date was kept, of a song able
        // to play, then mastered
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start)
        try journal.setStatus(.fullyLearned, of: "Song A", for: sam, at: Self.start + 100)
        var backup = try journal.archive()
        backup.canPlayEntries = []
        let restored = try Journal(url: nil)

        // Act
        try restored.restore(backup)

        // Assert: as before it was kept
        let person = try #require(try restored.people().first)
        #expect(try restored.canPlayDates(for: person) == ["Song A": Self.start + 100])
    }

    @Test(arguments: [
        (backupSeconds: 0.0, kept: 100.0),
        (backupSeconds: 200.0, kept: 200.0),
    ])
    func aRestoredDateForASongAlreadyDatedKeepsTheLater(
        backupSeconds: Double, kept: Double
    ) throws {
        // Arrange: a song able to play, restored without its date
        // elsewhere, and learned again there, dated anew
        let first = try Journal(url: nil)
        let sam = try first.addPerson(named: "Sam", role: .student)
        try first.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start + backupSeconds)
        let backup = try first.archive()
        var undated = backup
        undated.canPlayEntries = []
        let second = try Journal(url: nil)
        try second.restore(undated)
        let person = try #require(try second.people().first)
        try second.setStatus(.workingOn, of: "Song A", for: person, at: Self.start + 50)
        try second.setStatus(.ableToPlay, of: "Song A", for: person, at: Self.start + 100)

        // Act: the first backup, dated, restored there too
        try second.restore(backup)

        // Assert: one date, the later of the two
        #expect(try second.canPlayDates(for: person) == ["Song A": Self.start + kept])
        #expect(try second.archive().canPlayEntries.count == 1)
    }

    /// A journal restored without Song A, then Song A placed in Working On
    /// there at +50; and the backup, which has Sam able to play it since
    /// `backupSeconds`.
    private struct PlacedApart {
        let journal: Journal
        let person: Person
        let backup: JournalArchive
    }

    private static func songPlacedApart(backupSeconds: Double) throws -> PlacedApart {
        let first = try Journal(url: nil)
        let sam = try first.addPerson(named: "Sam", role: .student)
        try first.setStatus(.ableToPlay, of: "Song A", for: sam, at: start + backupSeconds)
        let backup = try first.archive()
        var withoutSongs = backup
        withoutSongs.songProgress = []
        withoutSongs.canPlayEntries = []
        let second = try Journal(url: nil)
        try second.restore(withoutSongs)
        let person = try #require(try second.people().first)
        try second.setStatus(.workingOn, of: "Song A", for: person, at: start + 50)
        return PlacedApart(journal: second, person: person, backup: backup)
    }

    @Test(arguments: [
        (backupSeconds: 0.0, status: SongProgress.Status.workingOn),
        (backupSeconds: 100.0, status: SongProgress.Status.ableToPlay),
    ])
    func aRestoredSongAlreadyPlacedTakesTheLaterPlace(
        backupSeconds: Double, status: SongProgress.Status
    ) throws {
        // Arrange
        let apart = try Self.songPlacedApart(backupSeconds: backupSeconds)

        // Act
        try apart.journal.restore(apart.backup)

        // Assert: one place for the song, the later
        #expect(try apart.journal.statuses(for: apart.person) == ["Song A": status])
        #expect(try apart.journal.archive().songProgress.count == 1)
    }

    /// A journal's store in `folder` with Song A placed twice for Sam, as
    /// an earlier restore could leave it: Working On since +100, and,
    /// under another id, able to play since the start.
    private static func storePlacingSongATwice(in folder: URL) throws -> URL {
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let schema = Schema(versionedSchema: JournalSchemaV25.self)
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
        let sam = Person(name: "Sam", role: .student, color: "blue")
        container.mainContext.insert(sam)
        container.mainContext.insert(
            SongProgress(person: sam, songPath: "Song A", status: .workingOn, at: start + 100))
        container.mainContext.insert(
            SongProgress(person: sam, songPath: "Song A", status: .ableToPlay, at: start))
        try container.mainContext.save()
        return url
    }

    @Test func aSongPlacedTwiceIsPlacedOnceWhereItWasLastPut() throws {
        // Arrange
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "SongProgressTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try Self.storePlacingSongATwice(in: folder)

        // Act: open
        let journal = try Journal(url: url)

        // Assert: placed once, where it was last put
        let sam = try #require(try journal.people().first)
        #expect(try journal.archive().songProgress.count == 1)
        #expect(try journal.statuses(for: sam) == ["Song A": .workingOn])

        // Act: played, then able to play again
        try journal.recordPlay(of: "Song A", for: sam, from: Self.start + 60, seconds: 60)
        try journal.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start + 200)

        // Assert: revisits count from when it could first be played
        #expect(try journal.time(on: "Song A", for: sam).revisits == 1)
    }

    @Test func aSongRestoredIntoCanPlayCountsFromItsMoveThere() throws {
        // Arrange: Song A able to play here, then back to Working On; a
        // backup from before Can play was dated, of Song A placed apart
        // and able to play since later
        let first = try Journal(url: nil)
        let sam = try first.addPerson(named: "Sam", role: .student)
        try first.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start + 300)
        var backup = try first.archive()
        backup.canPlayEntries = []
        var withoutSongs = backup
        withoutSongs.songProgress = []
        let journal = try Journal(url: nil)
        try journal.restore(withoutSongs)
        let person = try #require(try journal.people().first)
        try journal.setStatus(.ableToPlay, of: "Song A", for: person, at: Self.start)
        try journal.setStatus(.workingOn, of: "Song A", for: person, at: Self.start + 100)

        // Act
        try journal.restore(backup)

        // Assert: in Can play since the backup's move, not the first time
        #expect(try journal.canPlayDates(for: person) == ["Song A": Self.start + 300])
    }

    @Test func aSongMovedOnTheMacABackupCameFromTakesItsLaterPlaceAndDate() throws {
        // Arrange: Song A able to play on one Mac, restored on another,
        // then moved on both: back to Working On here, and there to
        // Working On and able to play again, later
        let there = try Journal(url: nil)
        let sam = try there.addPerson(named: "Sam", role: .student)
        try there.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start)
        let here = try Journal(url: nil)
        try here.restore(try there.archive())
        let person = try #require(try here.people().first)
        try there.setStatus(.workingOn, of: "Song A", for: sam, at: Self.start + 100)
        try there.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start + 500)
        try here.setStatus(.workingOn, of: "Song A", for: person, at: Self.start + 300)

        // Act
        try here.restore(try there.archive())

        // Assert: where it was moved last, in Can play since it came back
        #expect(try here.statuses(for: person) == ["Song A": .ableToPlay])
        #expect(try here.canPlayDates(for: person) == ["Song A": Self.start + 500])
    }

    @Test func aSongRestoredIntoCanPlayKeepsTheBackupsDateNotOneFromBeforeItLeftHere() throws {
        // Arrange: Song A able to play here at +200 and back to Working On
        // at +250; the backup has it able to play since +100, then fully
        // learned at +300, dated
        let first = try Journal(url: nil)
        let sam = try first.addPerson(named: "Sam", role: .student)
        try first.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start + 100)
        try first.setStatus(.fullyLearned, of: "Song A", for: sam, at: Self.start + 300)
        let backup = try first.archive()
        var withoutSongs = backup
        withoutSongs.songProgress = []
        withoutSongs.canPlayEntries = []
        let journal = try Journal(url: nil)
        try journal.restore(withoutSongs)
        let person = try #require(try journal.people().first)
        try journal.setStatus(.ableToPlay, of: "Song A", for: person, at: Self.start + 200)
        try journal.setStatus(.workingOn, of: "Song A", for: person, at: Self.start + 250)

        // Act
        try journal.restore(backup)

        // Assert: in Can play since the backup says, not since here
        #expect(try journal.canPlayDates(for: person) == ["Song A": Self.start + 100])
    }

    @Test func aSongMovedWithinCanPlayByABackupKeepsWhenItCameHere() throws {
        // Arrange: Song A able to play here since the start, from before
        // its date was kept; a backup from then too, of it fully learned
        // at +900 under another record
        let first = try Journal(url: nil)
        let sam = try first.addPerson(named: "Sam", role: .student)
        try first.setStatus(.fullyLearned, of: "Song A", for: sam, at: Self.start + 900)
        var backup = try first.archive()
        backup.canPlayEntries = []
        var withoutSongs = backup
        withoutSongs.songProgress = []
        let second = try Journal(url: nil)
        try second.restore(withoutSongs)
        try second.setStatus(
            .ableToPlay, of: "Song A", for: try #require(try second.people().first),
            at: Self.start)
        var undated = try second.archive()
        undated.canPlayEntries = []
        let journal = try Journal(url: nil)
        try journal.restore(undated)
        let person = try #require(try journal.people().first)

        // Act
        try journal.restore(backup)

        // Assert: fully learned, its reviews still counting from the start
        #expect(try journal.statuses(for: person) == ["Song A": .fullyLearned])
        #expect(try journal.canPlayDates(for: person) == ["Song A": Self.start])
    }

    @Test func aRestoredSongAlreadyPlacedKeepsWhenItFirstCouldBePlayed() throws {
        // Arrange: played in Working On, after the backup's able to play
        let apart = try Self.songPlacedApart(backupSeconds: 0)
        let journal = apart.journal
        try journal.recordPlay(of: "Song A", for: apart.person, from: Self.start + 60, seconds: 60)
        try journal.restore(apart.backup)

        // Act
        try journal.setStatus(.ableToPlay, of: "Song A", for: apart.person, at: Self.start + 200)

        // Assert: revisits count from the backup's first time
        #expect(try journal.time(on: "Song A", for: apart.person).revisits == 1)
    }

    @Test func aSongThatCouldBePlayedBeforeItsDateWasKeptKeepsItWhenFullyLearned() throws {
        // Arrange: a song able to play, from a backup from before the
        // date was kept
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start)
        var backup = try journal.archive()
        backup.canPlayEntries = []
        let restored = try Journal(url: nil)
        try restored.restore(backup)
        let person = try #require(try restored.people().first)

        // Act: fully learned, still in Can play
        try restored.setStatus(.fullyLearned, of: "Song A", for: person, at: Self.start + 100)

        // Assert: its reviews still count from when it was last changed
        // before
        #expect(try restored.canPlayDates(for: person) == ["Song A": Self.start])
    }
}

/// When a song came into Can play, as a restore settles it on a song both
/// journals have placed.
@MainActor
struct SongProgressRestoredDateTests {
    private static let start = Date(timeIntervalSince1970: 1_796_342_400)

    @Test func aSongBackInCanPlayOnTheMacABackupCameFromCountsFromItsReturn() throws {
        // Arrange: Song A able to play on one Mac, restored on another,
        // then there back to Working On, able to play again and fully
        // learned; here untouched
        let there = try Journal(url: nil)
        let sam = try there.addPerson(named: "Sam", role: .student)
        try there.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start)
        let here = try Journal(url: nil)
        try here.restore(try there.archive())
        let person = try #require(try here.people().first)
        try there.setStatus(.workingOn, of: "Song A", for: sam, at: Self.start + 100)
        try there.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start + 200)
        try there.setStatus(.fullyLearned, of: "Song A", for: sam, at: Self.start + 300)

        // Act
        try here.restore(try there.archive())

        // Assert: its reviews count from its return, as there
        #expect(try here.statuses(for: person) == ["Song A": .fullyLearned])
        #expect(try here.canPlayDates(for: person) == ["Song A": Self.start + 200])
    }

    @Test func aSongWhosePlaceHereStandsKeepsItsDateOverABackupsEarlierStay() throws {
        // Arrange: Song A able to play here since the start, fully learned
        // at +500; the backup, from another Mac, had it able to play at
        // +200 and back to Working On at +300
        let there = try Journal(url: nil)
        let sam = try there.addPerson(named: "Sam", role: .student)
        let here = try Journal(url: nil)
        try here.restore(try there.archive())
        let person = try #require(try here.people().first)
        try here.setStatus(.ableToPlay, of: "Song A", for: person, at: Self.start)
        try here.setStatus(.fullyLearned, of: "Song A", for: person, at: Self.start + 500)
        try there.setStatus(.ableToPlay, of: "Song A", for: sam, at: Self.start + 200)
        try there.setStatus(.workingOn, of: "Song A", for: sam, at: Self.start + 300)

        // Act
        try here.restore(try there.archive())

        // Assert: placed as here, its reviews counting from the start
        #expect(try here.statuses(for: person) == ["Song A": .fullyLearned])
        #expect(try here.canPlayDates(for: person) == ["Song A": Self.start])
    }
}
