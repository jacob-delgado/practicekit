import Foundation
import Journal
import PracticeVocabulary
import Testing

/// Whose pedal a press is, of everyone but the person practicing: a
/// press that does nothing for them, as it is someone else's, is said.
@MainActor
struct OthersPedalsTests {
    private static let footswitch = MIDITrigger(kind: .controlChange, channel: 1, number: 64)
    private static let secondSwitch = MIDITrigger(kind: .controlChange, channel: 1, number: 65)
    private static let pageDown = KeyTrigger(keyCode: 121)

    @Test func aPedalSomeoneElseSetUpNamesThem() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        try journal.assign(Self.footswitch, to: .clean, for: ana)
        try journal.assign(Self.pageDown, to: .miss, for: ana)

        // Act
        let others = try journal.othersPedals(besides: sam)

        // Assert
        #expect(others.owners(of: Self.footswitch) == ["Ana"])
        #expect(others.owners(of: Self.pageDown) == ["Ana"])
    }

    @Test func theirOwnPedalOrNoOnesNamesNobody() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Ana", role: .student)
        try journal.assign(Self.footswitch, to: .clean, for: sam)

        // Act
        let others = try journal.othersPedals(besides: sam)

        // Assert
        #expect(others.owners(of: Self.footswitch) == [])
        #expect(others.owners(of: Self.secondSwitch) == [])
        #expect(others.owners(of: Self.pageDown) == [])
    }

    @Test func everyoneWhoSetItUpIsNamedInTheOrderTheyWereAdded() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let robin = try journal.addPerson(named: "Robin", role: .teacher)
        try journal.assign(Self.pageDown, to: .playPause, for: robin)
        try journal.assign(Self.pageDown, to: .clean, for: ana)

        // Act
        let others = try journal.othersPedals(besides: sam)

        // Assert
        #expect(others.owners(of: Self.pageDown) == ["Ana", "Robin"])
    }

    @Test func someoneBeingRemovedIsNotNamed() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        try journal.assign(Self.footswitch, to: .clean, for: ana)
        try journal.beginRemoving(ana)

        // Act
        let others = try journal.othersPedals(besides: sam)

        // Assert
        #expect(others.owners(of: Self.footswitch) == [])
    }

    @Test func aMIDIPedalSomeoneElseSetUpIsListenedFor() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        try journal.assign(Self.footswitch, to: .clean, for: ana)

        // Act
        let others = try journal.othersPedals(besides: sam)

        // Assert
        #expect(others.hasMIDIPedals)
    }

    @Test func aPageTurnerOrTheirOwnMIDIPedalNeedsNoListeningFor() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        try journal.assign(Self.footswitch, to: .clean, for: sam)
        try journal.assign(Self.pageDown, to: .miss, for: ana)

        // Act
        let others = try journal.othersPedals(besides: sam)

        // Assert
        #expect(!others.hasMIDIPedals)
    }
}
