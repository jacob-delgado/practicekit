import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()

/// The rig each person chose for each of a song's sections, and how
/// their rig changes during it, kept in their setup of the song: theirs
/// alone, each written alone, and gone with the section.
@MainActor
struct SectionRigTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aSongNoRigWasChosenForSwitchesBySectionWithNone() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.section("Verse", of: songA)

        // Act
        let rigs = try journal.sectionRigs(of: songA, for: sam)

        // Assert: none, and reading kept nothing
        #expect(rigs == SectionRigs())
        #expect(rigs.rigSwitching == .bySection)
        #expect(try journal.rowCounts()["SongSetup"] == 0)
    }

    @Test func aRigReadsBackAsChosen() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let verse = try journal.section("Verse", of: songA)
        let chorus = try journal.section("Chorus", of: songA)

        // Act
        try journal.setRig(.rigB, of: chorus, ofSong: songA, for: sam)
        try journal.setRig(.rigA, of: verse, ofSong: songA, for: sam)
        try journal.setRig(nil, of: verse, ofSong: songA, for: sam)
        try journal.setRigSwitching(.withPedal, of: songA, for: sam)

        // Assert
        let rigs = try journal.sectionRigs(of: songA, for: sam)
        #expect(rigs == SectionRigs(slots: [chorus: .rigB], rigSwitching: .withPedal))
        #expect(try journal.rowCounts()["SectionRig"] == 1)
    }

    @Test func eachPersonChoosesTheirOwnRigs() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let chorus = try journal.section("Chorus", of: songA)

        // Act
        try journal.setRig(.rigB, of: chorus, ofSong: songA, for: sam)
        try journal.setRigSwitching(.withPedal, of: songA, for: sam)
        try journal.setRig(.rigD, of: chorus, ofSong: songA, for: alex)

        // Assert
        #expect(
            try journal.sectionRigs(of: songA, for: sam)
                == SectionRigs(slots: [chorus: .rigB], rigSwitching: .withPedal))
        #expect(
            try journal.sectionRigs(of: songA, for: alex) == SectionRigs(slots: [chorus: .rigD]))
    }

    /// Each part of the setup is written alone: the player's settings and
    /// the shapes leave the rigs, and the rigs leave them.
    @Test func eachPartOfTheSetupIsWrittenAlone() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let chorus = try journal.section("Chorus", of: songA)
        var slower = SongSettings()
        slower.speed = 0.5

        // Act
        try journal.setRig(.rigC, of: chorus, ofSong: songA, for: sam)
        try journal.setSongSettings(slower, of: songA, for: sam, at: Self.monday)
        try journal.setRigSwitching(.withPedal, of: songA, for: sam)

        // Assert
        #expect(
            try journal.sectionRigs(of: songA, for: sam)
                == SectionRigs(slots: [chorus: .rigC], rigSwitching: .withPedal))
        #expect(try journal.songSettings(of: songA, for: sam) == slower)
        #expect(try journal.rowCounts()["SongSetup"] == 1)
    }

    @Test func aRigForAnotherSongsSectionIsRefused() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let songBsChorus = try journal.section("Chorus", of: songB)

        // Act & Assert
        #expect(throws: Journal.Failure.sectionUnknown) {
            try journal.setRig(.rigB, of: songBsChorus, ofSong: songA, for: sam)
        }
        #expect(try journal.rowCounts()["SectionRig"] == 0)
    }

    @Test func aRigForSomeoneBeingRemovedIsRefused() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        let chorus = try journal.section("Chorus", of: songA)
        try journal.beginRemoving(sam)

        // Act & Assert
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.setRig(.rigB, of: chorus, ofSong: songA, for: sam)
        }
        #expect(try journal.rowCounts()["SectionRig"] == 0)
    }

    /// Rigs chosen before their removal began are theirs as they were:
    /// the refusal holds for a setup there already.
    @Test func rigsKeptForSomeoneBeingRemovedAreNotChanged() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        let chorus = try journal.section("Chorus", of: songA)
        try journal.setRig(.rigB, of: chorus, ofSong: songA, for: sam)
        try journal.beginRemoving(sam)

        // Act & Assert
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.setRig(.rigC, of: chorus, ofSong: songA, for: sam)
        }
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.setRigSwitching(.withPedal, of: songA, for: sam)
        }
        #expect(try journal.sectionRigs(of: songA, for: sam) == SectionRigs(slots: [chorus: .rigB]))
    }

    /// A rig is someone's choice about a section, kept as the section
    /// leaves the song, as history is, for it may come back: a section
    /// only rigs name is retired, and its rigs read past while it is.
    @Test func aSectionOnlyRigsNameIsRetiredWithThem() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let verse = try journal.section("Verse", of: songA)
        let chorus = try journal.section("Chorus", of: songA)
        try journal.setRig(.rigB, of: chorus, ofSong: songA, for: sam)
        try journal.setRig(.rigC, of: chorus, ofSong: songA, for: alex)
        var sections = try journal.sections(of: songA)
        sections.remove(chorus)

        // Act
        try journal.setSections(sections, of: songA, at: Self.monday)

        // Assert: the chorus retired, none of its rigs read, both kept
        let rows = try journal.rowCounts()
        #expect(rows["SectionRecord"] == 2)
        #expect(rows["SectionRig"] == 2)
        #expect(try journal.sectionRigs(of: songA, for: sam) == SectionRigs())
        #expect(try journal.sections(of: songA).all.map(\.id) == [verse])
        #expect(try journal.invariantViolations() == [])
    }

    /// Undo of a section's removal brings it back with everyone's rig for
    /// it, as the journal kept them with the section it retired.
    @Test func everyonesRigsComeBackWithTheirSection() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.section("Verse", of: songA)
        let chorus = try journal.section("Chorus", of: songA)
        try journal.setRig(.rigB, of: chorus, ofSong: songA, for: sam)
        try journal.setRig(.rigC, of: chorus, ofSong: songA, for: alex)
        let before = try journal.sections(of: songA)
        var removed = before
        removed.remove(chorus)
        try journal.setSections(removed, of: songA, at: Self.monday)

        // Act
        try journal.setSections(before, of: songA, at: Self.monday + 60)

        // Assert
        #expect(
            try journal.sectionRigs(of: songA, for: sam) == SectionRigs(slots: [chorus: .rigB]))
        #expect(
            try journal.sectionRigs(of: songA, for: alex) == SectionRigs(slots: [chorus: .rigC]))
        #expect(try journal.invariantViolations() == [])
    }

    /// A refused write's rig is no rig: on macOS 27.0.x its rollback left
    /// it in the setup's list in hand, for the next write to keep.
    @Test func aRigWhoseWriteWasRefusedIsNoRig() throws {
        // Arrange
        let store = RefusingStore()
        let journal = try store.journal()
        try journal.know(songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let verse = try journal.section("Verse", of: songA)
        let chorus = try journal.section("Chorus", of: songA)
        try journal.setRig(.rigA, of: verse, ofSong: songA, for: sam)
        store.refusing { try journal.setRig(.rigB, of: chorus, ofSong: songA, for: sam) }

        // Act
        try journal.setRigSwitching(.withPedal, of: songA, for: sam)

        // Assert
        #expect(
            try journal.sectionRigs(of: songA, for: sam)
                == SectionRigs(slots: [verse: .rigA], rigSwitching: .withPedal))
        #expect(try journal.rowCounts()["SectionRig"] == 1)
    }
}
