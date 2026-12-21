import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing
import Theory

/// A song's facts, as import keeps them: begun, finished, found again,
/// renamed, and brought in line with the library's folders.
@MainActor
struct SongFactsTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_342_400)

    /// Harbor Road, as import first finds it.
    private static func harborRoad(_ id: SongID, stemsID: UUID = UUID()) -> FoundSong {
        FoundSong(
            id: id, title: "Harbor Road", artist: "The Tide", album: "Low Water",
            recordingSeconds: 214.5, recordingTuningSemitones: -0.18, stemsID: stemsID,
            stemsGainDB: -2.5)
    }

    @Test func aSongBegunIsListedOnceItsImportFinishes() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        let stemsID = UUID()
        try journal.begin(Self.harborRoad(song, stemsID: stemsID), at: Self.noon)
        let whileImporting = try journal.songs(withIDs: [song])

        // Act
        try journal.finish(song, at: Self.noon + 1)

        // Assert
        #expect(whileImporting == [:])
        #expect(
            try journal.songs(withIDs: [song]) == [
                song: SongFacts(
                    title: "Harbor Road", artist: "The Tide", album: "Low Water",
                    recordingSeconds: 214.5, recordingTuningSemitones: -0.18, stemsID: stemsID,
                    stemsGainDB: -2.5)
            ])
    }

    @Test func aSongBegunAgainIsRefused() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.begin(Self.harborRoad(song))

        // Act & Assert
        #expect(throws: Journal.Failure.songKnown) { try journal.begin(Self.harborRoad(song)) }
    }

    @Test func aSongFinishedTwiceStaysListed() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.begin(Self.harborRoad(song))
        try journal.finish(song)

        // Act
        try journal.finish(song)

        // Assert
        #expect(try journal.songs(withIDs: [song]).keys.map(\.self) == [song])
    }

    @Test func aSongNeverBegunCantBeFinished() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) { try journal.finish(SongID()) }
    }

    @Test func historyNamesNoSongStillImporting() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let song = SongID()
        try journal.begin(Self.harborRoad(song))

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.setStatus(.workingOn, of: song, for: sam)
        }
    }

    @Test func historyNamesNoSongTheJournalDoesntKnow() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.startSession(for: sam, song: SongID(), steps: [(.song, 10)], at: .now)
        }
    }

    @Test func aSongImportedAgainPlaysItsNewTracksUnderThePersonsTitle() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.begin(Self.harborRoad(song))
        try journal.finish(song)
        try journal.setTitle("Harbor Road (live)", ofSong: song)
        let newStems = UUID()

        // Act
        try journal.updateFound(
            FoundSong(
                id: song, title: "Harbor Road", album: "Low Water (Deluxe)",
                recordingSeconds: 214.4, recordingTuningSemitones: 0.02, stemsID: newStems,
                stemsGainDB: -3))

        // Assert: the title is the person's; the artist the file lacked is kept
        #expect(
            try journal.songs(withIDs: [song])[song]
                == SongFacts(
                    title: "Harbor Road (live)", artist: "The Tide", album: "Low Water (Deluxe)",
                    recordingSeconds: 214.4, recordingTuningSemitones: 0.02, stemsID: newStems,
                    stemsGainDB: -3))
    }

    @Test func aSongTheJournalDoesntKnowCantBeUpdatedOrRenamed() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.updateFound(Self.harborRoad(song))
        }
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.setTitle("Night Drive", ofSong: song)
        }
    }

    @Test func aScanFinishesAnImportCutShortOnceItsFolderMovedIn() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.begin(Self.harborRoad(song), at: Self.noon)

        // Act
        try journal.syncSongs([song], scanStartedAt: Self.noon + 5)

        // Assert
        #expect(try journal.songs(withIDs: [song]).keys.map(\.self) == [song])
    }

    @Test func aScanBegunBeforeAnImportBeganLeavesItImporting() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.begin(Self.harborRoad(song), at: Self.noon)

        // Act
        try journal.syncSongs([song], scanStartedAt: Self.noon - 5)

        // Assert
        #expect(try journal.songs(withIDs: [song]) == [:])
    }

    @Test func aScanWithoutASongsFolderLeavesItImporting() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.begin(Self.harborRoad(song), at: Self.noon)

        // Act
        try journal.syncSongs([], scanStartedAt: Self.noon + 5)

        // Assert
        #expect(try journal.songs(withIDs: [song]) == [:])
    }

    /// An import that ends before its song's folder is in forgets the
    /// song, so no record is left with no folder ever to find; one ready,
    /// or one never begun, is left as it is.
    @Test func anAbandonedImportForgetsItsSongButNeverOneReady() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let (importing, ready) = (SongID(), SongID())
        try journal.begin(Self.harborRoad(importing))
        try journal.begin(Self.harborRoad(ready))
        try journal.finish(ready)

        // Act
        try journal.abandon(importing)
        try journal.abandon(ready)
        try journal.abandon(SongID())

        // Assert: the one importing can begin afresh; the one ready is
        // listed
        #expect(throws: Never.self) { try journal.begin(Self.harborRoad(importing)) }
        #expect(try journal.songs(withIDs: [ready]).keys.map(\.self) == [ready])
    }

    /// A song keeps the tempo found and the one a person confirmed apart:
    /// importing it again finds another, and the confirmed stays its full
    /// speed; taking the confirmation back leaves the found.
    @Test func aSongKeepsTheTempoFoundAndTheOneConfirmedApart() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        var found = Self.harborRoad(song)
        found.foundTempoBPM = 91.6
        try journal.begin(found)
        try journal.finish(song)

        // Act: confirmed
        try journal.confirmTempo(46, ofSong: song)

        // Assert
        #expect(
            try journal.songs(withIDs: [song])[song]?.tempo
                == SongTempo(foundBPM: 91.6, confirmedBPM: 46))

        // Act: imported again
        found.foundTempoBPM = 88
        try journal.updateFound(found)

        // Assert: the confirmed stays
        #expect(
            try journal.songs(withIDs: [song])[song]?.tempo
                == SongTempo(foundBPM: 88, confirmedBPM: 46))

        // Act: taken back, as Undo does
        try journal.confirmTempo(nil, ofSong: song)

        // Assert
        #expect(try journal.songs(withIDs: [song])[song]?.tempo == SongTempo(foundBPM: 88))
    }

    /// A song keeps the key heard in its sound and the one a person chose
    /// apart: a key heard again, as the song opens once more, or an import
    /// of it again, leaves the choice as it is.
    @Test func aSongKeepsTheKeyHeardAndTheOneChosenApart() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.begin(Self.harborRoad(song))
        try journal.finish(song)
        let (major, mixolydian) = (
            ModalScale(home: PitchClass(7), mode: .ionian),
            ModalScale(home: PitchClass(7), mode: .mixolydian)
        )

        // Act: heard
        try journal.keepHeardKey(major, ofSong: song)

        // Assert
        #expect(try journal.songs(withIDs: [song])[song]?.key == SongKey(heard: major))

        // Act: chosen, then heard again and imported again
        try journal.chooseKey(mixolydian, ofSong: song)
        try journal.keepHeardKey(major, ofSong: song)
        try journal.updateFound(Self.harborRoad(song))

        // Assert: the choice stays
        #expect(
            try journal.songs(withIDs: [song])[song]?.key
                == SongKey(heard: major, chosen: mixolydian))
    }

    @Test func aSongTheJournalDoesntHaveReadyTakesNoKey() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.begin(Self.harborRoad(song))
        let key = ModalScale(home: PitchClass(0), mode: .ionian)

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.keepHeardKey(key, ofSong: song)
        }
        #expect(throws: Journal.Failure.songUnknown) { try journal.chooseKey(key, ofSong: song) }
    }

    /// A song is in standard tuning with no capo until a person says how
    /// it was recorded, and keeps what they said through Import Again,
    /// which finds no tuning.
    @Test func aSongKeepsHowItWasRecordedThroughImportAgain() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.begin(Self.harborRoad(song))
        try journal.finish(song)

        // Act: as imported
        let imported = try journal.songs(withIDs: [song])[song]?.tuning

        // Assert
        #expect(imported == SongTuning())

        // Act: told, then imported again
        try journal.setTuning(SongTuning(tuning: .dropD, recordedCapo: 2), ofSong: song)
        try journal.updateFound(Self.harborRoad(song))

        // Assert: what was told stays
        #expect(
            try journal.songs(withIDs: [song])[song]?.tuning
                == SongTuning(tuning: .dropD, recordedCapo: 2))
    }

    /// The band's capo goes on any fret a capo goes on, the 12th the
    /// highest, as the Tuning sheet offers and Key moves one; past it,
    /// the song's face is broken.
    @Test(arguments: GuitarSetup.capoFrets)
    func aBandsCapoOnAnyFretACapoGoesOnHoldsTogether(fret: Int) throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.begin(Self.harborRoad(song))
        try journal.finish(song)

        // Act
        try journal.setTuning(SongTuning(recordedCapo: fret), ofSong: song)

        // Assert
        #expect(try journal.invariantViolations() == [])
    }

    @Test(arguments: [GuitarSetup.capoFrets.lowerBound - 1, GuitarSetup.capoFrets.upperBound + 1])
    func aBandsCapoOffTheFretsACapoGoesOnBreaksTheSongsFace(fret: Int) throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.begin(Self.harborRoad(song))
        try journal.finish(song)

        // Act
        try journal.setTuning(SongTuning(recordedCapo: fret), ofSong: song)

        // Assert
        #expect(try journal.invariantViolations().map(\.rule) == ["face SongRecord.tuning"])
    }

    @Test func aSongTheJournalDoesntHaveReadyTakesNoTuning() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.begin(Self.harborRoad(song))

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.setTuning(SongTuning(tuning: .dropD), ofSong: song)
        }
    }

    @Test func theSongsTitlesAreTheReadySongsAlone() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let ready = SongID()
        let importing = SongID()
        try journal.begin(Self.harborRoad(ready))
        try journal.finish(ready)
        try journal.setTitle("Night Drive", ofSong: ready)
        try journal.begin(Self.harborRoad(importing))

        // Act
        let titles = try journal.songTitles()

        // Assert
        #expect(titles == [ready: "Night Drive"])
    }

    /// A song is named by the title kept, and one with none kept, as
    /// one still importing, says it's gone rather than seem untitled.
    @Test func aSongIsNamedByTheTitleKeptOrSaidToBeGone() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let (kept, importing) = (SongID(), SongID())
        try journal.begin(Self.harborRoad(kept))
        try journal.finish(kept)
        try journal.begin(Self.harborRoad(importing))

        // Act
        let names = SongNames(try journal.songTitles())

        // Assert
        #expect(names[kept] == "Harbor Road")
        #expect(names[importing] == "A song no longer in your library")
    }

    /// The rule that no history names a song importing fetches through
    /// every link to a song, those left empty among them.
    @Test func aSongImportingBesideHistoryHoldsTogether() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let played = SongID()
        try journal.know(played)
        try journal.setStatus(.workingOn, of: played, for: sam)
        try journal.recordPlay(of: nil, for: sam, from: Self.noon, seconds: 60)
        try journal.recordPlay(of: played, for: sam, from: Self.noon, seconds: 60)
        try journal.begin(Self.harborRoad(SongID()))

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations == [])
    }
}
