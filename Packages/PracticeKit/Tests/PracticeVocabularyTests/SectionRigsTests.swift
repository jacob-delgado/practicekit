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
        #expect(soon?.said(rigName: "Crunch") == "Chorus coming: B, Crunch")
        #expect(tooFar == nil)
        #expect(sameRig == nil)
    }

    /// The chorus, 0:45 to 1:15, and a hard bar marked inside it.
    private static let wholeChorus = SongSection(name: "Chorus", start: 45, end: 75)
    private static let hardBar = SongSection(name: "Hard bar", start: 52, end: 56)

    @Test func aPartWithoutARigKeepsTheRigAroundIt() {
        // Arrange: the chorus on B, its hard bar on Keep
        let sections = SongSections([Self.wholeChorus, Self.hardBar])
        var rigs = SectionRigs()
        rigs.setSlot(.rigB, of: Self.wholeChorus.id)

        // Act
        let slot = rigs.slot(at: 54, in: sections)

        // Assert: nothing switches mid-phrase
        #expect(slot == .rigB)
    }

    @Test func aPartWithARigPlaysItAndTheRigAroundItReturnsAfter() {
        // Arrange: the chorus on B, its hard bar on C
        let sections = SongSections([Self.wholeChorus, Self.hardBar])
        var rigs = SectionRigs()
        rigs.setSlot(.rigB, of: Self.wholeChorus.id)
        rigs.setSlot(.rigC, of: Self.hardBar.id)

        // Act
        let slots = [54.0, 57].map { rigs.slot(at: $0, in: sections) }
        let next = rigs.nextRigChange(in: sections, after: 50, within: 10, from: .rigB)

        // Assert
        #expect(slots == [.rigC, .rigB])
        #expect(next?.section.name == "Hard bar")
        #expect(next?.slot == .rigC)
    }

    @Test func theRigAroundAPartComingBackIsSaidAhead() {
        // Arrange: the chorus on B, its hard bar on C
        let sections = SongSections([Self.wholeChorus, Self.hardBar])
        var rigs = SectionRigs()
        rigs.setSlot(.rigB, of: Self.wholeChorus.id)
        rigs.setSlot(.rigC, of: Self.hardBar.id)

        // Act: inside the hard bar, on C
        let next = rigs.nextRigChange(in: sections, after: 54, within: 10, from: .rigC)

        // Assert: the chorus's B, as the hard bar ends, said as coming back
        #expect(next?.section.name == "Chorus")
        #expect(next?.slot == .rigB)
        #expect(next?.said(rigName: "Crunch") == "Back to B, Crunch after Hard bar")
    }

    @Test func aSuggestionsRigInsideASavedSectionPlaysAndIsSaidAhead() {
        // Arrange: a saved verse and chorus on A, and the chorus found in
        // it, a suggestion, on B
        let saved = SongSection(name: "Verse and chorus", start: 15, end: 75)
        let found = SongSection(name: "Chorus", start: 45, end: 75, isConfirmed: false)
        let sections = SongSections([saved, found])
        var rigs = SectionRigs()
        rigs.setSlot(.rigA, of: saved.id)
        rigs.setSlot(.rigB, of: found.id)

        // Act
        let slot = rigs.slot(at: 50, in: sections)
        let next = rigs.nextRigChange(in: sections, after: 40, within: 10, from: .rigA)

        // Assert: what is said coming is what plays
        #expect(slot == .rigB)
        #expect(next?.slot == .rigB)
    }

    @Test func whatIsSaidComingIsTheRigThatWillPlay() {
        // Arrange: the chorus on B, and its first bars on C
        let wayIn = SongSection(name: "Way in", start: 45, end: 49)
        let sections = SongSections([Self.wholeChorus, wayIn])
        var rigs = SectionRigs()
        rigs.setSlot(.rigB, of: Self.wholeChorus.id)
        rigs.setSlot(.rigC, of: wayIn.id)

        // Act: on A before the chorus
        let next = rigs.nextRigChange(in: sections, after: 40, within: 10, from: .rigA)

        // Assert: the way in's C plays at 0:45, not the chorus's B
        #expect(next?.section.name == "Way in")
        #expect(next?.slot == .rigC)
    }
}
