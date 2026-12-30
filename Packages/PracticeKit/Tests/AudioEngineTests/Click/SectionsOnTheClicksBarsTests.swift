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
        // Arrange: the first beat the one, the snare on two and four
        // struck harder, the click on every beat in bars of 4
        let strengths = Self.beats.indices.map { $0.isMultiple(of: 2) ? 0.6 : 1 }
        let grid = ClickGrid.asFound.startingOnStrongest(of: strengths)
        let barStarts = grid.barStarts(onBeatsAt: Self.beats, of: ClickBar())
        var sections = Self.foundOnSeconds()

        // Act: found up to half a second late
        sections.snapSuggestions(to: barStarts, songSeconds: 64, edgesLateBy: 0.5)

        // Assert: on the ones, every two seconds from 0.3
        #expect(Self.near(sections.all.map(\.start), [0, 14.3, 30.3, 46.3]))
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
}
