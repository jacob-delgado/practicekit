import AudioEngine
import PracticeVocabulary
import Testing

/// Suggested sections start on the bars the click counts: the one the
/// person hears, not the beat the band strikes hardest.
struct SectionsOnTheClicksBarsTests {
    /// A 64-second song's sections as found, on whole seconds.
    private static func foundOnSeconds() -> SongSections {
        SongSections([
            SongSection(name: "Verse", start: 0, end: 15, isConfirmed: false),
            SongSection(name: "Chorus", start: 15, end: 31, isConfirmed: false),
            SongSection(name: "Verse", start: 31, end: 47, isConfirmed: false),
            SongSection(name: "Chorus", start: 47, end: 64, isConfirmed: false),
        ])
    }

    /// Beats every half second (120 BPM) from 0.3 to the song's end.
    private static let beats = (0..<127).map { 0.3 + Double($0) * 0.5 }

    /// Whether `times` are `expected`, to a millionth of a second.
    private static func near(_ times: [Double], _ expected: [Double]) -> Bool {
        times.count == expected.count && zip(times, expected).allSatisfy { abs($0 - $1) < 1e-6 }
    }

    @Test func inABackbeatTheEdgesGoToTheClicksOneNotTheLouderSnare() {
        // Arrange: beats found twice as fast as the song's, the first an
        // "and"; the song's beats struck harder, the snare on two and four
        // hardest; the click on every other beat found, from the run
        // struck hardest, in bars of 4
        let strengths = Self.beats.indices.map { index in
            guard !index.isMultiple(of: 2) else { return 0.2 }
            return (index / 2).isMultiple(of: 2) ? 0.6 : 1
        }
        let grid = ClickGrid.thinned(every: 2).startingOnStrongest(of: strengths)
        let barStarts = grid.barStarts(onBeatsAt: Self.beats, of: ClickBar())
        var sections = Self.foundOnSeconds()

        // Act: found up to half a second late
        sections.snapSuggestions(to: barStarts, songSeconds: 64, edgesLateBy: 0.5)

        // Assert: on the click's ones, every four seconds from 0.8, never
        // the snare's 2.8
        #expect(Self.near(sections.all.map(\.start), [0, 12.8, 28.8, 44.8]))
    }

    @Test func aClickSplitInThreeSnapsToItsOwnBars() {
        // Arrange: a waltz found once a bar, a beat a second, clicked in
        // threes, in bars of 6: a bar every two seconds
        let barStarts = ClickGrid.split(into: 3)
            .barStarts(onBeatsAt: Self.beatEachSecond, of: ClickBar(beats: 6))
        var sections = Self.foundOnSeconds()

        // Act
        sections.snapSuggestions(to: barStarts, songSeconds: 64, edgesLateBy: 0.5)

        // Assert
        #expect(Self.near(sections.all.map(\.start), [0, 14, 30, 46]))
    }

    @Test func aClickOnEveryOtherBeatSnapsToItsOwnBars() {
        // Arrange: half time, a click on every other beat from the
        // second, in bars of 4: a bar every four seconds from 0.8
        let grid = ClickGrid.thinned(every: 2, from: 1)
        let barStarts = grid.barStarts(onBeatsAt: Self.beats, of: ClickBar())
        var sections = Self.foundOnSeconds()

        // Act
        sections.snapSuggestions(to: barStarts, songSeconds: 64, edgesLateBy: 0.5)

        // Assert
        #expect(Self.near(barStarts.prefix(3).map { $0 }, [0.8, 4.8, 8.8]))
        #expect(Self.near(sections.all.map(\.start), [0, 12.8, 28.8, 44.8]))
    }

    /// A beat a second from the song's start, 64 of them.
    private static let beatEachSecond = (0..<64).map(Double.init)

    /// Where `bar`'s bars start, on a beat a second.
    private static func barStarts(of bar: ClickBar) -> [Double] {
        ClickGrid.asFound.barStarts(onBeatsAt: beatEachSecond, of: bar)
    }

    /// The sections as found, kept so, and a bend the person saved inside
    /// the second verse.
    private static func keptAsFound() -> SongSections {
        var sections = foundOnSeconds()
        sections.save(SongSection(name: "Bend", start: 37.5, end: 39), leeway: 4)
        return sections
    }

    /// `kept`, shown on `bar`'s bars.
    private static func shown(_ kept: SongSections, onBarsOf bar: ClickBar) -> ShownSections {
        var shown = ShownSections(kept)
        shown.show(onBars: barStarts(of: bar), songSeconds: 64, edgesLateBy: 0.5)
        return shown
    }

    /// A bar changed, then changed back, as a person may.
    enum RoundTrip: CaseIterable, Sendable {
        /// Move Accent pressed round a bar of 4.
        case accentRoundABarOfFour
        /// Beats in a Bar from 4 to 6, and back.
        case fourBeatsToSixAndBack
        /// Beats in a Bar from 3 to 4, and back.
        case threeBeatsToFourAndBack

        /// The bars it goes through, the first as the sections were kept.
        var bars: [ClickBar] {
            switch self {
            case .accentRoundABarOfFour:
                var bar = ClickBar(beats: 4)
                return [bar]
                    + (1...4).map { _ in
                        bar.moveAccent()
                        return bar
                    }
            case .fourBeatsToSixAndBack: return Self.choosing([4, 6, 4])
            case .threeBeatsToFourAndBack: return Self.choosing([3, 4, 3])
            }
        }

        /// A bar of the first of `beats`, then with each other chosen.
        private static func choosing(_ beats: [Int]) -> [ClickBar] {
            var bar = ClickBar(beats: beats[0])
            return beats.map { chosen in
                bar.choose(beats: chosen)
                return bar
            }
        }
    }

    @Test(arguments: RoundTrip.allCases)
    func aBarChangedAndChangedBackShowsEverySectionWhereItWas(trip: RoundTrip) {
        // Arrange
        let first = trip.bars[0]
        let kept = Self.keptAsFound()
        var sections = Self.shown(kept, onBarsOf: first)
        let before = sections.shown

        // Act
        for bar in trip.bars.dropFirst() {
            sections.show(onBars: Self.barStarts(of: bar), songSeconds: 64, edgesLateBy: 0.5)
        }

        // Assert: shown where they were, and nothing to keep
        #expect(sections.shown == before)
        #expect(sections.kept == kept)
    }

    @Test func movingTheAccentToTheSongsOneShowsEachSuggestionOnIt() {
        // Arrange: the beats found from beat 2 of a bar, so the ones fall
        // on beats 3, 7, 11 and on, and the sections shown on the click's
        // first bars, a beat after each one
        var bar = ClickBar(beats: 4)
        var sections = Self.shown(Self.keptAsFound(), onBarsOf: bar)
        let before = sections.shown

        // Act: Move Accent three times, onto the song's one
        for _ in 1...3 {
            bar.moveAccent()
            sections.show(onBars: Self.barStarts(of: bar), songSeconds: 64, edgesLateBy: 0.5)
        }

        // Assert: each suggestion's inner edges a beat earlier, on its one,
        // the song's ends and the bend where they were
        #expect(sections.shown.all.map(\.start) == [0, 15, 31, 37.5, 47])
        #expect(sections.shown.all.map(\.end) == [15, 31, 47, 39, 64])

        // Act: a fourth time, round to where it began
        bar.moveAccent()
        sections.show(onBars: Self.barStarts(of: bar), songSeconds: 64, edgesLateBy: 0.5)

        // Assert: where they began
        #expect(sections.shown == before)
    }

    @Test func aChangeMadeWithTheAccentMovedKeepsOnlyWhatItChanged() throws {
        // Arrange: the accent two beats on, every inner edge shown on the
        // one nearest where it was heard: 14, 30 and 46
        var bar = ClickBar(beats: 4)
        var sections = Self.shown(Self.keptAsFound(), onBarsOf: bar)
        bar.moveAccent()
        bar.moveAccent()
        sections.show(onBars: Self.barStarts(of: bar), songSeconds: 64, edgesLateBy: 0.5)
        let chorus = try #require(sections.shown.all.first { $0.name == "Chorus" })

        // Act: the first chorus said to look right where it shows, and a
        // riff saved; then the accent back
        sections.change {
            var confirmed = chorus
            confirmed.isConfirmed = true
            $0.update(confirmed)
            $0.save(SongSection(name: "Riff", start: 52.5, end: 54), leeway: 4)
        }
        bar.moveAccent()
        bar.moveAccent()
        sections.show(onBars: Self.barStarts(of: bar), songSeconds: 64, edgesLateBy: 0.5)

        // Assert: the chorus, the riff and the bend where the person put
        // them, the verses meeting the chorus, and the rest back where
        // they were: Verse, Chorus, Verse, Bend, Chorus, Riff
        #expect(chorus.range == 14...30)
        #expect(
            sections.shown.all.map(\.range)
                == [0...14, 14...30, 30...48, 37.5...39, 48...64, 52.5...54])
    }

    @Test func anEditMadeWithTheAccentMovedPinsNoEdgeItLeft() throws {
        // Arrange: a riff the person saved from beat 2 of the first verse's
        // last bar; the accent moved once, so the chorus shows from the
        // riff's start
        var bar = ClickBar(beats: 4)
        var kept = Self.keptAsFound()
        kept.save(SongSection(name: "Riff", start: 13, end: 14.5), leeway: 4)
        var sections = Self.shown(kept, onBarsOf: bar)
        let before = sections.shown.all.map(\.range)
        bar.moveAccent()
        sections.show(onBars: Self.barStarts(of: bar), songSeconds: 64, edgesLateBy: 0.5)
        try #require(sections.shown.all.contains { $0.name == "Chorus" && $0.start == 13 })
        let bend = try #require(sections.shown.all.first { $0.name == "Bend" })

        // Act: the bend renamed, then the accent round to where it was
        sections.change {
            var renamed = bend
            renamed.name = "Big bend"
            $0.update(renamed)
        }
        for _ in 1...3 {
            bar.moveAccent()
            sections.show(onBars: Self.barStarts(of: bar), songSeconds: 64, edgesLateBy: 0.5)
        }

        // Assert: every section where it was, the chorus from its one
        #expect(sections.shown.all.map(\.range) == before)
    }

    @Test func aSuggestionShowsOnTheOneNearestWhereItWasHeardFrom() {
        // Arrange: a chorus heard from 0:16, up to half a second after it
        // began, and the accent two beats on: ones at 0:14 and 0:18
        var bar = ClickBar(beats: 4)
        bar.moveAccent()
        bar.moveAccent()
        var sections = ShownSections(
            SongSections([
                SongSection(name: "Verse", start: 0, end: 16, isConfirmed: false),
                SongSection(name: "Chorus", start: 16, end: 64, isConfirmed: false),
            ]))

        // Act
        sections.show(onBars: Self.barStarts(of: bar), songSeconds: 64, edgesLateBy: 0.5)

        // Assert: from 0:14, where it began, not the bar after
        #expect(sections.shown.all.map(\.start) == [0, 14])
    }
}
