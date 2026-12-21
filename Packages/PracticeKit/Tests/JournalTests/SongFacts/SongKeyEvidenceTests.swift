import Foundation
import Journal
import PracticeVocabulary
import Testing
import Theory

/// The song "Harbor Road" names in these tests.
private let harborRoad = SongID()
/// The song "Morning Light" names in these tests.
private let morningLight = SongID()

/// A song's likely key: what the journal reads for it, only what weighs
/// in, and the guess worked out from that away from the main actor.
@MainActor
struct SongKeyEvidenceTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    private static func chord(_ symbol: String) throws -> Chord {
        try #require(Chord(symbol: symbol))
    }

    private static func chords(_ symbols: String...) throws -> [Chord] {
        try symbols.map(chord)
    }

    /// `symbols`, a change every two seconds from the start.
    private static func changes(_ symbols: String...) throws -> [ChordTimeline.Change] {
        try symbols.enumerated().map {
            ChordTimeline.Change(time: Double($0.offset) * 2, chord: try chord($0.element))
        }
    }

    @Test func aSongsKeyHeardAndItsChordsFoundGiveItsLikelyKey() async throws {
        // Arrange: heard as C major, with G F C found in it
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.keepHeardKey(ModalScale(home: PitchClass(0), mode: .ionian), ofSong: harborRoad)
        try journal.keepFoundChords(
            try Self.changes("G", "F", "C", "G"), of: harborRoad, at: Self.noon)

        // Act
        let keys = await SongKeyEvidence.likelyKeys(
            of: try journal.keyEvidence(of: [harborRoad]))

        // Assert
        #expect(keys[harborRoad]?.name == "G Mixolydian")
    }

    @Test func chordsTypedOutweighChordsFoundInTheLikelyKey() async throws {
        // Arrange: G F C found, A D E typed
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.keepFoundChords(
            try Self.changes("G", "F", "C", "G"), of: harborRoad, at: Self.noon)
        try journal.setProgression(try Self.chords("A", "D", "E", "A"), of: harborRoad)

        // Act
        let keys = await SongKeyEvidence.likelyKeys(
            of: try journal.keyEvidence(of: [harborRoad]))

        // Assert
        #expect(keys[harborRoad] == ModalScale(home: PitchClass(9), mode: .ionian))
    }

    @Test func aListOfSongsHasEachLikelyKeyAndNoneWithNothingToGoOn() async throws {
        // Arrange: Harbor Road's key chosen, Morning Light with nothing
        let journal = try Journal.inMemory(knowing: harborRoad, morningLight)
        let dorian = ModalScale(home: PitchClass(2), mode: .dorian)
        try journal.chooseKey(dorian, ofSong: harborRoad)

        // Act
        let keys = await SongKeyEvidence.likelyKeys(
            of: try journal.keyEvidence(of: [harborRoad, morningLight]))

        // Assert
        #expect(keys == [harborRoad: dorian])
    }

    /// Only what weighs in is read: no chords for a song with a key
    /// chosen, none found for one with chords typed.
    @Test func onlyWhatWeighsInIsRead() throws {
        // Arrange: both songs with chords found and typed; Harbor Road's
        // key chosen
        let journal = try Journal.inMemory(knowing: harborRoad, morningLight)
        for song in [harborRoad, morningLight] {
            try journal.keepFoundChords(try Self.changes("G", "F", "C"), of: song, at: Self.noon)
            try journal.setProgression(try Self.chords("A", "D", "E"), of: song)
        }
        let dorian = ModalScale(home: PitchClass(2), mode: .dorian)
        try journal.chooseKey(dorian, ofSong: harborRoad)

        // Act
        let evidence = try journal.keyEvidence(of: [harborRoad, morningLight])

        // Assert
        #expect(evidence[harborRoad] == SongKeyEvidence(key: SongKey(chosen: dorian)))
        #expect(
            evidence[morningLight]
                == SongKeyEvidence(key: SongKey(), typed: try Self.chords("A", "D", "E")))
    }

    @Test func aSongWithNoChordsTypedReadsTheChordsFoundInTime() throws {
        // Arrange: G twice, then F and C
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.keepFoundChords(
            try Self.changes("G", "G", "F", "C"), of: harborRoad, at: Self.noon)

        // Act
        let evidence = try journal.keyEvidence(of: [harborRoad])

        // Assert
        #expect(
            evidence[harborRoad]?.found
                == (try journal.chordTimeline(of: harborRoad))?.changes.map(\.chord))
        #expect(evidence[harborRoad]?.typed == [])
    }

    /// Cancelled, as a newer read takes over, the guess stops at once.
    @Test func aCancelledGuessStops() async throws {
        // Arrange
        let evidence = [
            harborRoad: SongKeyEvidence(key: SongKey(), found: try Self.chords("G", "F", "C"))
        ]

        // Act
        let keys = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await SongKeyEvidence.likelyKeys(of: evidence)
        }.value

        // Assert
        #expect(keys.isEmpty)
        #expect(await SongKeyEvidence.likelyKeys(of: evidence)[harborRoad] != nil)
    }
}
