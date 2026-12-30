import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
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
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let week = DateInterval(start: Self.tuesdayNoon - 3 * 86_400, duration: 7 * 86_400)

        // Act
        try journal.setLessonDay(true, on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)
        try journal.setLessonDay(
            true, on: Self.tuesdayNoon + 3_600, for: sam, calendar: Self.calendar)
        let marked = try journal.lessonDays(for: sam, in: week, calendar: Self.calendar)
        try journal.setLessonDay(false, on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)

        // Assert
        #expect(marked == [Self.calendar.startOfDay(for: Self.tuesdayNoon)])
        #expect(try journal.lessonDays(for: sam, in: week, calendar: Self.calendar).isEmpty)
    }

    @Test func aLessonDayIsTheDayInTheCalendarsTimeZone() throws {
        // Arrange: 23:30 on Monday in UTC is Tuesday in Tokyo
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var tokyo = Calendar(identifier: .gregorian)
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo") ?? .gmt
        let lateMonday = Self.calendar.startOfDay(for: Self.tuesdayNoon) - 1_800

        // Act
        try journal.setLessonDay(true, on: lateMonday, for: sam, calendar: tokyo)

        // Assert
        let week = DateInterval(start: lateMonday - 3 * 86_400, duration: 7 * 86_400)
        #expect(
            try journal.lessonDays(for: sam, in: week, calendar: tokyo)
                == [tokyo.startOfDay(for: lateMonday)])
        #expect(try journal.lesson(on: lateMonday, for: sam, calendar: Self.calendar) == nil)
    }

    @Test func ratingALessonMarksTheDay() throws {
        // Arrange
        let journal = try Journal.inMemory()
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

    @Test func aLessonsNoteIsWrittenKeepingHowItFelt() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.rateLesson(
            on: Self.tuesdayNoon, for: sam, feeling: .tooEasy, note: "", calendar: Self.calendar)

        // Act
        try journal.setLessonNote(
            "Chorus at 80 BPM\nIntro riff", on: Self.tuesdayNoon + 3_600, for: sam,
            calendar: Self.calendar)

        // Assert
        let lesson = try journal.lesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)
        #expect(lesson?.note == "Chorus at 80 BPM\nIntro riff")
        #expect(lesson?.feeling == .tooEasy)
    }

    @Test func aNoteMarksNoLessonDay() throws {
        // Arrange: a day unmarked in another window as the note was typed
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let week = DateInterval(start: Self.tuesdayNoon - 3 * 86_400, duration: 7 * 86_400)

        // Act
        try journal.setLessonNote(
            "Chorus at 80 BPM", on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)

        // Assert
        #expect(try journal.lessonDays(for: sam, in: week, calendar: Self.calendar).isEmpty)
    }

    @Test func unmarkingALessonSaysWhatItRemoved() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.rateLesson(
            on: Self.tuesdayNoon, for: sam, feeling: .tooEasy, note: "Chorus at 80 BPM",
            calendar: Self.calendar)

        // Act
        let unmarked = try journal.unmarkLesson(
            on: Self.tuesdayNoon + 3_600, for: sam, calendar: Self.calendar)

        // Assert
        #expect(unmarked?.day == DayNumber(Self.tuesdayNoon, in: Self.calendar))
        #expect(unmarked?.feeling == .tooEasy)
        #expect(unmarked?.note == "Chorus at 80 BPM")
        #expect(try journal.lesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar) == nil)
    }

    @Test func unmarkingADayWithoutALessonRemovesNothing() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let unmarked = try journal.unmarkLesson(
            on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)

        // Assert
        #expect(unmarked == nil)
    }

    @Test func anUnmarkedLessonIsPutBackAsItWas() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.rateLesson(
            on: Self.tuesdayNoon, for: sam, feeling: .tooHard, note: "Intro riff",
            calendar: Self.calendar)
        let unmarked = try #require(
            try journal.unmarkLesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar))

        // Act
        let isPutBack = try journal.putBack(unmarked, for: sam)

        // Assert
        #expect(isPutBack)
        let lesson = try journal.lesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)
        #expect(lesson?.feeling == .tooHard)
        #expect(lesson?.note == "Intro riff")
    }

    @Test func aDayMarkedAgainKeepsWhatItHasNowOverAnUnmarkedLesson() throws {
        // Arrange: unmarked, then marked again and rated in another window
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.rateLesson(
            on: Self.tuesdayNoon, for: sam, feeling: .tooEasy, note: "Intro riff",
            calendar: Self.calendar)
        let unmarked = try #require(
            try journal.unmarkLesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar))
        try journal.rateLesson(
            on: Self.tuesdayNoon, for: sam, feeling: .aboutRight, note: "Chorus at 80 BPM",
            calendar: Self.calendar)

        // Act
        let isPutBack = try journal.putBack(unmarked, for: sam)

        // Assert
        #expect(!isPutBack)
        let lesson = try journal.lesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)
        #expect(lesson?.feeling == .aboutRight)
        #expect(lesson?.note == "Chorus at 80 BPM")
    }

    @Test func markingALessonDayAgainKeepsItsRatingAndNote() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.rateLesson(
            on: Self.tuesdayNoon, for: sam, feeling: .tooEasy, note: "Intro riff",
            calendar: Self.calendar)

        // Act
        let marked = try journal.markLesson(
            on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)

        // Assert
        #expect(marked == nil)
        let lesson = try journal.lesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)
        #expect(lesson?.feeling == .tooEasy)
        #expect(lesson?.note == "Intro riff")
    }

    @Test func aDayMarkedNowSaysSo() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let marked = try journal.markLesson(
            on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)

        // Assert: marked, not rated and with no note
        #expect(marked?.day == DayNumber(Self.tuesdayNoon, in: Self.calendar))
        #expect(marked?.feeling == nil)
        #expect(marked?.note.isEmpty == true)
        #expect(try journal.lesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar) != nil)
    }

    @Test func aLessonStillAsAChangeLeftItIsUnmarked() throws {
        // Arrange: marked, as Undo Mark Lesson Day finds it
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let marked = try #require(
            try journal.markLesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar))

        // Act
        let isUnmarked = try journal.unmarkLesson(marked, for: sam)

        // Assert
        #expect(isUnmarked)
        #expect(try journal.lesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar) == nil)
    }

    @Test func aLessonRatedSinceItWasMarkedIsKept() throws {
        // Arrange: marked, then rated and written about, here or in
        // another window, before Undo Mark Lesson Day
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let marked = try #require(
            try journal.markLesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar))
        try journal.rateLesson(
            on: Self.tuesdayNoon, for: sam, feeling: .tooHard, note: "Intro riff",
            calendar: Self.calendar)

        // Act
        let isUnmarked = try journal.unmarkLesson(marked, for: sam)

        // Assert
        #expect(!isUnmarked)
        let lesson = try journal.lesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)
        #expect(lesson?.feeling == .tooHard)
        #expect(lesson?.note == "Intro riff")
    }

    @Test func aLessonWrittenAboutSinceItWasPutBackIsKept() throws {
        // Arrange: unmarked, put back, then its note changed before Redo
        // Unmark Lesson Day
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.rateLesson(
            on: Self.tuesdayNoon, for: sam, feeling: .tooEasy, note: "Intro riff",
            calendar: Self.calendar)
        let unmarked = try #require(
            try journal.unmarkLesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar))
        try #require(try journal.putBack(unmarked, for: sam))
        try journal.setLessonNote(
            "Intro riff, then the chorus", on: Self.tuesdayNoon, for: sam,
            calendar: Self.calendar)

        // Act
        let isUnmarked = try journal.unmarkLesson(unmarked, for: sam)

        // Assert
        #expect(!isUnmarked)
        let lesson = try journal.lesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)
        #expect(lesson?.feeling == .tooEasy)
        #expect(lesson?.note == "Intro riff, then the chorus")
    }

    @Test func aLessonUnmarkedSinceIsntUnmarkedAgain() throws {
        // Arrange: marked, then unmarked in another window
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let marked = try #require(
            try journal.markLesson(on: Self.tuesdayNoon, for: sam, calendar: Self.calendar))
        try journal.setLessonDay(false, on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)

        // Act
        let isUnmarked = try journal.unmarkLesson(marked, for: sam)

        // Assert
        #expect(!isUnmarked)
    }

    @Test func lessonsComeOldestFirstWithHowEachFelt() throws {
        // Arrange: Thursday's rated, then Tuesday's marked
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let thursday = Self.tuesdayNoon + 2 * 86_400
        try journal.rateLesson(
            on: thursday, for: sam, feeling: .tooHard, note: "", calendar: Self.calendar)
        try journal.setLessonDay(true, on: Self.tuesdayNoon, for: sam, calendar: Self.calendar)
        let week = DateInterval(
            start: Self.calendar.startOfDay(for: Self.tuesdayNoon), duration: 7 * 86_400)

        // Act
        let lessons = try journal.lessons(for: sam, in: week, calendar: Self.calendar)

        // Assert
        #expect(
            lessons.map { $0.day } == [
                DayNumber(Self.tuesdayNoon, in: Self.calendar),
                DayNumber(thursday, in: Self.calendar),
            ])
        #expect(lessons.map(\.feeling) == [nil, .tooHard])
    }

    @Test func aWeekFromMiddayLeavesOutTheDayItStartsIn() throws {
        // Arrange: lessons on Tuesday and on the next Tuesday
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for date in [Self.tuesdayNoon, Self.tuesdayNoon + 7 * 86_400] {
            try journal.setLessonDay(true, on: date, for: sam, calendar: Self.calendar)
        }

        // Act: from Tuesday noon for a week
        let days = try journal.lessonDays(
            for: sam, in: DateInterval(start: Self.tuesdayNoon, duration: 7 * 86_400),
            calendar: Self.calendar)

        // Assert: the next Tuesday's begins within it; this one's didn't
        #expect(days == [Self.calendar.startOfDay(for: Self.tuesdayNoon + 7 * 86_400)])
    }

    @Test func aPersonsLessonDaysGoWithThem() async throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for person in [sam, alex] {
            try journal.setLessonDay(
                true, on: Self.tuesdayNoon, for: person, calendar: Self.calendar)
        }

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert
        #expect(try journal.rowCounts()["LessonDay"] == 1)
        #expect(try journal.lesson(on: Self.tuesdayNoon, for: alex, calendar: Self.calendar) != nil)
    }
}
