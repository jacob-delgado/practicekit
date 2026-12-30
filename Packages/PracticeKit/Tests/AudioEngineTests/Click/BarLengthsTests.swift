import AudioEngine
import Testing

/// How long a bar lasts where in a song: the song's bar, from its tempo,
/// where the beats found keep the song's pace, and longer or shorter where
/// they come further apart or closer together.
struct BarLengthsTests {
    /// Beats every half second for the song's first half minute, then
    /// every three quarters of a second, as a song slowing to a half-time
    /// feel, to a minute in.
    private static let slowingBeats =
        stride(from: 0, to: 30, by: 0.5).map { $0 } + stride(from: 30, to: 60, by: 0.75).map { $0 }

    @Test func whereTheBeatsKeepAnEvenPaceABarIsTheSongs() {
        // Arrange
        let bars = BarLengths(songBarSeconds: 2, beats: stride(from: 0, to: 60, by: 0.5).map { $0 })

        // Act
        let bar = bars.seconds(over: 10...20)

        // Assert
        #expect(abs(bar - 2) < 1e-9)
    }

    @Test func whereTheBeatsComeFurtherApartABarLastsLonger() {
        // Arrange
        let bars = BarLengths(songBarSeconds: 2, beats: Self.slowingBeats)

        // Act
        let slow = bars.seconds(over: 40...50)
        let fast = bars.seconds(over: 10...20)

        // Assert: half as long again, as the beats are
        #expect(abs(slow / fast - 1.5) < 1e-9)
    }

    @Test func aStretchShorterThanABeatMeasuresByTheBeatsAroundIt() {
        // Arrange
        let bars = BarLengths(songBarSeconds: 2, beats: Self.slowingBeats)

        // Act: a tenth of a second between two beats a slow part's
        // spacing apart
        let between = bars.seconds(over: 40.6...40.7)

        // Assert
        #expect(abs(between / bars.seconds(over: 10...20) - 1.5) < 1e-9)
    }

    @Test func withNoBeatsFoundABarIsTheSongs() {
        // Arrange
        let bars = BarLengths(songBarSeconds: 2.5, beats: [])

        // Act
        let bar = bars.seconds(over: 10...20)

        // Assert
        #expect(bar == 2.5)
    }
}
