import Foundation
import Library
import PracticeVocabulary
import Testing
import Theory

struct SongKeyTests {
    private static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(
            path: "SongKey-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func scale(_ home: String, _ mode: Mode) throws -> ModalScale {
        ModalScale(home: try #require(PitchClass(name: home)), mode: mode)
    }

    private static func chords(_ symbols: String) throws -> [Chord] {
        try symbols.split(separator: " ").map { try #require(Chord(symbol: String($0))) }
    }

    @Test func aSongsHeardAndChosenKeysAreKeptBesideIt() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let key = SongKey(
            heard: try Self.scale("C", .ionian), chosen: try Self.scale("G", .mixolydian))

        // Act
        try key.save(to: song)
        let loaded = try SongKey.load(from: song)

        // Assert
        #expect(loaded == key)
    }

    @Test func aChosenKeyStandsOverWhatTheChordsSuggest() throws {
        // Arrange
        let key = SongKey(heard: try Self.scale("C", .ionian), chosen: try Self.scale("D", .dorian))

        // Act
        let likely = key.likely(typed: try Self.chords("G F C G"), found: [])

        // Assert
        #expect(likely?.name == "D Dorian")
    }

    @Test func withNoneChosenTheChordsAndTheHeardKeyAreWeighed() throws {
        // Arrange: heard as C major, but its chords are G Mixolydian
        let key = SongKey(heard: try Self.scale("C", .ionian))

        // Act
        let likely = key.likely(typed: try Self.chords("G F C G"), found: [])

        // Assert
        #expect(likely?.name == "G Mixolydian")
    }

    @Test func theChordsTypedForTheDrillOutweighTheChordsFound() throws {
        // Arrange
        let key = SongKey(heard: nil)
        let found = try Self.chords("G F C G")

        // Act
        let typed = key.likely(typed: try Self.chords("G D Em C"), found: found)
        let untyped = key.likely(typed: [], found: found)

        // Assert
        #expect(typed?.name == "G Ionian")
        #expect(untyped?.name == "G Mixolydian")
    }

    @Test func aSongsFolderGivesItsLikelyKey() throws {
        // Arrange: heard as C major, with G F C found in it
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        try SongKey(heard: try Self.scale("C", .ionian)).save(to: song)
        let found = try Self.chords("G F C G").enumerated().map {
            ChordTimeline.Change(time: Double($0.offset), chord: $0.element)
        }
        try ChordTimeline(changes: found).save(to: song)

        // Act
        let likely = SongKey.likely(forSongIn: song)

        // Assert
        #expect(likely?.name == "G Mixolydian")
    }

    @Test func aListOfSongsHasEachLikelyKeyReadAwayFromTheCaller() async throws {
        // Arrange: a song with a chosen key, and one with nothing to go on
        let keyed = try Self.folder()
        defer { try? FileManager.default.removeItem(at: keyed) }
        let unknown = try Self.folder()
        defer { try? FileManager.default.removeItem(at: unknown) }
        let dorian = try Self.scale("D", .dorian)
        try SongKey(heard: nil, chosen: dorian).save(to: keyed)
        let songs = [keyed, unknown].map { folder in
            Song(
                id: SongID(), folder: folder, stems: nil,
                facts: SongFacts(title: "Song", recordingSeconds: 180, stemsID: UUID()))
        }

        // Act
        let keys = await SongKey.likelyKeys(of: songs)

        // Assert: the one with a key, by its identity; none for the other
        #expect(keys == [songs[0].id: dorian])
    }

    @Test func aSongNeverAnalyzedHasNoKey() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }

        // Act & Assert
        #expect(try SongKey.load(from: song) == nil)
    }

    /// Try Again redoes a failed choice of key, then a failed save of the
    /// key heard, which reads the file as it is then: the choice stays.
    @MainActor
    @Test func theKeyHeardSavedOnTryingAgainKeepsAKeyChosenSince() throws {
        // Arrange: D Dorian chosen; choosing G Mixolydian fails, then
        // saving the key heard as the song opens, on a full disk
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let file = SongKey.url(in: song)
        try SongKey(heard: nil, chosen: try Self.scale("D", .dorian)).save(to: song)
        let (chosen, heard) = (try Self.scale("G", .mixolydian), try Self.scale("C", .ionian))
        let problems = LibraryProblems()
        var isFull = true
        problems.attempt(.notSaved("key name", ofSong: "Song A", subject: file)) {
            if isFull { throw CocoaError(.fileWriteOutOfSpace) }
            try SongKey(heard: nil, chosen: chosen).save(to: song)
        }
        problems.attempt(.notTidied("key name", ofSong: "Song A", file: file)) {
            if isFull { throw CocoaError(.fileWriteOutOfSpace) }
            try SongKey.keep(heard: heard, inSongAt: song)
        }
        isFull = false

        // Act
        problems.tryAgain()

        // Assert
        #expect(try SongKey.load(from: song) == SongKey(heard: heard, chosen: chosen))
        #expect(problems.message == nil)
    }
}
