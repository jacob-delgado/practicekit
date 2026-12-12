import Audio
import AudioEngine
import Foundation
import Library
import Testing

struct SongClickTests {
    private static let rate = 44_100.0
    private static let block = 512

    /// A renderer over `seconds` of silent stems, with beats at `beats` (frames).
    private static func renderer(seconds: Double, beats: [Int]) throws -> PracticeRenderer {
        let silence = [Float](repeating: 0, count: Int(seconds * rate))
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [silence, silence], sampleRate: rate)
        }
        let renderer = try PracticeRenderer(stems: stems)
        renderer.use(BeatList(frames: beats))
        return renderer
    }

    /// The left channel of `blocks` blocks.
    private static func render(
        _ renderer: PracticeRenderer, _ control: PlaybackControl, blocks: Int
    ) -> [Float] {
        var left = [Float](repeating: 0, count: block)
        var right = [Float](repeating: 0, count: block)
        var output: [Float] = []
        for _ in 0..<blocks {
            left.withUnsafeMutableBufferPointer { leftOut in
                right.withUnsafeMutableBufferPointer { rightOut in
                    renderer.render(
                        control, into: StereoDestination(left: leftOut, right: rightOut))
                }
            }
            output += left
        }
        return output
    }

    /// The output frames where a click starts, over `blocks` blocks.
    private static func onsets(
        _ renderer: PracticeRenderer, _ control: PlaybackControl, blocks: Int
    ) -> [Int] {
        onsets(in: render(renderer, control, blocks: blocks))
    }

    private static func onsets(in output: [Float]) -> [Int] {
        output.indices.filter { output[$0] != 0 && ($0 == 0 || output[$0 - 1] == 0) }
            .reduce(into: [Int]()) { found, frame in
                if let last = found.last, frame - last < 2_000 { return }
                found.append(frame)
            }
    }

    /// Whether each click over `blocks` blocks is accented: louder than
    /// the rest.
    private static func accents(
        _ renderer: PracticeRenderer, _ control: PlaybackControl, blocks: Int
    ) -> [Bool] {
        let output = render(renderer, control, blocks: blocks)
        let peaks = onsets(in: output).map { start in
            output[start..<min(start + 1_000, output.count)].map(abs).max() ?? 0
        }
        let loudest = peaks.max() ?? 0
        return peaks.map { $0 > loudest * 0.85 }
    }

    private static func control(speed: Double) -> PlaybackControl {
        var control = PlaybackControl()
        control.isPlaying = true
        control.speed = speed
        control.clickVolume = 1
        return control
    }

    @Test func clicksAreExactlyAsFarApartAsTheBeats() throws {
        // Arrange: beats one second apart
        let renderer = try Self.renderer(seconds: 4, beats: [22_050, 66_150, 110_250])

        // Act
        let onsets = Self.onsets(renderer, Self.control(speed: 1), blocks: 300)

        // Assert: sample-accurate spacing; never before its beat
        #expect(onsets.count == 3)
        #expect(zip(onsets.dropFirst(), onsets).allSatisfy { $0 - $1 == 44_100 })
        #expect((onsets.first ?? 0) >= 22_050)
    }

    @Test func atHalfSpeedTheClicksSpreadWithTheSong() throws {
        // Arrange
        let renderer = try Self.renderer(seconds: 4, beats: [22_050, 66_150])

        // Act: to before the next beat, at the gap kept past them
        let onsets = Self.onsets(renderer, Self.control(speed: 0.5), blocks: 400)

        // Assert: a second of song is two seconds of output, give or take a frame
        #expect(onsets.count == 2)
        #expect(abs((onsets.last ?? 0) - (onsets.first ?? 0) - 88_200) <= 1)
    }

    @Test func beatsFoundAtTwiceTheTempoClickEveryOtherOne() throws {
        // Arrange: beats half a second apart, the song at half their tempo
        let renderer = try Self.renderer(
            seconds: 4, beats: [22_050, 44_100, 66_150, 88_200, 110_250])
        var control = Self.control(speed: 1)
        control.clickGrid = .thinned(every: 2)

        // Act
        let onsets = Self.onsets(renderer, control, blocks: 300)

        // Assert: the first, third and fifth beat, a second apart
        #expect(onsets.count == 3)
        #expect(zip(onsets.dropFirst(), onsets).allSatisfy { $0 - $1 == 44_100 })
    }

    @Test func aThinnedClickPlaysTheBeatsFromWhereItStarts() throws {
        // Arrange: five beats found half a second apart, clicked every
        // other one from the first, and from the second
        let beats = [22_050, 44_100, 66_150, 88_200, 110_250]
        var fromFirst = Self.control(speed: 1)
        fromFirst.clickGrid = .thinned(every: 2)
        var fromSecond = fromFirst
        fromSecond.clickGrid = .thinned(every: 2, from: 1)

        // Act
        let first = Self.onsets(try Self.renderer(seconds: 4, beats: beats), fromFirst, blocks: 300)
        let second = Self.onsets(
            try Self.renderer(seconds: 4, beats: beats), fromSecond, blocks: 300)

        // Assert: the second and fourth beats, and the one after the last
        // at their gap, each a beat after the first, third and fifth
        #expect(first.count == 3)
        #expect(second == first.map { $0 + 22_050 })
    }

    @Test func beatsFoundAtHalfTheTempoClickBetweenToo() throws {
        // Arrange: beats a second apart, the song at twice their tempo
        let renderer = try Self.renderer(seconds: 4, beats: [22_050, 66_150, 110_250])
        var control = Self.control(speed: 1)
        control.clickGrid = .split(into: 2)

        // Act: to before halfway past the last
        let onsets = Self.onsets(renderer, control, blocks: 250)

        // Assert: each beat and halfway to the next
        #expect(onsets.count == 5)
        #expect(zip(onsets.dropFirst(), onsets).allSatisfy { abs($0 - $1 - 22_050) <= 1 })
    }

    @Test(arguments: [
        (grid: ClickGrid.split(into: 2), beatsPerBar: 4, accents: [true, false, false, false]),
        (grid: .thinned(every: 2), beatsPerBar: 3, accents: [true, false, false]),
    ])
    func theBarsAccentCountsTheClicks(
        grid: ClickGrid, beatsPerBar: Int, accents: [Bool]
    ) throws {
        // Arrange: five beats found, half a second apart
        let renderer = try Self.renderer(
            seconds: 4, beats: [22_050, 44_100, 66_150, 88_200, 110_250])
        var control = Self.control(speed: 1)
        control.clickGrid = grid
        control.beatsPerBar = beatsPerBar

        // Act: to a beat's gap past the last
        let heard = Self.accents(renderer, control, blocks: 250)

        // Assert: a bar's first click accented, from the first played
        let bars = (heard.count + beatsPerBar - 1) / beatsPerBar
        #expect(heard == Array(Array(repeating: accents, count: bars).joined().prefix(heard.count)))
        #expect(heard.count == (grid == .thinned(every: 2) ? 3 : 10))
    }

    @Test(arguments: [
        (beatsPerBar: 4, offset: 1, accents: [false, true, false, false, false]),
        (beatsPerBar: 4, offset: 5, accents: [false, true, false, false, false]),
        (beatsPerBar: 3, offset: 2, accents: [false, false, true, false, false]),
        (beatsPerBar: 2, offset: 1, accents: [false, true, false, true, false]),
    ])
    func aMovedAccentFallsThatManyClicksLater(
        beatsPerBar: Int, offset: Int, accents: [Bool]
    ) throws {
        // Arrange: five beats found, half a second apart, each clicked
        let renderer = try Self.renderer(
            seconds: 4, beats: [22_050, 44_100, 66_150, 88_200, 110_250])
        var control = Self.control(speed: 1)
        control.beatsPerBar = beatsPerBar
        control.accentOffset = offset

        // Act: to before the beat after the last, at their gap
        let heard = Self.accents(renderer, control, blocks: 250)

        // Assert: counted around the bar, an offset past it wrapping
        #expect(heard == accents)
    }

    @Test func aClickAtNoVolumeIsSilent() throws {
        // Arrange
        let renderer = try Self.renderer(seconds: 2, beats: [4_410, 48_510])
        var control = Self.control(speed: 1)
        control.clickVolume = 0

        // Act & Assert
        #expect(Self.onsets(renderer, control, blocks: 150).isEmpty)
    }
}

struct ClickGridTests {
    @Test(arguments: [
        (fullSpeed: 92, found: 184.0, grid: ClickGrid.thinned(every: 2)),
        (fullSpeed: 92, found: 276, grid: .thinned(every: 3)),
        (fullSpeed: 92, found: 47, grid: .split(into: 2)),
        (fullSpeed: 92, found: 30.5, grid: .split(into: 3)),
        (fullSpeed: 92, found: 91.6, grid: .asFound),
        (fullSpeed: 92, found: 120, grid: .asFound),
        (fullSpeed: 92, found: 170, grid: .asFound),
    ])
    func theClickPlaysTheBeatsFoundAtTheSongsTempo(
        fullSpeed: Int, found: Double, grid: ClickGrid
    ) {
        // Act
        let derived = ClickGrid(fullSpeedBPM: fullSpeed, foundBPM: found)

        // Assert
        #expect(derived == grid)
    }

    @Test(arguments: [
        (typed: 91, estimated: 92, found: 89.4, settles: 89 as Int?),
        (typed: 90, estimated: 92, found: 91.6, settles: 92),
        (typed: 88, estimated: 92, found: 184, settles: 92),
        (typed: 118, estimated: 120, found: 80, settles: nil),
        (typed: 102, estimated: 100, found: 110, settles: nil),
        (typed: 96, estimated: 90, found: 50, settles: nil),
    ])
    func theBeatsFoundSettleATypedTempoOnlyWhenTheClickPlaysBothAlikeNearTheEstimate(
        typed: Int, estimated: Int, found: Double, settles: Int?
    ) {
        // Act
        let settled = ClickGrid.tempoSettling(
            typed, near: estimated, onBeatsAt: found, within: 0.08)

        // Assert
        #expect(settled == settles)
    }

    @Test(arguments: [
        (tempo: 92, found: 91.6, plays: true),
        (tempo: 91, found: 91.6, plays: true),
        (tempo: 46, found: 92, plays: true),
        (tempo: 93, found: 92, plays: true),
        (tempo: 93, found: 91.6, plays: false),
        (tempo: 90, found: 92, plays: false),
        (tempo: 88, found: 92, plays: false),
        (tempo: 104, found: 92, plays: false),
        (tempo: 138, found: 92, plays: false),
    ])
    func theClickPlaysATempoOnlyWithinABPMOfTheBeatsOrAShareOfThem(
        tempo: Int, found: Double, plays: Bool
    ) {
        // Act
        let canPlay = ClickGrid.canPlay(tempo, onBeatsAt: found)

        // Assert
        #expect(canPlay == plays)
    }

    @Test(arguments: [
        (grid: ClickGrid.split(into: 3), chosen: 4, fits: 3),
        (grid: ClickGrid.split(into: 3), chosen: 2, fits: 3),
        (grid: ClickGrid.split(into: 3), chosen: 3, fits: 3),
        (grid: ClickGrid.split(into: 3), chosen: 6, fits: 6),
        (grid: ClickGrid.asFound, chosen: 4, fits: 4),
        (grid: ClickGrid.thinned(every: 3), chosen: 2, fits: 2),
        (grid: ClickGrid.split(into: 2), chosen: 4, fits: 4),
    ])
    func aClickSplitInThreeHasThreeOrSixToABar(grid: ClickGrid, chosen: Int, fits: Int) {
        // Act
        let beats = grid.beatsInABar(fitting: chosen)

        // Assert
        #expect(beats == fits)
    }

    @Test(arguments: [
        (
            grid: ClickGrid.thinned(every: 2, from: 1), bar: ClickBar(beats: 2),
            beats: [0, 0.5, 1, 1.5, 2, 2.5],
            times: [0.5, 1.5, 2.5], barStarts: [true, false, true]
        ),
        (
            grid: ClickGrid.split(into: 2), bar: ClickBar(beats: 4), beats: [0, 0.5, 1, 1.5, 2],
            times: [0, 0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2],
            barStarts: [true, false, false, false, true, false, false, false, true]
        ),
        (
            grid: ClickGrid.asFound, bar: ClickBar(beats: 3), beats: [0, 0.5, 1, 1.5, 2],
            times: [0, 0.5, 1, 1.5, 2], barStarts: [true, false, false, true, false]
        ),
        (
            grid: ClickGrid.asFound, bar: ClickBar(beats: 4, accentOffset: 1),
            beats: [0, 0.5, 1, 1.5, 2, 2.5],
            times: [0, 0.5, 1, 1.5, 2, 2.5], barStarts: [false, true, false, false, false, true]
        ),
    ])
    func theClicksAreWhereTheyPlayAndSayWhichStartABar(
        grid: ClickGrid, bar: ClickBar, beats: [Double], times: [Double], barStarts: [Bool]
    ) {
        // Act
        let clicks = grid.clicks(onBeatsAt: beats)

        // Assert
        #expect(clicks.map(\.seconds) == times)
        #expect(clicks.map { $0.startsABar(of: bar) } == barStarts)
    }

    @Test func withNoTempoOrNoBeatsTheClickPlaysTheBeatsFound() {
        // Act
        let grids = [
            ClickGrid(fullSpeedBPM: nil, foundBPM: 184),
            ClickGrid(fullSpeedBPM: 92, foundBPM: nil),
        ]

        // Assert
        #expect(grids == [.asFound, .asFound])
    }

    @Test(arguments: [
        (strengths: [0.2, 1.0, 0.3, 0.9, 0.1], every: 2, from: 1),
        (strengths: [1, 2, 5, 1, 2, 5, 1], every: 3, from: 2),
        (strengths: [4, 1, 1, 4, 1, 1], every: 3, from: 0),
        (strengths: [2, 2, 2, 2], every: 2, from: 0),
        (strengths: [], every: 2, from: 0),
    ])
    func aThinnedClickStartsOnTheStrongestBeats(strengths: [Double], every: Int, from: Int) {
        // Act
        let grid = ClickGrid.thinned(every: every).startingOnStrongest(of: strengths)

        // Assert: from the first of the strongest, the earliest on a tie
        #expect(grid == .thinned(every: every, from: from))
    }

    @Test func theStrongestBeatsAreTheStrongestOnAverage() {
        // Arrange: three soft beats on the first and two loud on the
        // second, the first stronger in total
        let strengths = [0.5, 0.7, 0.5, 0.7, 0.5]

        // Act
        let grid = ClickGrid.thinned(every: 2).startingOnStrongest(of: strengths)

        // Assert
        #expect(grid == .thinned(every: 2, from: 1))
    }

    @Test(arguments: [ClickGrid.asFound, .split(into: 2), .split(into: 3)])
    func aClickOnEveryBeatFoundStartsOnTheFirst(grid: ClickGrid) {
        // Act
        let started = grid.startingOnStrongest(of: [0.1, 3, 0.1, 3])

        // Assert
        #expect(started == grid)
    }

    @Test(arguments: [
        (grid: ClickGrid.asFound, tempo: 184.0), (grid: .thinned(every: 2), tempo: 92),
        (grid: .thinned(every: 3), tempo: 61.33), (grid: .split(into: 3), tempo: 552),
    ])
    func theClicksTempoIsTheFoundBeatsAsPlayed(grid: ClickGrid, tempo: Double) {
        // Act
        let played = grid.tempoBPM(ofFound: 184)

        // Assert
        #expect(abs(played - tempo) < 0.01)
    }
}
