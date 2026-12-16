import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct StepTimeTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func eachStepKeepsItsPlannedAndActualSeconds() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 5, songPath: nil, steps: [("tune", 2), ("song", 3)],
            at: Self.noon)

        // Act: tuning took 2:05, the song 2:40; ended twice, kept once
        for _ in 0..<2 {
            try journal.end(
                session, as: .finished, at: Self.noon + 285, pausedSeconds: 0,
                stepSeconds: [125, 160])
        }

        // Assert
        let times = try journal.stepTimes(for: sam)
        #expect(times.map(\.kind) == ["tune", "song"])
        #expect(times.map(\.plannedSeconds) == [120, 180])
        #expect(times.map(\.actualSeconds) == [125, 160])
    }

    @Test func stepTimesGoWithThePerson() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 2, songPath: nil, steps: [("tune", 2)], at: Self.noon)
        try journal.end(
            session, as: .finished, at: Self.noon + 100, pausedSeconds: 0, stepSeconds: [100])

        // Act
        try journal.remove(sam)

        // Assert
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<StepTime>()) == 0)
    }

    @Test func aVersionFourJournalOpensWithItsLessons() throws {
        // Arrange: a store written by version 4
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "StepTimeTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV4.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(
                    schema: schema, url: url, cloudKitDatabase: .none))
            let sam = Person(name: "Sam", role: .student, color: "blue")
            container.mainContext.insert(sam)
            container.mainContext.insert(
                LessonDay(personID: sam.id, day: Calendar.current.startOfDay(for: Self.noon)))
            try container.mainContext.save()
        }

        // Act
        let journal = try Journal(url: url)
        let sam = try #require(try journal.people().first)

        // Assert
        #expect(try journal.lesson(on: Self.noon, for: sam) != nil)
        #expect(try journal.stepTimes(for: sam).isEmpty)
    }
}
