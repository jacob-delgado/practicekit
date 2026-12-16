import Foundation
import Journal
import Testing

/// A switch of who's practicing, made as one step: stopping, saving,
/// closing, then building for the person chosen.
@MainActor
struct PersonSwitchTests {
    private let alex: Person
    private let sam: Person

    init() throws {
        let journal = try Journal(storage: .inMemory)
        alex = try journal.addPerson(named: "Alex", role: .student)
        sam = try journal.addPerson(named: "Sam", role: .student)
    }

    @Test func aChoiceStopsEverythingFirst() throws {
        // Arrange
        var people = PersonSwitch(practicing: alex)

        // Act
        try people.choose(sam, heldBySession: false)

        // Assert
        #expect(people == .switching(from: alex, to: sam, at: .stopping))
    }

    @Test func aSwitchSavesClosesAndBuildsInTurnThenTheChosenPractices() throws {
        // Arrange
        var people = PersonSwitch(practicing: alex)
        try people.choose(sam, heldBySession: false)

        // Act: stopped
        people.advance()

        // Assert: saving
        #expect(people == .switching(from: alex, to: sam, at: .saving))

        // Act: saved
        people.advance()

        // Assert: closing
        #expect(people == .switching(from: alex, to: sam, at: .closing))

        // Act: closed
        people.advance()

        // Assert: building
        #expect(people == .switching(from: alex, to: sam, at: .building))

        // Act: built
        people.advance()

        // Assert: Sam practices
        #expect(people == .idle(practicing: sam))
    }

    @Test func thePersonSwitchedFromPracticesWhileTheirThingsStopSaveAndClose() throws {
        // Arrange
        var people = PersonSwitch(practicing: alex)

        // Act
        try people.choose(sam, heldBySession: false)
        people.advance()
        people.advance()

        // Assert
        #expect(people.practicing == alex)
        #expect(people.chosen == sam)
    }

    @Test func theChosenPracticesAsEverythingIsBuiltForThem() throws {
        // Arrange
        var people = PersonSwitch(practicing: alex)
        try people.choose(sam, heldBySession: false)
        people.advance()
        people.advance()

        // Act
        people.advance()

        // Assert
        #expect(people.practicing == sam)
    }

    @Test func someoneCanBeChosenWhenNobodyPractices() throws {
        // Arrange
        var people = PersonSwitch(practicing: nil)

        // Act
        try people.choose(sam, heldBySession: false)

        // Assert
        #expect(people == .switching(from: nil, to: sam, at: .stopping))
    }

    @Test func aChoiceWhileASessionHoldsWhoIsPracticingIsRefused() {
        // Arrange
        var people = PersonSwitch(practicing: alex)

        // Act & Assert
        #expect(throws: PersonSwitch.Refusal.heldBySession) {
            try people.choose(sam, heldBySession: true)
        }
        #expect(people == .idle(practicing: alex))
    }

    @Test func choosingWhoIsPracticingIsRefused() {
        // Arrange
        var people = PersonSwitch(practicing: alex)

        // Act & Assert
        #expect(throws: PersonSwitch.Refusal.alreadyPracticing) {
            try people.choose(alex, heldBySession: false)
        }
        #expect(people == .idle(practicing: alex))
    }

    @Test func aChoiceWhileSwitchingIsRefused() throws {
        // Arrange
        var people = PersonSwitch(practicing: alex)
        try people.choose(sam, heldBySession: false)

        // Act & Assert
        #expect(throws: PersonSwitch.Refusal.switchUnderWay) {
            try people.choose(alex, heldBySession: false)
        }
        #expect(people == .switching(from: alex, to: sam, at: .stopping))
    }

    @Test func advancingWithNoSwitchChangesNothing() {
        // Arrange
        var people = PersonSwitch(practicing: alex)

        // Act
        people.advance()

        // Assert
        #expect(people == .idle(practicing: alex))
    }
}
