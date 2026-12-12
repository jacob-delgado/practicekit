import Metronome
import Testing

/// The metronome crossing a tempo where it spaces its clicks otherwise
/// (``ClickSpacing``) while it plays: the bar and beat carry on.
struct ClickTrackSpacingTests {
    private static let rate = 48_000.0

    /// No count-in, 4/4, at `bpm`.
    private static func settings(bpm: Double) -> MetronomeSettings {
        var settings = MetronomeSettings()
        settings.countInBars = 0
        settings.tempoBPM = bpm
        return settings
    }

    /// The beats `track` clicks over the next `seconds`, in order.
    private static func beats(
        of track: inout ClickTrack, seconds: Double
    ) -> [ClickTrack.Position] {
        var heard: [ClickTrack.Position] = []
        var sample: [Float] = [0]
        var last = track.lastBeat
        for _ in 0..<Int(seconds * rate) {
            sample.withUnsafeMutableBufferPointer { track.render(into: $0) }
            if track.lastBeat != last {
                last = track.lastBeat
                heard.append(last)
            }
        }
        return heard
    }

    /// From a tempo to another across a limit, after some beats: the bar
    /// and beat of the next clicks.
    @Test(arguments: [
        (236.0, 244.0, 6, [[1, 2], [2, 0], [2, 2]]),
        (236.0, 244.0, 5, [[1, 2], [2, 0], [2, 2]]),
        (31.0, 29.0, 6, [[1, 2], [1, 3], [2, 0]]),
    ])
    func crossingALimitKeepsTheBar(
        from bpm: Double, to newBPM: Double, after played: Int, next: [[Int]]
    ) {
        // Arrange: `played` beats at `bpm`, the next one just due
        var track = ClickTrack(
            settings: Self.settings(bpm: bpm), sounds: ClickSounds(sampleRate: Self.rate),
            sampleRate: Self.rate)
        _ = Self.beats(of: &track, seconds: 60 / bpm * (Double(played) - 0.5))

        // Act
        track.apply(Self.settings(bpm: newBPM))
        let heard = Self.beats(of: &track, seconds: 60 / newBPM * 6)

        // Assert: on from where it was, every other beat landing on the
        // bar's first and third, a beat late after an odd one
        #expect(heard.prefix(next.count).map { [$0.bar, $0.beat] } == next)
    }
}
