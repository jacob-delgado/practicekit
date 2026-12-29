import Journal
import Testing

/// Which journal a model of the person practicing's settings reads from
/// and keeps in, and whose they are: no one's until the switch builds for
/// someone, and nothing while no journal is open.
@MainActor
struct SettingsBindingTests {
    private let journal: Journal
    private let sam: Person
    private let alex: Person

    init() throws {
        journal = try Journal.inMemory()
        sam = try journal.addPerson(named: "Sam", role: .student)
        alex = try journal.addPerson(named: "Alex", role: .student)
    }

    /// Whose settings `binding` holds; nil for no one.
    private func practicing(_ binding: SettingsBinding<Void>) -> Person? {
        guard case .practicing(let person, _, _) = binding else { return nil }
        return person
    }

    @Test func aJournalBoundIsBuiltForWhoeverIsChosen() {
        // Arrange
        let bound = SettingsBinding<Void>.bound(journal, ())

        // Act
        let built = bound.building(toward: sam)

        // Assert
        #expect(practicing(built) === sam)
        #expect(!bound.canChange)
        #expect(built.canChange)
    }

    @Test func someoneElseChosenTakesTheirPlace() {
        // Arrange
        let samPractices = SettingsBinding<Void>.practicing(sam, journal, ())

        // Act
        let built = samPractices.building(toward: alex)

        // Assert
        #expect(practicing(built) === alex)
    }

    @Test func noOneChosenLeavesTheJournalBoundForNoOne() {
        // Arrange
        let samPractices = SettingsBinding<Void>.practicing(sam, journal, ())

        // Act
        let built = samPractices.building(toward: nil)

        // Assert
        guard case .bound(let bound, _) = built else {
            Issue.record("Built for no one, it is \(built)")
            return
        }
        #expect(bound === journal)
        #expect(!built.canChange)
    }

}
