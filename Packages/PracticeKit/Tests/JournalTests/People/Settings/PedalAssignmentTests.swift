import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import SwiftData
import Testing

/// Each person's pedals, kept in the journal: what each MIDI message or
/// page turner's key does, one trigger to an action and one action to a
/// trigger, theirs alone.
@MainActor
struct PedalAssignmentTests {
    private static let footswitch = MIDITrigger(kind: .controlChange, channel: 1, number: 64)
    private static let secondSwitch = MIDITrigger(kind: .controlChange, channel: 1, number: 65)
    private static let pageDown = KeyTrigger(keyCode: 121)

    @Test func someoneWhoAssignedNoPedalHasNoneAndNothingIsKept() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let pedals = try journal.pedals(of: sam)

        // Assert
        #expect(pedals == ControllerMap())
        #expect(try journal.rowCounts()["PedalAssignment"] == 0)
    }

    @Test func aPedalAndAKeyAssignedDoTheirActions() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.assign(Self.footswitch, to: .playPause, for: sam)
        try journal.assign(Self.pageDown, to: .nextStep, for: sam)

        // Assert
        let pedals = try journal.pedals(of: sam)
        #expect(pedals.action(for: Self.footswitch) == .playPause)
        #expect(pedals.action(for: Self.pageDown) == .nextStep)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func anActionAssignedAgainAnswersToTheNewPedalAlone() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.assign(Self.footswitch, to: .playPause, for: sam)

        // Act
        try journal.assign(Self.pageDown, to: .playPause, for: sam)

        // Assert
        let pedals = try journal.pedals(of: sam)
        #expect(pedals.action(for: Self.footswitch) == nil)
        #expect(pedals.action(for: Self.pageDown) == .playPause)
        #expect(try journal.rowCounts()["PedalAssignment"] == 1)
    }

    @Test func aPedalAssignedAnotherActionLeavesItsFirst() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.assign(Self.footswitch, to: .playPause, for: sam)

        // Act
        try journal.assign(Self.footswitch, to: .clean, for: sam)

        // Assert
        let pedals = try journal.pedals(of: sam)
        #expect(pedals.action(for: Self.footswitch) == .clean)
        #expect(pedals.trigger(for: .playPause) == nil)
        #expect(try journal.rowCounts()["PedalAssignment"] == 1)
    }

    @Test func aClearedActionAnswersToNothing() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.assign(Self.footswitch, to: .playPause, for: sam)
        try journal.assign(Self.secondSwitch, to: .clean, for: sam)

        // Act
        try journal.unassign(.playPause, for: sam)

        // Assert
        let pedals = try journal.pedals(of: sam)
        #expect(pedals.action(for: Self.footswitch) == nil)
        #expect(pedals.action(for: Self.secondSwitch) == .clean)
    }

    @Test func onePersonsPedalsLeaveTheOthersPedals() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.assign(Self.footswitch, to: .clean, for: alex)

        // Act
        try journal.assign(Self.footswitch, to: .playPause, for: sam)

        // Assert
        #expect(try journal.pedals(of: alex).action(for: Self.footswitch) == .clean)
        #expect(try journal.pedals(of: sam).action(for: Self.footswitch) == .playPause)
    }

    @Test func aPedalAssignedForSomeoneBeingRemovedIsRefused() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        try journal.beginRemoving(sam)

        // Act & Assert
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.assign(Self.footswitch, to: .playPause, for: sam)
        }
    }

    /// Each kind of MIDI message is kept as a value the open's check
    /// lists, so a journal holding one opens after another build's, and
    /// reads it back.
    @Test(arguments: MIDITrigger.Kind.allCases)
    func aPedalOfEachKindOfMessageIsKeptAndReadBack(kind: MIDITrigger.Kind) throws {
        // Arrange
        let folder = try TemporaryFolder()
        let trigger = MIDITrigger(kind: kind, channel: 2, number: 7)
        do {
            let journal = try Journal(storage: .folder(folder.journal))
            let sam = try journal.addPerson(named: "Sam", role: .student)
            try journal.assign(trigger, to: .clean, for: sam)
        }
        try folder.writeVersion(knowing: TemporaryFolder.anotherBuildsValues)

        // Act
        let reopened = try Journal(storage: .folder(folder.journal))

        // Assert
        let sam = try #require(try reopened.people().first)
        #expect(try reopened.pedals(of: sam).action(for: trigger) == .clean)
    }

    @Test func aMIDIPedalOnAChannelMIDIHasNotBreaksItsFace() throws {
        // Arrange: Sam's footswitch, its channel set to 17 from another
        // context, which no journal write would do
        let folder = try TemporaryFolder()
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.assign(Self.footswitch, to: .playPause, for: sam)
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        let pedal = try #require(try other.fetch(FetchDescriptor<PedalAssignment>()).first)
        pedal.setValue(forKey: \.midiChannel, to: 17)
        try other.save()

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == ["face PedalAssignment.trigger"])
    }

    @Test func twoPedalsOfOnePersonSendingOneMessageBreakTheKey() throws {
        // Arrange: Sam's footswitch, and a second on channel 2 moved to
        // channel 1 from another context, which no journal write would do
        let folder = try TemporaryFolder()
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.assign(Self.footswitch, to: .playPause, for: sam)
        let onChannelTwo = MIDITrigger(
            kind: Self.footswitch.kind, channel: 2, number: Self.footswitch.number)
        try journal.assign(onChannelTwo, to: .clean, for: sam)
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        let second = try #require(
            try other.fetch(
                FetchDescriptor<PedalAssignment>(predicate: #Predicate { $0.midiChannel == 2 })
            ).first)
        second.setValue(forKey: \.midiChannel, to: 1)
        try other.save()

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == ["key PedalAssignment (person, trigger)"])
    }
}
