import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import SwiftData
import Testing
import Theory

/// Each person's preferences, kept in the journal: the defaults until
/// they change one, each change writing its field alone.
@MainActor
struct PersonPreferencesTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func someoneWhoChangedNothingHasTheDefaultsAndNothingIsKept() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let preferences = try journal.preferences(of: sam)

        // Assert
        #expect(preferences == Person.Preferences())
        #expect(try journal.rowCounts()["PersonPreferences"] == 0)
    }

    @Test func aChangeToOneLeavesEveryOtherAtItsDefault() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.updatePreferences(of: sam, at: Self.monday) { $0.playsStepChime = false }

        // Assert
        var expected = Person.Preferences()
        expected.playsStepChime = false
        #expect(try journal.preferences(of: sam) == expected)
        #expect(try journal.rowCounts()["PersonPreferences"] == 1)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func twoChangesToDifferentFieldsAreBothKept() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.updatePreferences(of: sam, at: Self.monday) { $0.guitarInput = .stereoPair }
        try journal.updatePreferences(of: sam, at: Self.monday) { $0.pitchOfAHertz = 442 }

        // Assert
        let preferences = try journal.preferences(of: sam)
        #expect(preferences.guitarInput == .stereoPair)
        #expect(preferences.pitchOfAHertz == 442)
    }

    @Test(arguments: [
        InputChannel.first, .single(3), .stereoPair,
    ])
    func everyGuitarInputReadsBackAsChosen(input: InputChannel) throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.updatePreferences(of: sam, at: Self.monday) { $0.guitarInput = input }

        // Assert
        #expect(try journal.preferences(of: sam).guitarInput == input)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func everyChoiceOfAPageReadsBack() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.updatePreferences(of: sam, at: Self.monday) {
            $0.appearance = .dark
            $0.theoryView = .modes
            $0.songVolume = 0.6
            $0.loopLeadInBar = true
            $0.loopRestSeconds = 2
            $0.showsLooper = true
            $0.rigControlsAsSliders = true
            $0.showsBlockKey = true
            $0.plansBreaks = false
            $0.opensOnTuner = false
        }

        // Assert
        let preferences = try journal.preferences(of: sam)
        #expect(preferences.appearance == .dark)
        #expect(preferences.theoryView == .modes)
        #expect(preferences.songVolume == 0.6)
        #expect(preferences.loopLeadInBar && preferences.showsLooper)
        #expect(preferences.loopRestSeconds == 2)
        #expect(preferences.rigControlsAsSliders && preferences.showsBlockKey)
        #expect(!preferences.plansBreaks && !preferences.opensOnTuner)
    }

    @Test func onePersonsPreferencesLeaveTheOthers() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)

        // Act
        try journal.updatePreferences(of: sam, at: Self.monday) { $0.showsLooper = true }

        // Assert
        #expect(try journal.preferences(of: sam).showsLooper)
        #expect(try journal.preferences(of: alex) == Person.Preferences())
    }

    @Test func aChangeForSomeoneBeingRemovedIsRefused() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        try journal.beginRemoving(sam)

        // Act & Assert
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.updatePreferences(of: sam, at: Self.monday) { $0.showsLooper = true }
        }
    }

    @Test func aGuitarInputOfNoIndexBreaksItsFace() throws {
        // Arrange: Sam's input 2, its index cleared from another context,
        // which no journal write would do
        let folder = try TemporaryFolder()
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.updatePreferences(of: sam, at: Self.monday) { $0.guitarInput = .single(1) }
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        let row = try #require(try other.fetch(FetchDescriptor<PersonPreferences>()).first)
        row.setValue(forKey: \.guitarInputIndex, to: nil)
        try other.save()

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == ["face PersonPreferences.guitarInput"])
    }
}
