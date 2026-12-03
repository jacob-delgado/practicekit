import Foundation
import Library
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

    @Test func sectionsAreSavedBesideTheSong() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let sections = SongSections([
            SongSection(name: "Chorus?", start: 40, end: 60, isConfirmed: false)
        ])

        // Act
        try sections.save(to: folder.url)

        // Assert
        #expect(SongSections.load(from: folder.url) == sections)
        #expect(SongSections.load(from: folder.url.appending(path: "nothing")) == SongSections())
    }
}
