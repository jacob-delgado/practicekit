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

    @Test(arguments: [
        (40.0...60.0, true),
        // a beat inside each edge, or a bar past each: the same chorus
        (40.5...59.5, true), (38.0...62.0, true),
        // an edge more than a bar away
        (37.0...60.0, false), (40.0...56.0, false),
        // a riff inside it, or the chorus and what follows
        (44.0...48.0, false), (40.0...80.0, false),
    ])
    func aSectionIsTheSamePartWithinABarOfEachEdgeOverlappingMostOfIt(
        other: ClosedRange<Double>, isSame: Bool
    ) {
        // Arrange: two-second bars
        let chorus = SongSection(name: "Chorus", start: 40, end: 60)
        let marked = SongSection(name: "Chorus", start: other.lowerBound, end: other.upperBound)

        // Act & Assert: either way round
        #expect(chorus.isSamePart(as: marked, leeway: 2) == isSame)
        #expect(marked.isSamePart(as: chorus, leeway: 2) == isSame)
    }

    @Test(arguments: [
        // four seconds of overlap in five: 80%
        (11.0...16.0, true),
        // within a bar at each edge, but overlapping less than 80% of
        // the shorter
        (11.5...16.5, false), (8.5...13.5, false),
    ])
    func shortSectionsWithinABarAreTheSamePartOnlyOverlappingMostOfTheShorter(
        other: ClosedRange<Double>, isSame: Bool
    ) {
        // Arrange: a five-second riff, two-second bars
        let riff = SongSection(name: "Riff", start: 10, end: 15)
        let marked = SongSection(name: "Riff", start: other.lowerBound, end: other.upperBound)

        // Act
        let same = riff.isSamePart(as: marked, leeway: 2)

        // Assert
        #expect(same == isSame)
    }

    @Test func theSamePartAmongSectionsIsTheClosest() {
        // Arrange: two choruses kept, a beat and a bar from the one marked
        let near = SongSection(name: "Chorus", start: 40.5, end: 60)
        let far = SongSection(name: "Chorus 2", start: 41.5, end: 61.5)
        let sections = SongSections([far, near])

        // Act
        let same = sections.samePart(as: SongSection(name: "Chorus", start: 40, end: 60), leeway: 2)

        // Assert
        #expect(same == near)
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
