import PracticeVocabulary
import Testing

/// Which rig each of a song's sections plays, and how the rig changes.
struct SectionRigsTests {
    private static let verse = SongSection(name: "Verse", start: 0, end: 30)
    private static let chorus = SongSection(name: "Chorus", start: 30, end: 60)
    private static let solo = SongSection(name: "Solo", start: 60, end: 90)

    @Test func eachSectionCanHaveItsOwnRig() {
        // Arrange: verse on Clean (A), chorus on Crunch (B)
        let sections = SongSections([Self.verse, Self.chorus, Self.solo])
        var rigs = SectionRigs()
        rigs.setSlot(.rigA, of: Self.verse.id)
        rigs.setSlot(.rigB, of: Self.chorus.id)

        // Act
        let slots = [10.0, 45, 75].map { rigs.slot(at: $0, in: sections) }

        // Assert: the solo has no rig, so the rig stays as it is
        #expect(slots == [.rigA, .rigB, nil])
    }

    @Test func switchingWithAPedalIgnoresTheSectionsRigs() {
        // Arrange
        var rigs = SectionRigs()
        rigs.setSlot(.rigC, of: Self.verse.id)

        // Act
        rigs.rigSwitching = .withPedal

        // Assert
        #expect(rigs.slot(at: 10, in: SongSections([Self.verse])) == nil)
    }

    @Test func theNextSectionToChangeTheRigIsFoundAhead() {
        // Arrange: verse on A, chorus on B from 30 s
        let sections = SongSections([Self.verse, Self.chorus])
        var rigs = SectionRigs()
        rigs.setSlot(.rigA, of: Self.verse.id)
        rigs.setSlot(.rigB, of: Self.chorus.id)

        // Act
        let soon = rigs.nextRigChange(in: sections, after: 22, within: 10, from: .rigA)
        let tooFar = rigs.nextRigChange(in: sections, after: 10, within: 10, from: .rigA)
        let sameRig = rigs.nextRigChange(in: sections, after: 22, within: 10, from: .rigB)

        // Assert: the chorus, 8 s ahead; nothing 20 s ahead or on the same rig
        #expect(soon?.section.name == "Chorus")
        #expect(soon?.slot == .rigB)
        #expect(tooFar == nil)
        #expect(sameRig == nil)
    }
}
