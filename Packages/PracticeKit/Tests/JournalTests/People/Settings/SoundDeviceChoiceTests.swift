import Foundation
@_spi(JournalInvariants) import Journal
import SwiftData
import Testing

/// The sound devices each person chose, kept as the Mac's records of
/// them, by Core Audio's UID: one row a device, named as it was when last
/// chosen, kept only while someone's choice names it.
@MainActor
struct SoundDeviceChoiceTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let interface = Person.ChosenSoundDevice(
        uid: "AppleUSBAudioEngine:Maker:Interface:1234:1,2", name: "Interface",
        modelUID: "Interface:1235:8210")
    private static let headphones = Person.ChosenSoundDevice(
        uid: "BuiltInHeadphoneOutputDevice", name: "Headphones", modelUID: nil)

    @Test func aDeviceChosenReadsBackWithItsName() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.chooseSoundDevice(Self.interface, as: .input, of: sam, at: Self.monday)
        try journal.chooseSoundDevice(Self.headphones, as: .output, of: sam, at: Self.monday)

        // Assert
        let preferences = try journal.preferences(of: sam)
        #expect(preferences.inputDevice == Self.interface)
        #expect(preferences.outputDevice == Self.headphones)
        #expect(try journal.rowCounts()["SoundDeviceRecord"] == 2)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func twoPeopleChoosingOneDeviceShareItsRecord() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)

        // Act
        try journal.chooseSoundDevice(Self.interface, as: .input, of: sam, at: Self.monday)
        try journal.chooseSoundDevice(Self.interface, as: .input, of: alex, at: Self.monday)

        // Assert
        #expect(try journal.rowCounts()["SoundDeviceRecord"] == 1)
        #expect(try journal.preferences(of: alex).inputDevice == Self.interface)
    }

    @Test func aDeviceNoLongerChosenByAnyoneIsForgotten() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.chooseSoundDevice(Self.interface, as: .input, of: sam, at: Self.monday)

        // Act: back to the Mac's own
        try journal.chooseSoundDevice(nil, as: .input, of: sam, at: Self.monday)

        // Assert
        #expect(try journal.preferences(of: sam).inputDevice == nil)
        #expect(try journal.rowCounts()["SoundDeviceRecord"] == 0)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func aDeviceSomeoneElseStillChoosesIsKept() throws {
        // Arrange: Sam's and Alex's interface
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.chooseSoundDevice(Self.interface, as: .input, of: sam, at: Self.monday)
        try journal.chooseSoundDevice(Self.interface, as: .input, of: alex, at: Self.monday)

        // Act: Sam back to the Mac's own
        try journal.chooseSoundDevice(nil, as: .input, of: sam, at: Self.monday)

        // Assert
        #expect(try journal.preferences(of: sam).inputDevice == nil)
        #expect(try journal.preferences(of: alex).inputDevice == Self.interface)
        #expect(try journal.rowCounts()["SoundDeviceRecord"] == 1)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func aDeviceNoChoiceNamesBreaksTheRule() throws {
        // Arrange: Sam's interface, and Sam's preferences deleted from
        // another context, which no journal write would do
        let folder = try TemporaryFolder()
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.chooseSoundDevice(Self.interface, as: .input, of: sam, at: Self.monday)
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        let preferences = try #require(try other.fetch(FetchDescriptor<PersonPreferences>()).first)
        other.delete(preferences)
        try other.save()

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == ["chosen SoundDeviceRecord"])
    }

    @Test func aDeviceStillChosenAsTheOutputIsKept() throws {
        // Arrange: one device, the input and the output
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.chooseSoundDevice(Self.interface, as: .input, of: sam, at: Self.monday)
        try journal.chooseSoundDevice(Self.interface, as: .output, of: sam, at: Self.monday)

        // Act
        try journal.chooseSoundDevice(Self.headphones, as: .input, of: sam, at: Self.monday)

        // Assert
        #expect(try journal.preferences(of: sam).outputDevice == Self.interface)
        #expect(try journal.rowCounts()["SoundDeviceRecord"] == 2)
    }

    @Test func aDeviceRenamedIsNamedAnewForEveryone() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.chooseSoundDevice(Self.interface, as: .input, of: sam, at: Self.monday)
        let renamed = Person.ChosenSoundDevice(
            uid: Self.interface.uid, name: "Sam's Interface", modelUID: Self.interface.modelUID)

        // Act
        try journal.chooseSoundDevice(renamed, as: .input, of: alex, at: Self.monday)

        // Assert
        #expect(try journal.preferences(of: sam).inputDevice?.name == "Sam's Interface")
    }

    /// A first change that chooses a device no one has chosen inserts the
    /// preferences and the device in one write: on macOS 27.0.x, a fetch
    /// in it after the insert would drop the link, which a journal opened
    /// afresh reads.
    @Test func aFirstChoiceOfANewDeviceReadsBackInAJournalOpenedAfresh() throws {
        // Arrange
        let folder = try TemporaryFolder()
        do {
            let journal = try Journal(storage: .folder(folder.journal))
            let sam = try journal.addPerson(named: "Sam", role: .student)

            // Act
            try journal.chooseSoundDevice(Self.interface, as: .input, of: sam, at: Self.monday)
        }

        // Assert
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try #require(try journal.people().first)
        #expect(try journal.preferences(of: sam).inputDevice == Self.interface)
    }

    @Test func aDeviceOnlyAPersonRemovedChoseGoesWithThem() async throws {
        // Arrange: Sam's interface alone, the headphones Alex's too
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.chooseSoundDevice(Self.interface, as: .input, of: sam, at: Self.monday)
        try journal.chooseSoundDevice(Self.headphones, as: .output, of: sam, at: Self.monday)
        try journal.chooseSoundDevice(Self.headphones, as: .output, of: alex, at: Self.monday)

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert
        #expect(try journal.rowCounts()["SoundDeviceRecord"] == 1)
        #expect(try journal.preferences(of: alex).outputDevice == Self.headphones)
        #expect(try journal.invariantViolations() == [])
    }

    /// A removal cut short once their preferences are gone leaves no
    /// device that no choice names, which the next open's rules would find
    /// before the removal carries on: the devices only the person chose go
    /// in the statement that deletes their preferences.
    @Test func aRemovalCutShortAfterThePreferencesLeavesNoDeviceThatNoChoiceNames()
        async throws
    {
        // Arrange: Sam's interface alone, the headphones Alex's too
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.chooseSoundDevice(Self.interface, as: .input, of: sam, at: Self.monday)
        try journal.chooseSoundDevice(Self.headphones, as: .output, of: sam, at: Self.monday)
        try journal.chooseSoundDevice(Self.headphones, as: .output, of: alex, at: Self.monday)
        try journal.beginRemoving(sam)

        // Act: cut short as the statement on preferences yields
        let removal = Task {
            try await journal.continueRemoval {
                guard try journal.rowCounts()["PersonPreferences"] == 1 else { return }
                withUnsafeCurrentTask { $0?.cancel() }
            }
        }
        try await removal.value

        // Assert
        #expect(try journal.rowCounts()["Person"] == 2, "cut short, Sam not yet gone")
        #expect(try journal.openingInvariantViolations() == [])
        #expect(try journal.rowCounts()["SoundDeviceRecord"] == 1)
    }
}
