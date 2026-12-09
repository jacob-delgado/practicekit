import Audio
import Foundation
import Library
import Testing

struct SongInfoTests {
    @Test func readsTempoAndTuningWrittenByThePythonScript() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = try folder.write(
            #"{"bpm": 123.0, "tuning": 0.17, "music_added": ["a.m4a"]}"#, at: "info.json")

        // Act
        let info = SongInfo.load(from: file)

        // Assert
        #expect(info.tempoBPM == 123.0)
        #expect(info.tuningOffset == Semitones(0.17))
    }

    @Test func aMissingFileMeansNothingIsKnownYet() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }

        // Act
        let info = SongInfo.load(from: folder.url.appending(path: "info.json"))

        // Assert
        #expect(info == SongInfo())
    }

    @Test func anUnreadableFileIsTreatedAsUnknownAndReanalyzed() throws {
        // Arrange: the script cached nothing it could not parse either
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = try folder.write("{not json", at: "info.json")

        // Act
        let info = SongInfo.load(from: file)

        // Assert
        #expect(info == SongInfo())
    }

    @Test func readingTheInfoOfASongWhoseFolderIsGoneThrows() throws {
        // Arrange: its drive was disconnected, say
        let folder = try TemporaryFolder()
        let song = folder.url.appending(path: "Gone")

        // Act & Assert: an error, never the empty info a save would write
        // over the real file once the drive is back
        #expect(throws: SongFile.Failure.unreadable) { try SongInfo.read(inSongFolder: song) }
        folder.remove()
    }

    @Test func readingTheInfoOfASongWithoutOneIsNothingKnownYet() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }

        // Act
        let info = try SongInfo.read(inSongFolder: folder.url)

        // Assert
        #expect(info == SongInfo())
    }

    @Test func readingTheInfoReadsItsTempo() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write(#"{"bpm": 92.4, "bpm_confirmed": true}"#, at: "info.json")

        // Act
        let info = try SongInfo.read(inSongFolder: folder.url)

        // Assert
        #expect(info == SongInfo(tempoBPM: 92.4, isTempoConfirmed: true))
    }

    @Test func savingWritesWhatTheScriptReadsAndKeepsItsOtherKeys() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = try folder.write(#"{"music_added": ["a.m4a"]}"#, at: "info.json")
        let info = SongInfo(tempoBPM: 96, tuningOffset: Semitones(-0.2))

        // Act
        try info.save(to: file)

        // Assert
        #expect(SongInfo.load(from: file) == info)
        let stored =
            try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
        #expect(stored?["music_added"] as? [String] == ["a.m4a"])
    }

    @Test func savingCreatesTheFileWhenThereIsNone() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: "Song/info.json")

        // Act
        try SongInfo(tempoBPM: 120).save(to: file)

        // Assert
        #expect(SongInfo.load(from: file) == SongInfo(tempoBPM: 120))
    }

    @Test func theSongsTagsAreKeptToo() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: "info.json")
        let info = SongInfo(
            tempoBPM: 120, title: "Morning Tone", artist: "The Sines", album: "Waves")

        // Act
        try info.save(to: file)

        // Assert
        #expect(SongInfo.load(from: file) == info)
    }

    @Test func savingOverADamagedFileSetsItAsideFirst() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = try folder.write("{not json", at: "info.json")

        // Act
        try SongInfo(tempoBPM: 120).save(to: file)

        // Assert: what it held is kept beside it
        #expect(SongInfo.load(from: file) == SongInfo(tempoBPM: 120))
        #expect(
            try String(contentsOf: folder.url.appending(path: "info.damaged.json"), encoding: .utf8)
                == "{not json")
    }

    @Test func savingOverAFileThatCantBeReadStopsSoItsOtherKeysStay() throws {
        // Arrange: a folder stands where the file would be
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: "info.json")
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)

        // Act & Assert
        #expect(throws: SongFile.Failure.unreadable) {
            try SongInfo(tempoBPM: 120).save(to: file)
        }
    }

    @Test func aFoundTempoStartsUnconfirmed() throws {
        // Arrange: a tempo the import found, as the script wrote it
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = try folder.write(#"{"bpm": 184.0}"#, at: "info.json")

        // Act
        let info = SongInfo.load(from: file)

        // Assert
        #expect(info.tempoBPM == 184)
        #expect(!info.isTempoConfirmed)
    }

    @Test(arguments: [
        (TempoCorrection.halve, 184.0, 92.0), (.double, 46, 92), (.third, 276, 92),
        (.triple, 30, 90), (.tapped(bpm: 96), 184, 96),
    ])
    func aCorrectedTempoIsConfirmed(correction: TempoCorrection, found: Double, corrected: Double) {
        // Arrange
        let info = SongInfo(tempoBPM: found, title: "Harbor Road")

        // Act
        let fixed = info.correctingTempo(correction)

        // Assert: the tempo moves and is confirmed, the one found kept
        #expect(
            fixed
                == SongInfo(
                    tempoBPM: corrected, isTempoConfirmed: true, foundTempoBPM: found,
                    title: "Harbor Road"))
    }

    @Test func goingBackToTheFoundTempoGivesItExactly() throws {
        // Arrange: found at 93, halved to 47 (46.5 rounded)
        let halved = try #require(SongInfo(tempoBPM: 93).correctingTempo(.halve))

        // Act
        let back = halved.correctingTempo(.asFound)

        // Assert: 93, not 47 doubled to 94
        #expect(halved.tempoBPM == 47)
        #expect(back?.tempoBPM == 93)
    }

    @Test func theTempoFoundIsSavedWithACorrectionAndReadBack() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: "info.json")
        let halved = try #require(SongInfo(tempoBPM: 93.2).correctingTempo(.halve))

        // Act
        try halved.save(to: file)

        // Assert
        #expect(SongInfo.load(from: file).foundTempoBPM == 93.2)
        #expect(SongInfo.load(from: file).tempo == CorrectableTempo(fullSpeed: 47, found: 93))
    }

    @Test func aTempoConfirmedBeforeTheFoundOneWasKeptIsCorrectedFromItself() throws {
        // Arrange: confirmed by an earlier version, which kept no found tempo
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = try folder.write(#"{"bpm": 46.0, "bpm_confirmed": true}"#, at: "info.json")

        // Act
        let tempo = SongInfo.load(from: file).tempo

        // Assert
        #expect(tempo == CorrectableTempo(fullSpeed: 46, found: 46))
    }

    @Test(arguments: [(TempoCorrection.halve, 46.0), (.double, 184)])
    func aCorrectionIsOfTheWholeTempoFoundAndSavesAWholeTempo(
        correction: TempoCorrection, corrected: Double
    ) {
        // Arrange: found at 91.6, shown as 92
        let info = SongInfo(tempoBPM: 91.6)

        // Act
        let fixed = info.correctingTempo(correction)

        // Assert: of 92, never 45.8 or 183.2
        #expect(fixed?.tempoBPM == corrected)
    }

    @Test func aTempoWithNothingFoundCanOnlyBeTapped() {
        // Arrange
        let info = SongInfo()

        // Act
        let halved = info.correctingTempo(.halve)
        let tapped = info.correctingTempo(.tapped(bpm: 96))

        // Assert
        #expect(halved == nil)
        #expect(tapped?.tempoBPM == 96)
    }

    @Test func aTempoThatLooksRightIsConfirmedAsItIs() {
        // Arrange
        let info = SongInfo(tempoBPM: 92)

        // Act
        let confirmed = info.confirmingTempo()

        // Assert
        #expect(confirmed == SongInfo(tempoBPM: 92, isTempoConfirmed: true, foundTempoBPM: 92))
    }

    @Test(arguments: [(tempo: 92.4, fullSpeed: 92), (tempo: 184.8, fullSpeed: 185)])
    func theFullSpeedIsTheTempoToTheNearestBPM(tempo: Double, fullSpeed: Int) {
        // Arrange
        let info = SongInfo(tempoBPM: tempo)

        // Act
        let speed = info.fullSpeedBPM

        // Assert
        #expect(speed == fullSpeed)
    }

    @Test func aConfirmedTempoIsSavedAndReadBack() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: "info.json")
        let info = SongInfo(tempoBPM: 92, isTempoConfirmed: true)

        // Act
        try info.save(to: file)

        // Assert
        #expect(SongInfo.load(from: file) == info)
    }

    @Test func aFoundTempoNeverReplacesAConfirmedOne() throws {
        // Arrange: the song imported again finds its tempo afresh
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: "info.json")
        try SongInfo(tempoBPM: 92, isTempoConfirmed: true, title: "Harbor Road").save(to: file)

        // Act
        try SongInfo(tempoBPM: 184, title: "Harbor Road (Live)").save(to: file)

        // Assert: the rest of what was found is saved, the tempo as found
        #expect(
            SongInfo.load(from: file)
                == SongInfo(
                    tempoBPM: 92, isTempoConfirmed: true, foundTempoBPM: 184,
                    title: "Harbor Road (Live)"))
    }

    @Test func whatChangesWithATempoIsDoneOnceTheTempoIsSaved() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: "info.json")
        let found = SongInfo(tempoBPM: 184)
        try found.save(to: file)
        let halved = SongInfo(tempoBPM: 92, isTempoConfirmed: true)
        var savedWhenDone: SongInfo?

        // Act
        try halved.save(to: file, over: found) { savedWhenDone = SongInfo.load(from: file) }

        // Assert
        #expect(savedWhenDone == halved)
        #expect(SongInfo.load(from: file) == halved)
    }

    @Test func aTempoWhoseChangesCantBeMadeIsPutBack() throws {
        // Arrange: the journal's runs at the old tempo couldn't be moved
        struct JournalFull: Error {}
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: "info.json")
        let found = SongInfo(tempoBPM: 184, title: "Harbor Road")
        try found.save(to: file)
        let halved = SongInfo(tempoBPM: 92, isTempoConfirmed: true, title: "Harbor Road")
        var savedWhileFailing: SongInfo?

        // Act
        #expect(throws: JournalFull.self) {
            try halved.save(to: file, over: found) {
                savedWhileFailing = SongInfo.load(from: file)
                throw JournalFull()
            }
        }

        // Assert: it was saved, then put back, so the song and its runs
        // still agree
        #expect(savedWhileFailing == halved)
        #expect(SongInfo.load(from: file) == found)
    }

    @Test func aTempoThatCantBePutBackSaysItDisagreesWithItsChanges() throws {
        // Arrange: the journal's runs couldn't be moved, and by then the
        // song's folder can't be written either
        struct JournalFull: Error {}
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: "info.json")
        let found = SongInfo(tempoBPM: 184)
        try found.save(to: file)
        let halved = SongInfo(tempoBPM: 92, isTempoConfirmed: true)
        let path = folder.url.path(percentEncoded: false)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        }

        // Act
        #expect(throws: SongInfo.Disagreement.self) {
            try halved.save(to: file, over: found) {
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o555], ofItemAtPath: path)
                throw JournalFull()
            }
        }

        // Assert: the song has the new tempo, its runs the old
        #expect(SongInfo.load(from: file) == halved)
    }
}
