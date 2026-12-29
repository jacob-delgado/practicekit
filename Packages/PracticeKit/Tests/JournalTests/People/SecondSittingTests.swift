import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import SwiftData
import Testing

/// A long day's second sitting, waiting with the person between their
/// sittings: kept for the day it is for, one at most, gone once started.
@MainActor
struct SecondSittingTests {
    private static let monday = DayNumber(
        Date(timeIntervalSince1970: 1_796_040_000), in: Calendar(identifier: .gregorian))
    private static var tuesday: DayNumber {
        DayNumber(kept: monday.rawValue + 1)
    }

    @Test func aSecondSittingKeptWaitsThatDay() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.keepSecondSitting(ofADayOf: 91, for: sam, on: Self.monday)

        // Assert
        #expect(sam.secondSitting(waitingOn: Self.monday) == 91)
    }

    @Test func noneWaitsOnAnotherDay() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.keepSecondSitting(ofADayOf: 91, for: sam, on: Self.monday)

        // Assert
        #expect(sam.secondSitting(waitingOn: Self.monday) == 91)
        #expect(sam.secondSitting(waitingOn: Self.tuesday) == nil)
    }

    @Test func anotherDaysSittingReplacesTheOneWaiting() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.keepSecondSitting(ofADayOf: 91, for: sam, on: Self.monday)

        // Act
        try journal.keepSecondSitting(ofADayOf: 120, for: sam, on: Self.tuesday)

        // Assert
        #expect(sam.secondSitting(waitingOn: Self.monday) == nil)
        #expect(sam.secondSitting(waitingOn: Self.tuesday) == 120)
    }

    @Test func forgettingItLeavesNoneAndAnotherPersonsWaiting() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        try journal.keepSecondSitting(ofADayOf: 91, for: sam, on: Self.monday)
        try journal.keepSecondSitting(ofADayOf: 100, for: ana, on: Self.monday)

        // Act
        try journal.forgetSecondSitting(of: sam)

        // Assert
        #expect(sam.secondSitting(waitingOn: Self.monday) == nil)
        #expect(ana.secondSitting(waitingOn: Self.monday) == 100)
        #expect(try journal.invariantViolations().isEmpty)
    }

    /// Kept in the journal, a sitting waits through a quit during the
    /// long break between the day's sittings.
    @Test func aSittingKeptWaitsInAJournalOpenedAfresh() throws {
        // Arrange
        let folder = try TemporaryFolder()
        do {
            let journal = try Journal(storage: .folder(folder.journal))
            let sam = try journal.addPerson(named: "Sam", role: .student)

            // Act
            try journal.keepSecondSitting(ofADayOf: 91, for: sam, on: Self.monday)
        }

        // Assert
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try #require(try journal.people().first)
        #expect(sam.secondSitting(waitingOn: Self.monday) == 91)
    }

    @Test func aDayWithoutItsMinutesBreaksItsFace() throws {
        // Arrange: Sam's sitting waiting, its minutes cleared from another
        // context, which no journal write would do
        let folder = try TemporaryFolder()
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.keepSecondSitting(ofADayOf: 91, for: sam, on: Self.monday)
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        let row = try #require(try other.fetch(FetchDescriptor<Person>()).first)
        row.setValue(forKey: \.secondSittingMinutes, to: nil)
        try other.save()

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == ["face Person.secondSitting"])
    }
}
