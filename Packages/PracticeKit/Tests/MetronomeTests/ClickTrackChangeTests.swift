import Metronome
import Testing

/// The metronome's settings changed while it plays: crossing a tempo
/// where it spaces its clicks otherwise (``ClickSpacing``), or into
/// another time signature, the bar and beat carry on.
struct ClickTrackChangeTests {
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
        beatsAndFrames(of: &track, seconds: seconds).map(\.beat)
    }

    /// The beats `track` clicks over the next `seconds`, in order, each
    /// with the frame it clicks on, counted from the first rendered now.
    private static func beatsAndFrames(
        of track: inout ClickTrack, seconds: Double
    ) -> [(beat: ClickTrack.Position, frame: Int)] {
        var heard: [(beat: ClickTrack.Position, frame: Int)] = []
        var sample: [Float] = [0]
        var last = track.lastBeat
        for frame in 0..<Int(seconds * rate) {
            sample.withUnsafeMutableBufferPointer { track.render(into: $0) }
            if track.lastBeat != last {
                last = track.lastBeat
                heard.append((last, frame))
            }
        }
        return heard
    }

    /// A track in `meter` at `bpm`, no count-in, its clicks a beat
    /// `clicks`.
    private static func track(
        _ meter: Meter, bpm: Double, clicksPerBeat clicks: Int = 1
    ) -> ClickTrack {
        var settings = settings(bpm: bpm)
        settings.setMeter(meter)
        settings.clicksPerBeat = clicks
        return ClickTrack(
            settings: settings, sounds: ClickSounds(sampleRate: rate), sampleRate: rate)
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

    /// From a time signature to another after some beats: the bar
    /// carries on, and the beat where the new bar has it, else the next
    /// bar starts, so the gap click's bars stay where they were.
    @Test(arguments: [
        (
            Meter(beats: 4, noteValue: 4), Meter(beats: 3, noteValue: 4), 6,
            [[1, 2], [2, 0], [2, 1]]
        ),
        (
            Meter(beats: 4, noteValue: 4), Meter(beats: 3, noteValue: 4), 7,
            [[2, 0], [2, 1], [2, 2]]
        ),
        (
            Meter(beats: 3, noteValue: 4), Meter(beats: 4, noteValue: 4), 7,
            [[2, 1], [2, 2], [2, 3]]
        ),
        (
            Meter(beats: 4, noteValue: 4), Meter(beats: 6, noteValue: 8), 6,
            [[2, 0], [2, 1], [3, 0]]
        ),
    ])
    func aNewTimeSignatureKeepsTheBar(
        from meter: Meter, to newMeter: Meter, after played: Int, next: [[Int]]
    ) {
        // Arrange: `played` beats in `meter`, the next one just due
        var track = Self.track(meter, bpm: 120)
        _ = Self.beats(of: &track, seconds: 0.5 * (Double(played) - 0.5))
        var settings = Self.settings(bpm: 120)
        settings.setMeter(newMeter)

        // Act
        track.apply(settings)
        let heard = Self.beats(of: &track, seconds: 0.5 * 6)

        // Assert
        #expect(heard.prefix(next.count).map { [$0.bar, $0.beat] } == next)
    }

    /// Eighths in 4/4 at 120 BPM, beat 4's "and" still to come, into 3/4:
    /// it ends the bar, and the next bar starts on the beat after it.
    @Test func aShorterBarMidBeatEndsWithThatBeatsClicks() {
        // Arrange: bar 2's beat 4 just played, its "and" to come
        var track = Self.track(Meter(beats: 4, noteValue: 4), bpm: 120, clicksPerBeat: 2)
        _ = Self.beats(of: &track, seconds: 0.5 * 7.2)
        var settings = Self.settings(bpm: 120)
        settings.setMeter(Meter(beats: 3, noteValue: 4))
        settings.clicksPerBeat = 2

        // Act
        track.apply(settings)
        let heard = Self.beatsAndFrames(of: &track, seconds: 0.5 * 3)

        // Assert: bar 3's one where beat 5 would have been
        #expect(heard.prefix(2).map { [$0.beat.bar, $0.beat.beat] } == [[2, 0], [2, 1]])
        #expect(abs(Double(heard[0].frame) - Self.rate * 0.4) <= 1)
    }

    /// 3/4 or 5/4 at 260 BPM, every other beat: the bar's one is clicked
    /// in every bar, the beat after an odd bar's last click its next one.
    @Test(arguments: [
        (Meter(beats: 3, noteValue: 4), [[0, 2], [1, 0], [1, 2], [2, 0]]),
        (Meter(beats: 5, noteValue: 4), [[0, 2], [0, 4], [1, 0], [1, 2]]),
    ])
    func aboveTheFastestTempoEveryBarOfAnOddMeterClicksItsOne(meter: Meter, next: [[Int]]) {
        // Arrange
        var track = Self.track(meter, bpm: 260)

        // Act: the first click, bar 1's one, then the next
        let heard = Self.beatsAndFrames(of: &track, seconds: 60 / 260 * 7.5)

        // Assert: the beats, each on its own beat's frame
        let beat = Self.rate * 60 / 260
        let counted = next.map { $0[0] * meter.beats + $0[1] }
        #expect(heard.prefix(next.count).map { [$0.beat.bar, $0.beat.beat] } == next)
        for (click, beats) in zip(heard, counted) {
            #expect(abs(Double(click.frame) - Double(beats) * beat) <= 1)
        }
    }

    /// 6/8 at 20 BPM, a click a beat chosen: a dotted quarter's three
    /// eighths, never two halves of it.
    @Test func belowTheSlowestTempoACompoundBeatClicksItsThreeEighths() {
        // Arrange
        var settings = Self.settings(bpm: 20)
        settings.setMeter(Meter(beats: 6, noteValue: 8))

        // Act
        settings.clicksPerBeat = 1

        // Assert
        #expect(settings.playedClicksPerBeat == 3)
    }

    /// Eighths at 236 BPM, halfway through a beat, crossing to 244: the
    /// next click falls where the eighths reach the next beat, then every
    /// other beat from it.
    @Test func crossingALimitMidBeatGoesOnToTheNextBeat() {
        // Arrange: beat 2's eighth just played, at 1¼ beats
        var track = Self.track(Meter(beats: 4, noteValue: 4), bpm: 236, clicksPerBeat: 2)
        _ = Self.beats(of: &track, seconds: 60 / 236 * 1.25)

        // Act
        track.apply(Self.settings(bpm: 244))
        let heard = Self.beatsAndFrames(of: &track, seconds: 60 / 244 * 5)

        // Assert: beat 3 three quarters of a beat at 236 on, then bar 2's
        // one two beats at 244 after it
        let firstFrame = Self.rate * 60 / 236 * 0.75
        #expect(
            heard.prefix(3).map { [$0.beat.bar, $0.beat.beat] } == [[0, 2], [1, 0], [1, 2]])
        #expect(abs(Double(heard[0].frame) - firstFrame) <= 2)
        #expect(abs(Double(heard[1].frame - heard[0].frame) - Self.rate * 60 / 244 * 2) <= 2)
    }
}
