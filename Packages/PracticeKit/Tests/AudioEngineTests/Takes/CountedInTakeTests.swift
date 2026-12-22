import AudioEngine
import Metronome
import PracticeVocabulary
import Testing

/// What a take begun in a count-in keeps (``CountedIn``, ``Recording``):
/// from the count-in's last beat, where a pickup is played, faded in over
/// 10 ms of its own time and out where a loop's end cuts it; nothing
/// where it ended before the song came in. The recorder places a take
/// from the count-in's first click, as `recording(_:countedIn:atSpeed:)`
/// does here.
struct CountedInTakeTests {
    private static let rate = 44_100.0
    /// The song frame the count-in brings the song in at: ten seconds in,
    /// on a beat.
    private static let entry = 441_000
    /// A beat of the song, half a second, in its frames.
    private static let beat = 22_050

    /// Two bars of four counting in to ``entry`` at `speed`, on the song's
    /// beats every half second.
    private static func countIn(atSpeed speed: Double) throws -> CountIn {
        let beats = ClickGrid.asFound.clicks(onBeatsAt: (0..<40).map { Double($0) * 0.5 })
        return try #require(
            CountIn(
                bars: 2, before: beats, of: ClickBar(beats: 4), from: 10,
                outputFramesPerSecond: rate / speed, loudAs: SongClickSetting()))
    }

    /// The input holding 0.5, a string ringing on, heard from `countIn`'s
    /// first click at `speed` until `songFrames` frames of the song after
    /// it comes in (negative: before).
    private static func recording(
        _ songFrames: Int, countedIn countIn: CountIn, atSpeed speed: Double
    ) -> Recording? {
        let countInFrames = Int((Double(countIn.songStarts) * speed).rounded())
        let heard = Int((Double(countInFrames + songFrames) / speed).rounded())
        return Recording(
            samples: [Float](repeating: 0.5, count: max(heard, 0)), sampleRate: rate,
            songRate: rate, sourceStart: entry - countInFrames, speed: speed,
            countedIn: CountedIn(countIn, to: entry, atSpeed: speed))
    }

    @Test(arguments: [1.0, 0.5])
    func aTakeCountedInIsKeptFromTheCountInsLastBeat(speed: Double) throws {
        // Arrange
        let countIn = try Self.countIn(atSpeed: speed)

        // Act
        let countedIn = CountedIn(countIn, to: Self.entry, atSpeed: speed)

        // Assert: the song comes in at the entry, and the take is kept
        // from the beat before, where a pickup is played
        #expect(countedIn.songComesIn == Self.entry)
        #expect(countedIn.keptFrom == Self.entry - Self.beat)
    }

    /// Cut on the last beat, where the guitar may ring, the take rises
    /// from silence over 441 of its frames, 10 ms at the song's rate in
    /// the take's own time, whatever the speed; then it is as played.
    @Test(arguments: [1.0, 0.5])
    func itsTakeStartsOnTheLastBeatFadingIn(speed: Double) throws {
        // Arrange: heard from the first click to a second into the song
        let countIn = try Self.countIn(atSpeed: speed)
        let recording = try #require(
            Self.recording(44_100, countedIn: countIn, atSpeed: speed))

        // Act
        let take = recording.take()

        // Assert
        #expect(take.sourceStart == Self.entry - Self.beat)
        #expect(take.samples.count == Int(Double(Self.beat + 44_100) / speed))
        #expect(take.samples.first == 0)
        #expect(abs(take.samples[220] - 0.5 * 220 / 441) < 1e-6)
        #expect(take.samples[441...].allSatisfy { $0 == 0.5 })
    }

    /// Stopped on the count-in's last beat, a quarter second before the
    /// song came in: it heard the pickup's beat, but none of the song.
    @Test func aTakeStoppedBeforeTheSongCameInIsNone() throws {
        // Arrange
        let countIn = try Self.countIn(atSpeed: 1)

        // Act
        let recording = Self.recording(-11_025, countedIn: countIn, atSpeed: 1)

        // Assert
        #expect(recording == nil)
    }

    @Test func aRecordingOfNothingIsNone() {
        // Act
        let recording = Recording(
            samples: [], sampleRate: Self.rate, songRate: Self.rate, sourceStart: 0, speed: 1)

        // Assert
        #expect(recording == nil)
    }

    /// The run counted in to ten seconds, past a loop that ends on the
    /// beat before: the take's pass ended before the song came in.
    @Test func aTakeEndedAtTheLoopsEndBeforeTheSongCameInIsNone() throws {
        // Arrange: heard from the first click to a second into the song
        let countIn = try Self.countIn(atSpeed: 1)
        let recording = try #require(Self.recording(44_100, countedIn: countIn, atSpeed: 1))

        // Act
        let ended = recording.ending(at: Self.entry - Self.beat)

        // Assert
        #expect(ended == nil)
    }

    /// Ended at the loop's end a beat after the song came in, where the
    /// guitar rings on: the take stops there, falling to silence.
    @Test func aTakeEndedAtTheLoopsEndAfterTheSongCameInFadesOutThere() throws {
        // Arrange: heard from the first click to a second into the song
        let countIn = try Self.countIn(atSpeed: 1)
        let recording = try #require(Self.recording(44_100, countedIn: countIn, atSpeed: 1))

        // Act
        let take = try #require(recording.ending(at: Self.entry + Self.beat)).take()

        // Assert: from the last beat to the loop's end, then silent
        #expect(take.sourceRange == (Self.entry - Self.beat)..<(Self.entry + Self.beat))
        #expect(take.samples.last == 0)
        #expect(take.samples[take.samples.count - 442] == 0.5)
    }
}
