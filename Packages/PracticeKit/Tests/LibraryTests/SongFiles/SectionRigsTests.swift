import Foundation
import Library
import PracticeVocabulary
import Testing

struct SectionRigsTests {
    private static let verse = SongSection(name: "Verse", start: 0, end: 30)
    private static let chorus = SongSection(name: "Chorus", start: 30, end: 60)
    private static let solo = SongSection(name: "Solo", start: 60, end: 90)

    @Test func eachSectionCanHaveItsOwnRig() {
        // Arrange: verse on Clean (A), chorus on Crunch (B)
        let sections = SongSections([Self.verse, Self.chorus, Self.solo])
        var rigs = SectionRigs()
        rigs.setSlot(0, of: Self.verse.id)
        rigs.setSlot(1, of: Self.chorus.id)

        // Act
        let slots = [10.0, 45, 75].map { rigs.slot(at: $0, in: sections) }

        // Assert: the solo has no rig, so the rig stays as it is
        #expect(slots == [0, 1, nil])
    }

    @Test func switchingWithAPedalIgnoresTheSectionsRigs() {
        // Arrange
        var rigs = SectionRigs()
        rigs.setSlot(2, of: Self.verse.id)

        // Act
        rigs.rigSwitching = .withPedal

        // Assert
        #expect(rigs.slot(at: 10, in: SongSections([Self.verse])) == nil)
    }

    @Test func rigsSurviveSavingBesideTheSong() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        var rigs = SectionRigs()
        rigs.setSlot(3, of: Self.verse.id)
        rigs.rigSwitching = .withPedal

        // Act
        try rigs.save(to: folder.url)

        // Assert
        #expect(try SectionRigs.load(from: folder.url) == rigs)
        #expect(
            try SectionRigs.load(from: folder.url.appending(path: "nothing")) == SectionRigs())
    }

    @Test func theNextSectionToChangeTheRigIsFoundAhead() {
        // Arrange: verse on A, chorus on B from 30 s
        let sections = SongSections([Self.verse, Self.chorus])
        var rigs = SectionRigs()
        rigs.setSlot(0, of: Self.verse.id)
        rigs.setSlot(1, of: Self.chorus.id)

        // Act
        let soon = rigs.nextRigChange(in: sections, after: 22, within: 10, from: 0)
        let tooFar = rigs.nextRigChange(in: sections, after: 10, within: 10, from: 0)
        let sameRig = rigs.nextRigChange(in: sections, after: 22, within: 10, from: 1)

        // Assert: the chorus, 8 s ahead; nothing 20 s ahead or on the same rig
        #expect(soon?.section.name == "Chorus")
        #expect(soon?.slot == 1)
        #expect(tooFar == nil)
        #expect(sameRig == nil)
    }
}
