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

    /// The song's bar for ``slowingBeats`` with four of them in a bar.
    private static let slowingSongBar = 4 * 59.25 / 99

    @Test func theBarBeforeAPartAndTheBarAfterAreMeasuredWhereTheyLie() {
        // Arrange: four beats a bar, half a second apart before 0:30 and
        // three quarters after
        let bars = BarLengths(songBarSeconds: Self.slowingSongBar, beats: Self.slowingBeats)

        // Act
        let leadIn = bars.seconds(before: 30)
        let landing = bars.seconds(after: 30)

        // Assert
        #expect(abs(leadIn - 2) < 1e-9)
        #expect(abs(landing - 3) < 1e-9)
    }

    @Test func aStretchAtTheSongsEndsMeasuresByTheBeatsNearest() {
        // Arrange: beats from a quarter second in
        let beats = Self.slowingBeats.map { $0 + 0.25 }
        let bars = BarLengths(songBarSeconds: Self.slowingSongBar, beats: beats)

        // Act
        let intro = bars.seconds(over: 0...4)
        let ending = bars.seconds(over: 56...60)

        // Assert
        #expect(abs(intro - bars.seconds(over: 10...20)) < 1e-9)
        #expect(abs(ending - bars.seconds(over: 40...50)) < 1e-9)
    }

    @Test func aStretchShorterThanABeatInASwungPartMeasuresByABarAroundIt() {
        // Arrange: beats a long and a short apart, 0.6 then 0.4 seconds,
        // as a tracker may follow swung eighths: half a second on average
        let beats = (0..<120).map { Double($0 / 2) + ($0.isMultiple(of: 2) ? 0 : 0.6) }
        let bars = BarLengths(songBarSeconds: 2, beats: beats)

        // Act: a tenth of a second inside a long one
        let between = bars.seconds(over: 10.1...10.2)

        // Assert: near the song's bar, not a long eighth's
        #expect(abs(between - 2) < 0.15)
    }
}
