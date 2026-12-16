import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct LessonDaysTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static let tuesdayNoon = Date(timeIntervalSince1970: 1_796_040_000)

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

    @Test func aPersonsLessonDaysGoWithThem() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for person in [sam, alex] {
            try journal.setLessonDay(
                true, on: Self.tuesdayNoon, for: person, calendar: Self.calendar)
        }

        // Act
        try journal.remove(sam)

        // Assert
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<LessonDay>()) == 1)
    }
}
