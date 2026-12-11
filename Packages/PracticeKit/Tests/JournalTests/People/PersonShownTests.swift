import Journal
import Testing

/// Whom a screen shows, which work Try Again redoes asks before it changes
/// the screen.
@MainActor
struct PersonShownTests {
    @Test func aScreenShowsThePersonItWasLastShowing() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var shown = PersonShown()

        // Act
        shown.person = sam

        // Assert
        #expect(shown.shows(sam))
    }

    @Test func aScreenMovedOnToSomeoneElseShowsTheFirstNoMore() throws {
        // Arrange: Sam's screen, whose work failed
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        var shown = PersonShown()
        shown.person = sam

        // Act: on to Alex before Try Again
        shown.person = alex

        // Assert: Sam's work saves for Sam, and leaves Alex's screen
        #expect(!shown.shows(sam))
        #expect(shown.shows(alex))
    }

    @Test func aScreenShowingNoOneShowsNobody() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var shown = PersonShown()
        shown.person = sam

        // Act: the person removed, the screen left empty
        shown.person = nil

        // Assert
        #expect(!shown.shows(sam))
    }
}
