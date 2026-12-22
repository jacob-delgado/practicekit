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
    /// No takes played along.
    private static let noTakes = TakeList([])

    /// The song's beats found every half second from `first` seconds.
    private static func beats(from first: Double, count: Int) -> [Double] {
        (0..<count).map { first + Double($0) * 0.5 }
    }

    /// Two bars of four counting in to `seconds` into the song at `speed`,
    /// on its beats found at `beats` seconds, every half second from the
    /// top unless said.
    private static func countIn(
        to seconds: Double = 10, atSpeed speed: Double = 1,
        overBeatsAt beats: [Double] = beats(from: 0, count: 40)
    ) throws -> CountIn {
        try #require(
            CountIn(
                bars: 2, before: ClickGrid.asFound.clicks(onBeatsAt: beats),
                of: ClickBar(beats: 4), from: seconds, outputFramesPerSecond: rate / speed,
                loudAs: SongClickSetting()))
    }

    /// The input holding 0.5, a string ringing on, heard from `countIn`'s
    /// first click at `speed` until `songFrames` frames of the song after
    /// it comes in at song frame `entry` (negative: before).
    private static func recording(
        _ songFrames: Int, countedIn countIn: CountIn, to entry: Int = entry,
        atSpeed speed: Double
    ) -> Recording? {
        let countInFrames = Int((Double(countIn.songStarts) * speed).rounded())
        let heard = Int((Double(countInFrames + songFrames) / speed).rounded())
        return Recording(
            samples: [Float](repeating: 0.5, count: max(heard, 0)), sampleRate: rate,
            songRate: rate, sourceStart: entry - countInFrames, speed: speed,
            countedIn: CountedIn(countIn, to: entry, atSpeed: speed, alongWith: Self.noTakes))
    }

    @Test(arguments: [1.0, 0.5])
    func aTakeCountedInIsKeptFromTheCountInsLastBeat(speed: Double) throws {
        // Arrange
        let countIn = try Self.countIn(atSpeed: speed)

        // Act
        let countedIn = CountedIn(countIn, to: Self.entry, atSpeed: speed, alongWith: Self.noTakes)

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
        let countIn = try Self.countIn()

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
        let countIn = try Self.countIn()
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
        let countIn = try Self.countIn()
        let recording = try #require(Self.recording(44_100, countedIn: countIn, atSpeed: 1))

        // Act
        let take = try #require(recording.ending(at: Self.entry + Self.beat)).take()

        // Assert: from the last beat to the loop's end, then silent
        #expect(take.sourceRange == (Self.entry - Self.beat)..<(Self.entry + Self.beat))
        #expect(take.samples.last == 0)
        #expect(take.samples[take.samples.count - 442] == 0.5)
    }

    /// An intro with no beat found for a while: the count-in counts in to
    /// the first, its last clicks played over the song, which comes in at
    /// once from the top. The take keeps the song from where it came in,
    /// never from a click after: what was played before it is the
    /// person's intro.
    @Test(arguments: [1.0, 10.0])
    func aTakeFromTheTopIsKeptFromTheSongsStartWhateverItsFirstBeat(firstBeat: Double) throws {
        // Arrange
        let countIn = try Self.countIn(
            to: 0, overBeatsAt: Self.beats(from: firstBeat, count: 40))

        // Act
        let countedIn = CountedIn(countIn, to: 0, atSpeed: 1, alongWith: Self.noTakes)

        // Assert
        #expect(countedIn.keptFrom == 0)
    }

    /// Moved in the count-in to 25 s, in a stretch with no beats found
    /// (from 20 s to 30 s): the clicks lead to the beat at 30 s, over the
    /// song, which comes in at 25 s at once.
    @Test func movedIntoAStretchWithNoBeatsATakeIsKeptFromWhereTheSongCameIn() throws {
        // Arrange
        let countIn = try Self.countIn(to: 25, overBeatsAt: Self.gappedBeats)

        // Act
        let countedIn = CountedIn(countIn, to: Self.gapEntry, atSpeed: 1, alongWith: Self.noTakes)

        // Assert
        #expect(countedIn.keptFrom == Self.gapEntry)
    }

    /// Marked a miss at 27 s, before the count-in's last click over the
    /// song at 29.5 s: the take keeps the two seconds played since the
    /// song came in, not nothing.
    @Test func aTakeStoppedBeforeALastClickOverTheSongKeepsWhatWasPlayed() throws {
        // Arrange: counted in to 25 s, heard to 27 s
        let countIn = try Self.countIn(to: 25, overBeatsAt: Self.gappedBeats)
        let recording = try #require(
            Self.recording(88_200, countedIn: countIn, to: Self.gapEntry, atSpeed: 1))

        // Act
        let take = recording.take()

        // Assert
        #expect(take.sourceStart == Self.gapEntry)
        #expect(take.samples.count == 88_200)
    }

    /// Beats found to 20 s, then none until 30 s.
    private static let gappedBeats = beats(from: 0, count: 41) + beats(from: 30, count: 20)
    /// 25 s into the song, in the stretch with no beats.
    private static let gapEntry = 1_102_500

    /// A take begun in the count-in, after an earlier take played along at
    /// its speed whose end falls in the count-in's last beat (a verse's
    /// last strum ringing, before the chorus counted in), is kept from
    /// where the earlier take ends: the later take is heard where takes
    /// overlap, and would cover that strum with the count-in's click. One
    /// that reaches past the entry is heard to it; a take at another
    /// speed, which doesn't play along, or one apart from the beat, keeps
    /// the beat.
    @Test(arguments: [
        (5.0, 9.8, 1.0, entry - 8_820),
        (9.6, 9.8, 1.0, entry - 8_820),
        (5.0, 12.0, 1.0, entry),
        (5.0, 9.8, 0.5, entry - beat),
        (5.0, 9.4, 1.0, entry - beat),
        (10.2, 12.0, 1.0, entry - beat),
    ])
    func aTakeIsKeptFromNoEarlierThanAnEarlierTakesEndInItsBeat(
        earlierFrom start: Double, to end: Double, atSpeed earlierSpeed: Double, keptFrom: Int
    ) throws {
        // Arrange
        let countIn = try Self.countIn()
        let earlier = Take(
            samples: [Float](
                repeating: 0.5, count: Int(((end - start) * Self.rate / earlierSpeed).rounded())),
            sourceStart: Int((start * Self.rate).rounded()), speed: earlierSpeed)

        // Act
        let countedIn = CountedIn(
            countIn, to: Self.entry, atSpeed: 1, alongWith: TakeList([earlier]))

        // Assert
        #expect(countedIn.keptFrom == keptFrom)
    }
}
