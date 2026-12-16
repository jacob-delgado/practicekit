import Foundation
import Journal
import PracticeVocabulary
import SwiftData
import Testing

/// The song "Song" names in these tests.
private let theSong = SongID()

@MainActor
struct LessonsAndRatingsTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static let tuesdayNoon = Date(timeIntervalSince1970: 1_796_040_000)

    private static func session(_ journal: Journal, _ person: Person) throws -> PracticeSession {
        try journal.startSession(
            for: person, plannedMinutes: 10, song: theSong, steps: [(.song, 10)],
            at: tuesdayNoon)
    }

    @Test func aDayIsMarkedAndUnmarkedAsALessonDay() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let week = DateInterval(start: Self.tuesdayNoon - 3 * 86_400, duration: 7 * 86_400)

        // Act
        try journal.setLessonDay(true, on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)
        try journal.setLessonDay(
            true, on: Self.tuesdayNoon + 3_600, for: sam, calendar: Self.calendar)
        let marked = try journal.lessonDays(for: sam, in: week)
        try journal.setLessonDay(false, on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)

        // Assert
        #expect(marked == [Self.calendar.startOfDay(for: Self.tuesdayNoon)])
        #expect(try journal.lessonDays(for: sam, in: week).isEmpty)
    }

    @Test func ratingALessonMarksTheDay() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.rateLesson(
            on: Self.tuesdayNoon, for: sam, feeling: .tooEasy, note: "Barre chords clicked",
            calendar: Self.calendar)

        // Assert
        let lesson = try journal.lesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)
        #expect(lesson?.feeling == .tooEasy)
        #expect(lesson?.note == "Barre chords clicked")
    }

    @Test func helpTakenIsKeptInOrderWithItsSession() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, sam)

        // Act
        try journal.recordHelpTaken(
            "Slow down 10 BPM.", in: session, for: sam, at: Self.tuesdayNoon)
        try journal.recordHelpTaken(
            "Make the loop smaller.", in: session, for: sam, at: Self.tuesdayNoon + 60)

        // Assert
        #expect(
            try journal.helpTaken(in: session) == ["Slow down 10 BPM.", "Make the loop smaller."])
    }

    @Test func helpTakenIsListedWithWhenForAPersonsDays() throws {
        // Arrange: Sam takes two suggestions; Alex one
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let session = try Self.session(journal, sam)
        try journal.recordHelpTaken(
            "Slow down 10 BPM.", in: session, for: sam, at: Self.tuesdayNoon)
        try journal.recordHelpTaken("Breathe.", in: session, for: sam, at: Self.tuesdayNoon + 60)
        try journal.recordHelpTaken(
            "Slow down.", in: try Self.session(journal, alex), for: alex, at: Self.tuesdayNoon)

        // Act
        let taken = try journal.helpTaken(
            for: sam, in: DateInterval(start: Self.tuesdayNoon - 1, duration: 3_600))

        // Assert: Sam's, oldest first, each with its time
        #expect(
            taken == [
                TakenHelp(suggestion: "Slow down 10 BPM.", at: Self.tuesdayNoon),
                TakenHelp(suggestion: "Breathe.", at: Self.tuesdayNoon + 60),
            ])
    }

    @Test func aSongsRatingInASessionCanBeChanged() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, sam)

        // Act
        try journal.rate(song: theSong, in: session, for: sam, feeling: .tooHard)
        try journal.rate(song: theSong, in: session, for: sam, feeling: .tooEasy)

        // Assert
        #expect(try journal.songRatings(in: session) == [theSong: .tooEasy])
    }

    @Test func everythingGoesWithThePerson() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        let session = try Self.session(journal, sam)
        try journal.setLessonDay(true, on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)
        try journal.recordHelpTaken("Slow down.", in: session, for: sam, at: Self.tuesdayNoon)
        try journal.recordHelpShown("Stuck", in: session, for: sam, at: Self.tuesdayNoon)
        try journal.rate(song: theSong, in: session, for: sam, feeling: .aboutRight)

        // Act
        try journal.remove(sam)

        // Assert
        let context = journal.container.mainContext
        #expect(try context.fetchCount(FetchDescriptor<LessonDay>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<HelpTaken>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<HelpShown>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<SongRating>()) == 0)
    }

}
