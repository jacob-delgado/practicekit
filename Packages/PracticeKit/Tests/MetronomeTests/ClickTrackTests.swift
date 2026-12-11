import Metronome
import Testing

struct ClickTrackTests {
    private static let rate = 48_000.0

    /// 7/8 as 2+2+3, as the meter offers it.
    private static func twoTwoThree() throws -> BeatGrouping {
        try #require(Meter(beats: 7, noteValue: 8).groupings.first { $0.name == "2+2+3" })
    }

    /// One click as rendered.
    private struct Click {
        /// The frame it starts on.
        let frame: Int
        /// Its peak level.
        let peak: Float
        /// How often its first thousand samples change sign: the higher its
        /// pitch, the more.
        let crossings: Int
    }

    /// Renders `seconds` and returns the clicks heard.
    private static func clicks(_ settings: MetronomeSettings, seconds: Double) -> [Click] {
        var track = ClickTrack(
            settings: settings, sounds: ClickSounds(sampleRate: rate), sampleRate: rate)
        var samples = [Float](repeating: 0, count: Int(seconds * rate))
        samples.withUnsafeMutableBufferPointer { buffer in
            // Render in uneven blocks, as the audio thread does.
            var start = 0
            var size = 300
            while start < buffer.count {
                let count = min(size, buffer.count - start)
                track.render(
                    into: UnsafeMutableBufferPointer(rebasing: buffer[start..<start + count]))
                start += count
                size = size == 300 ? 512 : 300
            }
        }
        var found: [Click] = []
        var index = 0
        while index < samples.count {
            if samples[index] != 0, index == 0 || samples[index - 1] == 0 || found.isEmpty {
                let window = samples[index..<min(samples.count, index + 1_000)]
                let crossings = zip(window, window.dropFirst()).filter { ($0 < 0) != ($1 < 0) }
                found.append(
                    Click(
                        frame: index, peak: window.map(abs).max() ?? 0,
                        crossings: crossings.count))
                index += 2_000
            } else {
                index += 1
            }
        }
        return found
    }

    @Test func clicksFallExactlyOnTheBeat() {
        // Arrange
        var settings = MetronomeSettings()
        settings.tempoBPM = 120

        // Act
        let clicks = Self.clicks(settings, seconds: 2.1)

        // Assert: every half second, to the sample
        #expect(clicks.map(\.frame) == [0, 24_000, 48_000, 72_000, 96_000])
    }

    @Test func tenMinutesAtAnUnevenTempoNeverDrift() {
        // Arrange: at 97 BPM a beat is 29,690.72 frames, not a whole number
        var settings = MetronomeSettings()
        settings.tempoBPM = 97

        // Act
        let clicks = Self.clicks(settings, seconds: 600)

        // Assert: click n lands on n beats' worth of frames, rounded up
        let framesPerBeat = Self.rate * 60 / 97
        #expect(clicks.count == 970)
        for (index, click) in clicks.enumerated() {
            #expect(abs(Double(click.frame) - (Double(index) * framesPerBeat).rounded(.up)) <= 1)
        }
    }

    @Test func theFirstBeatIsAccented() {
        // Arrange
        let settings = MetronomeSettings()

        // Act
        let clicks = Self.clicks(settings, seconds: 2.5)

        // Assert
        #expect(clicks.count == 5)
        #expect(clicks[0].peak > clicks[1].peak * 1.2)
        #expect(abs(clicks[4].peak - clicks[0].peak) < 0.01)
    }

    @Test func twoAndFourOnlyLeavesOneAndThreeSilent() {
        // Arrange: no count-in, which would click 1 and 3
        var settings = MetronomeSettings()
        settings.tempoBPM = 120
        settings.apply(.backbeat)
        settings.countInBars = 0

        // Act
        let clicks = Self.clicks(settings, seconds: 2.1)

        // Assert
        #expect(clicks.map(\.frame) == [24_000, 72_000])
    }

    @Test func eighthsAddSofterClicksBetweenBeats() {
        // Arrange
        var settings = MetronomeSettings()
        settings.tempoBPM = 60
        settings.clicksPerBeat = 2

        // Act
        let clicks = Self.clicks(settings, seconds: 1.6)

        // Assert
        #expect(clicks.map(\.frame) == [0, 24_000, 48_000, 72_000])
        #expect(clicks[1].peak < clicks[2].peak)
    }

    @Test func sixEightClicksItsEighthsUnderTwoBigBeats() {
        // Arrange: a dotted quarter a second, so an eighth every third
        var settings = MetronomeSettings()
        settings.tempoBPM = 60
        settings.setMeter(Meter(beats: 6, noteValue: 8))

        // Act
        let clicks = Self.clicks(settings, seconds: 1.9)

        // Assert: 1 accented, 4 a plain beat, the eighths between softer
        #expect(clicks.map(\.frame) == [0, 16_000, 32_000, 48_000, 64_000, 80_000])
        #expect(clicks[0].peak > clicks[3].peak * 1.2)
        #expect(clicks[1].peak < clicks[3].peak && clicks[4].peak < clicks[3].peak)
    }

    @Test func theGapClickLeavesBarsSilent() {
        // Arrange: 2/4 at 240 BPM is a bar every half second; no count-in
        var settings = MetronomeSettings()
        settings.tempoBPM = 240
        settings.setMeter(Meter(beats: 2, noteValue: 4))
        settings.gapBarsOn = 1
        settings.gapBarsOff = 1
        settings.countInBars = 0

        // Act
        let clicks = Self.clicks(settings, seconds: 1.9)

        // Assert: bar 1 plays, bar 2 is silent, bar 3 plays
        #expect(clicks.map(\.frame) == [0, 12_000, 48_000, 60_000])
    }

    @Test func aCountInPlaysEveryBeatThenTheRhythmStarts() {
        // Arrange: 2/4 at 240 BPM, backbeat only, one bar counted in
        var settings = MetronomeSettings()
        settings.tempoBPM = 240
        settings.setMeter(Meter(beats: 2, noteValue: 4))
        settings.apply(.backbeat)
        settings.countInBars = 1

        // Act
        let clicks = Self.clicks(settings, seconds: 0.95)

        // Assert: both beats of the count-in, then only beat 2
        #expect(clicks.map(\.frame) == [0, 12_000, 36_000])
    }

    @Test func theGapClickCountsFromAfterTheCountIn() {
        // Arrange: 2/4 at 240 BPM, one bar on and one off, one bar counted in
        var settings = MetronomeSettings()
        settings.tempoBPM = 240
        settings.setMeter(Meter(beats: 2, noteValue: 4))
        settings.gapBarsOn = 1
        settings.gapBarsOff = 1
        settings.countInBars = 1

        // Act
        let clicks = Self.clicks(settings, seconds: 1.9)

        // Assert: count-in, a bar played, a bar silent, a bar played
        #expect(clicks.map(\.frame) == [0, 12_000, 24_000, 36_000, 72_000, 84_000])
    }

    @Test func aGroupingIsCountedInAsItIsPlayed() throws {
        // Arrange: 7/8 at 240 eighths a minute, as 2+2+3, one bar counted in
        var settings = MetronomeSettings()
        settings.tempoBPM = 240
        settings.setMeter(Meter(beats: 7, noteValue: 8))
        settings.apply(.grouped(try Self.twoTwoThree()))
        settings.countInBars = 1

        // Act
        let clicks = Self.clicks(settings, seconds: 1.7)

        // Assert: the count-in's 1, 3 and 5 accented, as the bar's are
        let louder = clicks.indices.filter { clicks[$0].peak > clicks[1].peak * 1.2 }
        #expect(clicks.count == 7)
        #expect(louder == [0, 2, 4])
    }

    @Test(arguments: [ClickSound.click, .woodblock, .hiHat])
    func aGroupingsFirstBeatIsHigherThanItsOtherAccentsAndAsLoud(sound: ClickSound) throws {
        // Arrange: 7/8 at 240 eighths a minute, as 2+2+3, no count-in
        var settings = MetronomeSettings()
        settings.tempoBPM = 240
        settings.setMeter(Meter(beats: 7, noteValue: 8))
        settings.apply(.grouped(try Self.twoTwoThree()))
        settings.countInBars = 0
        settings.sound = sound

        // Act: beats 1 to 3
        let clicks = Self.clicks(settings, seconds: 0.6)

        // Assert: beat 1 higher than beat 3, the next group's first
        #expect(clicks.count == 3)
        #expect(clicks[0].crossings > clicks[2].crossings)
        #expect(clicks[0].peak >= clicks[2].peak * 0.95)
    }

    @Test func aGroupingsCountInPlaysItsFirstBeatAsTheBarDoes() throws {
        // Arrange: 7/8 at 240 eighths a minute, as 2+2+3, one bar counted in
        var settings = MetronomeSettings()
        settings.tempoBPM = 240
        settings.setMeter(Meter(beats: 7, noteValue: 8))
        settings.apply(.grouped(try Self.twoTwoThree()))
        settings.countInBars = 1

        // Act: the count-in and the first bar
        let clicks = Self.clicks(settings, seconds: 3.4)

        // Assert: the count-in's 1 as high as the bar's, above its 3
        #expect(clicks.count == 14)
        #expect(clicks[0].crossings == clicks[7].crossings)
        #expect(clicks[0].crossings > clicks[2].crossings)
    }

    @Test func aLeadInAloneCountsAGroupingInAsItIsPlayed() throws {
        // Arrange: 7/8 at 240 eighths a minute, as 2+2+3, the click off
        var settings = MetronomeSettings()
        settings.tempoBPM = 240
        settings.setMeter(Meter(beats: 7, noteValue: 8))
        settings.apply(.grouped(try Self.twoTwoThree()))

        // Act
        let clicks = Self.clicks(settings.leadInAlone, seconds: 2.5)

        // Assert: one bar, its 1, 3 and 5 accented, then nothing
        let louder = clicks.indices.filter { clicks[$0].peak > clicks[1].peak * 1.2 }
        #expect(clicks.count == 7)
        #expect(louder == [0, 2, 4])
    }

    @Test func aNewMetronomeCountsInOneBar() {
        // Act
        let settings = MetronomeSettings()

        // Assert
        #expect(settings.countInBars == 1)
    }

    @Test func theCountInDelaysNoClickTheRhythmPlays() {
        // Arrange: eighths at 120 BPM, a click every 12,000 frames, with
        // the count-in a new metronome has
        var settings = MetronomeSettings()
        settings.tempoBPM = 120
        settings.clicksPerBeat = 2

        // Act: the count-in bar and the start of the next
        let clicks = Self.clicks(settings, seconds: 2.3)

        // Assert: every eighth from the first frame, the beats louder
        #expect(clicks.map(\.frame) == (0..<10).map { $0 * 12_000 })
        #expect(clicks[1].peak < clicks[2].peak)
    }

    @Test func theCountInIsAtMostTwoBars() {
        // Arrange
        var settings = MetronomeSettings()

        // Act
        settings.countInBars = 5

        // Assert
        #expect(settings.countInBars == 2)
    }

    @Test func aLeadInAloneCountsInABarThenFallsSilent() {
        // Arrange: 2/4 at 240 BPM in eighths, no count-in chosen
        var settings = MetronomeSettings()
        settings.tempoBPM = 240
        settings.setMeter(Meter(beats: 2, noteValue: 4))
        settings.clicksPerBeat = 2

        // Act
        let clicks = Self.clicks(settings.leadInAlone, seconds: 1.4)

        // Assert: the bar's clicks, every eighth as the rhythm sets, the
        // first accented, then nothing
        #expect(clicks.map(\.frame) == [0, 6_000, 12_000, 18_000])
        #expect(clicks[0].peak > clicks[2].peak)
    }

    @Test func aLeadInIntoTheClickCountsInThenPlaysItsRhythm() {
        // Arrange: 2/4 at 240 BPM, backbeat only, no count-in chosen
        var settings = MetronomeSettings()
        settings.tempoBPM = 240
        settings.setMeter(Meter(beats: 2, noteValue: 4))
        settings.apply(.backbeat)

        // Act
        let clicks = Self.clicks(settings.leadingIn, seconds: 0.95)

        // Assert: both beats counted in, then only beat 2
        #expect(clicks.map(\.frame) == [0, 12_000, 36_000])
    }

    @Test(arguments: [(1_000.0, 480.0), (2, 10), (23, 23), (260, 260)])
    func tempoKeepsItsTrueBPMWithinWhatTheClickPlays(set: Double, kept: Double) {
        // Arrange
        var settings = MetronomeSettings()

        // Act
        settings.tempoBPM = set

        // Assert
        #expect(settings.tempoBPM == kept)
    }

    /// A song of 92 BPM at a quarter of its speed: a click a beat would
    /// come every 2.6 seconds, too far apart to keep time by.
    @Test func belowTheSlowestTempoItClicksTwiceABeat() {
        // Arrange: no count-in, the beat at 23 BPM
        var settings = MetronomeSettings()
        settings.tempoBPM = 23
        settings.countInBars = 0

        // Act
        let clicks = Self.clicks(settings, seconds: 5)

        // Assert: an eighth's click between beats, softer, and true to 23
        let eighth = Self.rate * 60 / 23 / 2
        #expect(settings.spacing == .twiceABeat)
        #expect(clicks.count == 4)
        for (index, click) in clicks.enumerated() {
            #expect(abs(Double(click.frame) - (Double(index) * eighth).rounded(.up)) <= 1)
        }
        #expect(clicks[1].peak < clicks[2].peak)
    }

    @Test func aBeatAlreadyDividedBelowTheSlowestTempoPlaysAsSet() {
        // Arrange: triplets at 23
        var settings = MetronomeSettings()
        settings.tempoBPM = 23
        settings.clicksPerBeat = 3

        // Act & Assert
        #expect(settings.spacing == .asSet)
    }

    /// Twice the speed of a fast song: too close to hear one click from the
    /// next.
    @Test func aboveTheFastestTempoItClicksEveryOtherBeat() {
        // Arrange: no count-in, 300 BPM, eighths asked for
        var settings = MetronomeSettings()
        settings.tempoBPM = 300
        settings.clicksPerBeat = 2
        settings.countInBars = 0

        // Act
        let clicks = Self.clicks(settings, seconds: 1.3)

        // Assert: beats 1 and 3, each 0.4 s apart, 1 accented
        #expect(settings.spacing == .everyOtherBeat)
        #expect(clicks.map(\.frame) == [0, 19_200, 38_400, 57_600])
        #expect(clicks[0].peak > clicks[1].peak * 1.2)
        #expect(abs(clicks[2].peak - clicks[0].peak) < 0.01)
    }
}

struct TapTempoTests {
    @Test func tapsHalfASecondApartAre120BPM() {
        // Arrange
        var tapper = TapTempo()

        // Act
        let tempos = [0.0, 0.5, 1.0, 1.5].map { tapper.tap(at: $0) }

        // Assert
        #expect(tempos == [nil, 120, 120, 120])
    }

    @Test func theTempoIsLeftUnroundedForItsUserToRound() throws {
        // Arrange: a song at 94 BPM tapped along at 75%, so 70.5 BPM
        var tapper = TapTempo()
        let beat = 60 / 70.5

        // Act
        let tempos = (0..<4).map { tapper.tap(at: Double($0) * beat) }

        // Assert
        let last = try #require(tempos.last)
        let tempo = try #require(last)
        #expect(abs(tempo - 70.5) < 0.01)
    }

    @Test func moreTapsSteadyTheTempo() throws {
        // Arrange: sixteen taps on 120 BPM, each 20 ms early or late in turn
        var tapper = TapTempo(window: .steadying)
        let taps = (0..<16).map { Double($0) * 0.5 + ($0.isMultiple(of: 2) ? 0.02 : -0.02) }

        // Act
        let tempos = taps.map { tapper.tap(at: $0) }

        // Assert: the last few taps alone would say about 122
        let last = try #require(tempos.last)
        let tempo = try #require(last)
        #expect(abs(tempo - 120) < 0.25)
    }

    @Test func aStrayTapBetweenBeatsIsIgnored() {
        // Arrange: taps half a second apart, one early tap among them
        var tapper = TapTempo(window: .steadying)

        // Act
        let tempos = [0.0, 0.5, 1.0, 1.2, 1.5, 2.0, 2.5].map { tapper.tap(at: $0) }

        // Assert
        #expect(tempos.last == 120)
    }

    @Test func aMissedBeatIsIgnored() {
        // Arrange: taps half a second apart, one beat not tapped
        var tapper = TapTempo(window: .steadying)

        // Act
        let tempos = [0.0, 0.5, 1.0, 2.0, 2.5].map { tapper.tap(at: $0) }

        // Assert
        #expect(tempos.last == 120)
    }

    @Test func tooFewTapsGiveNoTempo() {
        // Arrange: a song's tempo asks for four taps
        var tapper = TapTempo(minimumTaps: 4)

        // Act
        let tempos = [0.0, 0.5, 1.0, 1.5].map { tapper.tap(at: $0) }

        // Assert
        #expect(tempos == [nil, nil, nil, 120])
    }

    @Test func aStrayTapAtTheFewestTapsGivesNoTempoUntilEnoughGapsAgree() {
        // Arrange: a song's tempo asks for four taps; the third is early
        var tapper = TapTempo(minimumTaps: 4, window: .steadying)

        // Act
        let tempos = [0.0, 0.5, 0.7, 1.0, 1.5, 2.0].map { tapper.tap(at: $0) }

        // Assert: three gaps of half a second agree once the sixth tap is in
        #expect(tempos == [nil, nil, nil, nil, nil, 120])
    }

    @Test func theTapsSinceTheLastPauseAreCounted() {
        // Arrange: three taps, a pause, then two more
        var tapper = TapTempo(minimumTaps: 4)

        // Act
        let counts = [0.0, 0.5, 1.0, 5.0, 5.5].map { time in
            _ = tapper.tap(at: time)
            return tapper.tapCount
        }

        // Assert
        #expect(counts == [1, 2, 3, 1, 2])
    }

    @Test func theMetronomesTapFollowsANewTempoWithinAFewTaps() throws {
        // Arrange: eight taps at 120 BPM, then four at 150, no pause
        var tapper = TapTempo()
        let taps = (0..<8).map { Double($0) * 0.5 } + (1...4).map { 3.5 + Double($0) * 0.4 }

        // Act
        let tempos = taps.map { tapper.tap(at: $0) }

        // Assert: the last five taps, all at 150
        let last = try #require(tempos.last)
        let tempo = try #require(last)
        #expect(abs(tempo - 150) < 0.01)
    }

    @Test func aLongPauseStartsOver() {
        // Arrange
        var tapper = TapTempo()
        _ = tapper.tap(at: 0)
        _ = tapper.tap(at: 1)

        // Act
        let afterPause = tapper.tap(at: 10)

        // Assert
        #expect(afterPause == nil)
    }
}

struct SpokenCountTests {
    private static let rate = 48_000.0

    /// Nine distinct "words": constant levels 0.1 to 0.9, 100 frames each.
    private static func words() throws -> SpokenWords {
        try #require(SpokenWords((1...9).map { [Float](repeating: Float($0) / 10, count: 100) }))
    }

    private static func render(_ track: inout ClickTrack, seconds: Double) -> [Float] {
        var samples = [Float](repeating: 0, count: Int(seconds * rate))
        samples.withUnsafeMutableBufferPointer { track.render(into: $0) }
        return samples
    }

    @Test func eachBeatSaysItsNumber() throws {
        // Arrange: 4/4 at 240 BPM, a beat every 12,000 frames, full volume
        var settings = MetronomeSettings()
        settings.tempoBPM = 240
        settings.sound = .spoken
        settings.volume = 1
        var track = ClickTrack(
            settings: settings, sounds: ClickSounds(sampleRate: Self.rate), sampleRate: Self.rate,
            spoken: try Self.words())

        // Act
        let samples = Self.render(&track, seconds: 1)

        // Assert: "one" (accented, full) then "two", "three", "four" at 0.8
        #expect(abs(samples[0] - 0.1) < 1e-6)
        #expect(abs(samples[12_000] - 0.2 * 0.8) < 1e-6)
        #expect(abs(samples[24_000] - 0.3 * 0.8) < 1e-6)
        #expect(abs(samples[36_000] - 0.4 * 0.8) < 1e-6)
        #expect(samples[200] == 0)
    }

    @Test func theBarsFirstBeatInAGroupingIsSaidAsLoudAsAnAccent() throws {
        // Arrange: 7/8 at 240 eighths a minute, as 2+2+3, no count-in, full
        // volume
        var settings = MetronomeSettings()
        settings.tempoBPM = 240
        settings.setMeter(Meter(beats: 7, noteValue: 8))
        settings.apply(
            .grouped(try #require(Meter(beats: 7, noteValue: 8).groupings.first)))
        settings.countInBars = 0
        settings.sound = .spoken
        settings.volume = 1
        var track = ClickTrack(
            settings: settings, sounds: ClickSounds(sampleRate: Self.rate), sampleRate: Self.rate,
            spoken: try Self.words())

        // Act
        let samples = Self.render(&track, seconds: 0.6)

        // Assert: "one" and "three" at full, "two" at 0.8
        #expect(abs(samples[0] - 0.1) < 1e-6)
        #expect(abs(samples[12_000] - 0.2 * 0.8) < 1e-6)
        #expect(abs(samples[24_000] - 0.3) < 1e-6)
    }

    @Test func subdivisionsSayAnd() throws {
        // Arrange: eighths at 120 BPM: a beat every 24,000 frames, "and" between
        var settings = MetronomeSettings()
        settings.tempoBPM = 120
        settings.clicksPerBeat = 2
        settings.sound = .spoken
        settings.volume = 1
        var track = ClickTrack(
            settings: settings, sounds: ClickSounds(sampleRate: Self.rate), sampleRate: Self.rate,
            spoken: try Self.words())

        // Act
        let samples = Self.render(&track, seconds: 0.6)

        // Assert
        #expect(abs(samples[12_000] - 0.9 * 0.5) < 1e-6)
    }

    @Test func withoutItsWordsTheSpokenCountClicks() {
        // Arrange
        var settings = MetronomeSettings()
        settings.sound = .spoken
        var track = ClickTrack(
            settings: settings, sounds: ClickSounds(sampleRate: Self.rate), sampleRate: Self.rate)

        // Act
        let samples = Self.render(&track, seconds: 0.1)

        // Assert: the click's cosine starts at full level
        #expect(samples[0] > 0.5)
        #expect(!track.hasSpokenWords)
    }

    @Test func wordsAreTrimmedToStartOnTheBeat() {
        // Act
        let trimmed = SpokenWords.trimmed([0, 0.001, 0.5, 0.2, 0.01, 0])

        // Assert
        #expect(trimmed == [0.5, 0.2])
    }

    @Test func nineWordsAreNeeded() {
        // Act & Assert
        #expect(SpokenWords([[0.5]]) == nil)
        #expect(SpokenWords(Array(repeating: [], count: 9)) == nil)
    }
}
