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

    @Test func rigsSurviveSavingBesideTheSong() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        var rigs = SectionRigs()
        rigs.setSlot(.rigD, of: Self.verse.id)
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

    @Test(arguments: [4, -1])
    func aSlotNoRigHasIsSetAsideAsDamaged(slot: Int) throws {
        // Arrange: a hand edit, or a later build with more rigs, saved it
        let song = try TemporaryFolder()
        defer { song.remove() }
        let file = #"{"slots":["\#(Self.verse.id.text)",\#(slot)]}"#
        try Data(file.utf8).write(to: SectionRigs.url(in: song.url))

        // Act & Assert
        #expect(throws: SongFile.Failure.damaged(setAside: "sections.damaged.json")) {
            try SectionRigs.load(from: song.url)
        }
    }

    @Test func aSlotOfARigIsRead() throws {
        // Arrange
        let song = try TemporaryFolder()
        defer { song.remove() }
        let file = #"{"slots":["\#(Self.verse.id.text)",3]}"#
        try Data(file.utf8).write(to: SectionRigs.url(in: song.url))

        // Act
        let rigs = try SectionRigs.load(from: song.url)

        // Assert
        #expect(rigs.slot(of: Self.verse.id) == .rigD)
    }
}
