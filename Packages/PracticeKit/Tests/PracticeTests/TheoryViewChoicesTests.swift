import Foundation
import Practice
import Testing
import Theory

struct TheoryViewChoicesTests {
    private static func defaults() throws -> UserDefaults {
        let name = "TheoryViewChoicesTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test(arguments: TheoryLesson.Chapter.allCases)
    func aPersonWhoChoseNoViewOpensOnTheirLessonsChapter(path: TheoryLesson.Chapter) throws {
        // Arrange
        let choices = TheoryViewChoices(defaults: try Self.defaults())

        // Act
        let opening = choices.opening(for: UUID(), onPath: path)

        // Assert
        #expect(opening == path)
    }

    @Test func theViewChosenComesBackAfterARelaunch() throws {
        // Arrange: Modes chosen, then the app quit
        let defaults = try Self.defaults()
        let sam = UUID()
        TheoryViewChoices(defaults: defaults).keep(.modes, for: sam)

        // Act: the settings read again, with the path on Keys
        let opening = TheoryViewChoices(defaults: defaults).opening(for: sam, onPath: .keys)

        // Assert
        #expect(opening == .modes)
    }

    @Test func aPersonForgottenOpensOnTheirPathAgainAndOthersKeepTheirView() throws {
        // Arrange: Sam and Alex each chose Modes
        let choices = TheoryViewChoices(defaults: try Self.defaults())
        let (sam, alex) = (UUID(), UUID())
        choices.keep(.modes, for: sam)
        choices.keep(.modes, for: alex)

        // Act
        choices.forget(sam)

        // Assert
        #expect(choices.opening(for: sam, onPath: .keys) == .keys)
        #expect(choices.opening(for: alex, onPath: .keys) == .modes)
    }

    @Test func eachPersonKeepsTheirOwnView() throws {
        // Arrange
        let choices = TheoryViewChoices(defaults: try Self.defaults())
        let (sam, alex) = (UUID(), UUID())
        choices.keep(.modes, for: sam)

        // Act
        choices.keep(.keys, for: alex)

        // Assert
        #expect(choices.opening(for: sam, onPath: .keys) == .modes)
        #expect(choices.opening(for: alex, onPath: .modes) == .keys)
    }

    @Test func noOneOpensOnTheLessonsChapter() throws {
        // Arrange: no journal, so no one to keep a view for
        let choices = TheoryViewChoices(defaults: try Self.defaults())

        // Act
        let opening = choices.opening(for: nil, onPath: .modes)

        // Assert
        #expect(opening == .modes)
    }
}
