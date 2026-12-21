import Foundation
import PracticeVocabulary
import Testing

struct SongSectionsTests {
    @Test func sectionsKeepSongOrderWhateverOrderTheyAreAdded() {
        // Arrange
        var sections = SongSections()

        // Act
        sections.add(SongSection(name: "Chorus", start: 40, end: 60))
        sections.add(SongSection(name: "Verse", start: 10, end: 40))

        // Assert
        #expect(sections.all.map(\.name) == ["Verse", "Chorus"])
    }

    @Test(arguments: [
        (10.0...40.0, "Verse"), (40.001...59.999, "Chorus"),
        // a beat early for the pickup, a bar late to land: still the chorus
        (39.5...61.9, "Chorus"),
        // more than a bar early, or short of an edge: a plain loop
        (37.0...60.0, nil), (12.0...40.0, nil), (40.0...58.0, nil),
        // over both
        (10.0...60.0, nil),
    ])
    func aLoopIsTheSectionItSpansToWithinABarPastEachEdge(
        loop: ClosedRange<Double>, section: String?
    ) {
        // Arrange: two-second bars
        let sections = SongSections([
            SongSection(name: "Verse", start: 10, end: 40),
            SongSection(name: "Chorus", start: 40, end: 60),
        ])

        // Act
        let spanned = sections.section(spanning: loop, leeway: 2)

        // Assert
        #expect(spanned?.name == section)
    }

    @Test func aLoopOverASuggestionAndTheSectionSavedFromItIsTheSaved() {
        // Arrange: a suggested "Chorus?", then the loop over it saved
        let sections = SongSections([
            SongSection(name: "Chorus?", start: 40, end: 60, isConfirmed: false),
            SongSection(name: "Chorus", start: 40, end: 60),
        ])

        // Act
        let spanned = sections.section(spanning: 40...60, leeway: 2)

        // Assert
        #expect(spanned?.name == "Chorus")
    }

    @Test func theSectionPlayingIsFoundByTime() {
        // Arrange
        let sections = SongSections([
            SongSection(name: "Verse", start: 10, end: 40),
            SongSection(name: "Chorus", start: 40, end: 60),
        ])

        // Act
        let playing = [5.0, 20, 45].map { sections.section(at: $0)?.name }

        // Assert
        #expect(playing == [nil, "Verse", "Chorus"])
    }

    @Test func aSectionDrawnBackwardsIsPutTheRightWayRound() {
        // Act
        let section = SongSection(name: "Solo", start: 90, end: 70)

        // Assert
        #expect(section.range == 70...90)
    }

    @Test func renamingAndRemovingWorkByIdentity() {
        // Arrange
        let verse = SongSection(name: "Verse", start: 10, end: 40)
        var sections = SongSections([verse, SongSection(name: "Chorus", start: 40, end: 60)])
        var renamed = verse
        renamed.name = "Verse 1"

        // Act
        sections.update(renamed)
        let afterRename = sections.all.map(\.name)
        sections.remove(verse.id)

        // Assert
        #expect(afterRename == ["Verse 1", "Chorus"])
        #expect(sections.all.map(\.name) == ["Chorus"])
    }
}
