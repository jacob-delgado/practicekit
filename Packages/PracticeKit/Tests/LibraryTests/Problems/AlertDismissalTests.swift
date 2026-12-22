import Foundation
import Library
import Testing

/// A problem an alert says, cleared as the alert is dismissed: only the
/// one it showed, as the alert hands its binding back after the button's
/// action has run, and Try Again's may have said another.
struct AlertDismissalTests {
    private struct Problem: Identifiable {
        let id = UUID()
    }

    @Test func dismissingClearsWhatTheAlertShowed() {
        // Arrange
        var problem: Problem? = Problem()
        let shown = problem?.id

        // Act
        problem.dismiss(shown)

        // Assert
        #expect(problem == nil)
    }

    /// Try Again failed again, as its button's action ran, before the
    /// alert that showed the first failure was dismissed.
    @Test func aProblemSaidSinceStays() {
        // Arrange
        var problem: Problem? = Problem()
        let shown = problem?.id
        let again = Problem()
        problem = again

        // Act
        problem.dismiss(shown)

        // Assert
        #expect(problem?.id == again.id)
    }
}
