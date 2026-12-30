import PracticeVocabulary
import Testing

/// Where a suggested section's edges go: onto the bars the click counts.
struct SectionEdgesTests {
    /// Bars every two seconds from the song's start.
    private static let bars = stride(from: 0.0, through: 48, by: 2).map { $0 }

    @Test func movingTheAccentMovesTheGuessesEdgesButNotThePersons() {
        // Arrange: guesses on the click's bars, and a bridge the person
        // saved between them
        var sections = SongSections([
            SongSection(name: "Verse", start: 0, end: 16, isConfirmed: false),
            SongSection(name: "Chorus", start: 16, end: 32, isConfirmed: false),
            SongSection(name: "Bridge", start: 32, end: 40),
            SongSection(name: "Outro", start: 40, end: 48, isConfirmed: false),
        ])

        // Act: the accent moved a beat on
        sections.snapSuggestions(
            to: Self.bars.map { $0 + 0.5 }, songSeconds: 48, edgesLateBy: 0)

        // Assert: the song's ends, and the bridge's edges, stay
        #expect(sections.all.map(\.range) == [0...16.5, 16.5...32, 32...40, 40...48])
    }

    @Test func edgesFoundOnTheSecondMoveToTheBarStartedThere() {
        // Arrange: found on whole seconds, each change a moment before
        var sections = SongSections([
            SongSection(name: "Verse", start: 0, end: 15, isConfirmed: false),
            SongSection(name: "Chorus", start: 15, end: 31, isConfirmed: false),
            SongSection(name: "Verse", start: 31, end: 48, isConfirmed: false),
        ])

        // Act: bars every 2.4 s from 0.3
        sections.snapSuggestions(
            to: stride(from: 0.3, to: 48, by: 2.4).map { $0 }, songSeconds: 48, edgesLateBy: 0.5)

        // Assert
        let ranges = sections.all.map { [$0.start, $0.end] }
        #expect(ranges.count == 3)
        #expect(
            zip(ranges.joined(), [0, 14.7, 14.7, 31.5, 31.5, 48]).allSatisfy { abs($0 - $1) < 1e-9 }
        )
    }

    @Test func anEdgeNoBarStartsNearStaysAndOneJustBeforeTheFirstBarSnaps() {
        // Arrange: the drums come in at 0:20
        var sections = SongSections([
            SongSection(name: "Intro", start: 0, end: 15, isConfirmed: false),
            SongSection(name: "Verse", start: 15, end: 20, isConfirmed: false),
            SongSection(name: "Chorus", start: 20, end: 48, isConfirmed: false),
        ])

        // Act: bars every 2.4 s from 20.3
        sections.snapSuggestions(
            to: stride(from: 20.3, to: 48, by: 2.4).map { $0 }, songSeconds: 48,
            edgesLateBy: 0.5)

        // Assert: 0:15 is far from any bar; 0:20 is half a bar from 20.3
        #expect(sections.all.map(\.end).prefix(2) == [15, 20.3])
    }

    @Test func anEdgePairThatWouldMeetStaysAsFound() {
        // Arrange: a short guess between two bar starts
        var sections = SongSections([
            SongSection(name: "Verse", start: 0, end: 10.5, isConfirmed: false),
            SongSection(name: "Fill", start: 10.5, end: 11.5, isConfirmed: false),
            SongSection(name: "Chorus", start: 11.5, end: 32, isConfirmed: false),
        ])

        // Act: bars every 4 s, both of its edges nearest 12
        sections.snapSuggestions(
            to: stride(from: 0.0, through: 32, by: 4).map { $0 }, songSeconds: 32,
            edgesLateBy: 0.5)

        // Assert
        #expect(sections.all.map(\.range) == [0...10.5, 10.5...11.5, 11.5...32])
    }
}
