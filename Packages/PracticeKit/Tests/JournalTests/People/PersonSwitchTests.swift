import Foundation
import Journal
import Testing

/// A switch of who's practicing, made as one step: stopping, saving,
/// closing, then building for the person chosen.
struct PersonSwitchTests {
    private let alex = UUID()
    private let sam = UUID()

    @Test func aChoiceStopsEverythingFirst() throws {
        // Arrange
        var people = PersonSwitch(practicing: alex)

        // Act
        try people.choose(sam, sessionOpen: false)

        // Assert
        #expect(people == .switching(from: alex, to: sam, at: .stopping))
    }

    @Test func aSwitchSavesClosesAndBuildsInTurnThenTheChosenPractices() throws {
        // Arrange
        var people = PersonSwitch(practicing: alex)
        try people.choose(sam, sessionOpen: false)

        // Act: stopped
        try people.stopped()

        // Assert: saving
        #expect(people == .switching(from: alex, to: sam, at: .saving))

        // Act: saved
        try people.saved()

        // Assert: closing
        #expect(people == .switching(from: alex, to: sam, at: .closing))

        // Act: closed
        try people.closed()

        // Assert: building
        #expect(people == .switching(from: alex, to: sam, at: .building))

        // Act: built
        try people.built()

        // Assert: Sam practices
        #expect(people == .idle(practicing: sam))
    }

    @Test func thePersonSwitchedFromPracticesWhileTheirThingsStopSaveAndClose() throws {
        // Arrange
        var people = PersonSwitch(practicing: alex)

        // Act
        try people.choose(sam, sessionOpen: false)
        try people.stopped()
        try people.saved()

        // Assert
        #expect(people.practicing == alex)
        #expect(people.isSwitching)
    }

    @Test func theChosenPracticesAsEverythingIsBuiltForThem() throws {
        // Arrange
        var people = PersonSwitch(practicing: alex)
        try people.choose(sam, sessionOpen: false)
        try people.stopped()
        try people.saved()

        // Act
        try people.closed()

        // Assert
        #expect(people.practicing == sam)
        #expect(people.isSwitching)
    }

    @Test func someoneCanBeChosenWhenNobodyPractices() throws {
        // Arrange
        var people = PersonSwitch(practicing: nil)

        // Act
        try people.choose(sam, sessionOpen: false)

        // Assert
        #expect(people == .switching(from: nil, to: sam, at: .stopping))
    }

    @Test func aChoiceWhileASessionIsOpenIsRefused() {
        // Arrange
        var people = PersonSwitch(practicing: alex)

        // Act & Assert
        #expect(throws: PersonSwitch.Refusal.sessionOpen) {
            try people.choose(sam, sessionOpen: true)
        }
        #expect(people == .idle(practicing: alex))
    }

    @Test func choosingWhoIsPracticingIsRefused() {
        // Arrange
        var people = PersonSwitch(practicing: alex)

        // Act & Assert
        #expect(throws: PersonSwitch.Refusal.alreadyPracticing) {
            try people.choose(alex, sessionOpen: false)
        }
        #expect(people == .idle(practicing: alex))
    }

    @Test func aChoiceWhileSwitchingIsRefused() throws {
        // Arrange
        var people = PersonSwitch(practicing: alex)
        try people.choose(sam, sessionOpen: false)

        // Act & Assert
        #expect(throws: PersonSwitch.Refusal.switchUnderWay) {
            try people.choose(alex, sessionOpen: false)
        }
        #expect(people == .switching(from: alex, to: sam, at: .stopping))
    }

    @Test(arguments: [
        PersonSwitch.Stage.saving, .closing, .building,
    ])
    func aStageSaidDoneOutOfTurnIsRefused(at stage: PersonSwitch.Stage) throws {
        // Arrange: at `stage`, then told the stopping is done again
        var people = PersonSwitch(practicing: alex)
        try people.choose(sam, sessionOpen: false)
        let order: [PersonSwitch.Stage] = [.stopping, .saving, .closing, .building]
        for done in order.prefix(while: { $0 != stage }) { try people.finish(done) }

        // Act & Assert
        #expect(throws: PersonSwitch.Refusal.outOfTurn) { try people.stopped() }
        #expect(people == .switching(from: alex, to: sam, at: stage))
    }

    @Test func aStageSaidDoneWithNoSwitchIsRefused() {
        // Arrange
        var people = PersonSwitch(practicing: alex)

        // Act & Assert
        #expect(throws: PersonSwitch.Refusal.outOfTurn) { try people.built() }
        #expect(people == .idle(practicing: alex))
    }
}

extension PersonSwitch {
    /// Says `stage` done, by its own transition.
    fileprivate mutating func finish(_ stage: Stage) throws(Refusal) {
        switch stage {
        case .stopping: try stopped()
        case .saving: try saved()
        case .closing: try closed()
        case .building: try built()
        }
    }
}
