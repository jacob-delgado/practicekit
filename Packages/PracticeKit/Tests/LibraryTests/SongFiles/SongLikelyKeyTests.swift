import Foundation
import Library
import PracticeVocabulary
import Testing
import Theory

/// A song's likely key, from its key as the journal keeps it and the
/// chords kept beside it.
struct SongLikelyKeyTests {
    private static func song(key: SongKey) throws -> Song {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "SongKey-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return Song(
            id: SongID(), folder: folder, stems: nil,
            facts: SongFacts(title: "Song", recordingSeconds: 180, stemsID: UUID(), key: key))
    }

    private static func scale(_ home: String, _ mode: Mode) throws -> ModalScale {
        ModalScale(home: try #require(PitchClass(name: home)), mode: mode)
    }

    @Test func aSongsKeyHeardAndItsChordsFoundGiveItsLikelyKey() throws {
        // Arrange: heard as C major, with G F C found in it
        let song = try Self.song(key: SongKey(heard: try Self.scale("C", .ionian)))
        defer { try? FileManager.default.removeItem(at: song.folder) }
        let found = try ["G", "F", "C", "G"].enumerated().map {
            ChordTimeline.Change(
                time: Double($0.offset), chord: try #require(Chord(symbol: $0.element)))
        }
        try ChordTimeline(changes: found).save(to: song.folder)

        // Act
        let likely = SongKey.likely(of: song)

        // Assert
        #expect(likely?.name == "G Mixolydian")
    }

    @Test func aListOfSongsHasEachLikelyKeyReadAwayFromTheCaller() async throws {
        // Arrange: a song with a chosen key, and one with nothing to go on
        let dorian = try Self.scale("D", .dorian)
        let songs = [
            try Self.song(key: SongKey(chosen: dorian)), try Self.song(key: SongKey()),
        ]
        defer { for song in songs { try? FileManager.default.removeItem(at: song.folder) } }

        // Act
        let keys = await SongKey.likelyKeys(of: songs)

        // Assert: the one with a key, by its identity; none for the other
        #expect(keys == [songs[0].id: dorian])
    }
}
