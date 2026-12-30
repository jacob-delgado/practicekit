import Library
import PracticeVocabulary
import Testing

/// The tempo a song takes from the beats found in its drums.
struct SongTempoFromBeatsTests {
    /// Only a song with no tempo at all takes it, and only a tempo a
    /// song's beat can have, from 40 to 240, as import and Song Tempo keep.
    @Test(arguments: [
        (SongTempo(), 120.0, true),
        (SongTempo(), 40, true),
        (SongTempo(), 240, true),
        (SongTempo(), 39.5, false),
        (SongTempo(), 250, false),
        (SongTempo(foundBPM: 92), 120, false),
        (SongTempo(confirmedBPM: 46), 92, false),
    ])
    func aSongTakesItsBeatsTempoOnlyWithNoTempo(
        tempo: SongTempo, beatsBPM bpm: Double, takes expected: Bool
    ) {
        // Act
        let takes = tempo.takes(beatsTempo: bpm)

        // Assert
        #expect(takes == expected)
    }
}
