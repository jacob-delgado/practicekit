import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// The part of a song's tab each person shows, kept in their setup of
/// it with the tab it was chosen from: a tab adopted since shows its
/// first part.
@MainActor
struct TabPartTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let tab = AdoptedTab(id: UUID(), startSeconds: 2, beatsPerQuarter: 1)

    /// A journal knowing Song A, with its tab adopted.
    private static func journal() throws -> Journal {
        let journal = try Journal.inMemory(knowing: songA)
        try journal.setTab(tab, ofSong: songA)
        return journal
    }

    @Test func aTabNoPartWasChosenOfShowsItsFirst() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let part = try journal.tabPart(of: songA, for: sam)

        // Assert: the first, and reading kept nothing
        #expect(part == 0)
        #expect(try journal.rowCounts()["SongSetup"] == 0)
    }

    @Test func aPartReadsBackAsChosen() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.setTabPart(2, ofTab: Self.tab.id, of: songA, for: sam)

        // Assert
        #expect(try journal.tabPart(of: songA, for: sam) == 2)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func eachPersonShowsTheirOwnPart() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)

        // Act
        try journal.setTabPart(2, ofTab: Self.tab.id, of: songA, for: sam)
        try journal.setTabPart(1, ofTab: Self.tab.id, of: songA, for: alex)

        // Assert
        #expect(try journal.tabPart(of: songA, for: sam) == 2)
        #expect(try journal.tabPart(of: songA, for: alex) == 1)
    }

    /// A new tab is another file, whose parts are others: everyone sees
    /// its first until they choose.
    @Test func aTabAdoptedSinceShowsItsFirstPart() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setTabPart(2, ofTab: Self.tab.id, of: songA, for: sam)
        let another = AdoptedTab(id: UUID(), startSeconds: 0, beatsPerQuarter: 1)

        // Act
        try journal.setTab(another, ofSong: songA)

        // Assert
        #expect(try journal.tabPart(of: songA, for: sam) == 0)
    }

    /// Each part of the setup is written alone: the player's settings
    /// kept after a part is chosen leave it.
    @Test func thePlayersSettingsLeaveThePart() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setTabPart(2, ofTab: Self.tab.id, of: songA, for: sam)
        var slower = SongSettings()
        slower.speed = 0.5

        // Act
        try journal.setSongSettings(slower, of: songA, for: sam, at: Self.monday)

        // Assert
        #expect(try journal.tabPart(of: songA, for: sam) == 2)
        #expect(try journal.songSettings(of: songA, for: sam) == slower)
    }

    @Test func aPartForSomeoneBeingRemovedIsRefused() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        try journal.beginRemoving(sam)

        // Act & Assert
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.setTabPart(2, ofTab: Self.tab.id, of: songA, for: sam)
        }
        #expect(try journal.rowCounts()["SongSetup"] == 0)
    }

    /// A part chosen before their removal began is theirs as it was: the
    /// refusal holds for a setup there already.
    @Test func aPartKeptForSomeoneBeingRemovedIsNotChanged() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        try journal.setTabPart(2, ofTab: Self.tab.id, of: songA, for: sam)
        try journal.beginRemoving(sam)

        // Act & Assert
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.setTabPart(3, ofTab: Self.tab.id, of: songA, for: sam)
        }
        #expect(try journal.tabPart(of: songA, for: sam) == 2)
    }
}
