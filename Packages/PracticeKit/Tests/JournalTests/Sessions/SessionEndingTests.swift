import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct SessionEndingTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    private static func session(
        _ journal: Journal, for person: Person, steps: [SessionStep.Plan]? = nil,
        at date: Date = noon
    ) throws -> PracticeSession {
        try journal.startSession(
            for: person, plannedMinutes: 10, songPath: nil,
            steps: steps ?? [.init(kind: "warmUp", minutes: 4), .init(kind: "scale", minutes: 6)],
            at: date)
    }

    @Test func endingKeepsHowItEndedAndOnlyTheStepTimesKnown() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, for: sam)

        // Act: stopped in the second step, which isn't paced
        try journal.end(
            session, as: .stopped, at: Self.noon + 300, pausedSeconds: 20,
            stepSeconds: [250, nil])

        // Assert
        #expect(session.endedAt == Self.noon + 300)
        #expect(session.pausedSeconds == 20)
        #expect(try journal.endings(of: [session]) == [session.id: .stopped])
        #expect(try journal.stepTimes(for: sam).map(\.order) == [0])
    }

    @Test func aSessionWithNoEndingRecordFinished() throws {
        // Arrange: ended the old way, as before version 13 kept endings
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, for: sam)
        session.endedAt = Self.noon + 600

        // Act & Assert
        #expect(try journal.endings(of: [session]) == [session.id: .finished])
    }

    @Test func finishingKeepsStepTimesAlreadyRecorded() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, for: sam)
        try journal.end(
            session, as: .stopped, at: Self.noon + 500, pausedSeconds: 0,
            stepSeconds: [200, 300])

        // Act
        try journal.finish(session, at: Self.noon + 600, pausedSeconds: 0)

        // Assert
        #expect(try journal.stepTimes(for: sam).count == 2)
        #expect(try journal.endings(of: [session]) == [session.id: .finished])
    }

    @Test func stepsWithATitleKeepWhatTheyWere() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let session = try Self.session(
            journal, for: sam,
            steps: [
                .init(kind: "tune", minutes: 1),
                .init(kind: "scale", minutes: 4, title: "F major, position 3", item: "F-major-3"),
            ])

        // Assert
        let details = try journal.details(of: session)
        #expect(details.keys.sorted() == [1])
        #expect(details[1]?.title == "F major, position 3")
        #expect(details[1]?.item == "F-major-3")
    }

    @Test func aStepWorkingOnSomethingElseKeepsWhatItBecame() throws {
        // Arrange: the scale step planned as F major
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(
            journal, for: sam,
            steps: [
                .init(kind: "tune", minutes: 1),
                .init(kind: "scale", minutes: 4, title: "F major, position 3", item: "F-major-3"),
            ])

        // Act: changed in the step to D Dorian
        try journal.change(
            stepAt: 1, of: session, to: "D Dorian, position 1", item: "D-dorian-1")

        // Assert
        let details = try journal.details(of: session)
        #expect(details.keys.sorted() == [1])
        #expect(details[1]?.title == "D Dorian, position 1")
        #expect(details[1]?.item == "D-dorian-1")
    }

    @Test func aStepChangedAfterItsRunsKeepsBothOnNoOneItem() throws {
        // Arrange: F major's runs played in the scale step
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(
            journal, for: sam,
            steps: [
                .init(kind: "tune", minutes: 1),
                .init(kind: "scale", minutes: 4, title: "F major, position 3", item: "F-major-3"),
            ])
        let step = try #require(session.orderedSteps.last)
        try journal.recordRep(
            clean: true, coldRun: false, tempoBPM: 80, in: step, at: Self.noon + 120)

        // Act: changed in the step to D Dorian
        try journal.change(
            stepAt: 1, of: session, to: "D Dorian, position 1", item: "D-dorian-1")

        // Assert: F major's run isn't D Dorian's
        let details = try journal.details(of: session)
        #expect(details[1]?.title == "F major, position 3, then D Dorian, position 1")
        #expect(details[1]?.item == nil)
    }

    @Test func aStepPlannedWithoutATitleChangedAfterItsRunsIsOnNoOneItem() throws {
        // Arrange: runs of the path's scale, in a step planned without one
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, for: sam)
        let step = try #require(session.orderedSteps.last)
        try journal.recordRep(
            clean: true, coldRun: false, tempoBPM: 80, in: step, at: Self.noon + 120)

        // Act
        try journal.change(
            stepAt: 1, of: session, to: "D Dorian, position 1", item: "D-dorian-1")

        // Assert
        #expect(try journal.details(of: session)[1]?.item == nil)
    }

    @Test func aStepPlannedWithoutATitleKeepsTheOneItWasGiven() throws {
        // Arrange: a scale step whose kind said it all
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, for: sam)

        // Act
        try journal.change(
            stepAt: 1, of: session, to: "D Dorian, position 1", item: "D-dorian-1")

        // Assert
        #expect(try journal.details(of: session)[1]?.title == "D Dorian, position 1")
    }

    @Test func anUnfinishedSessionIsEndedAtItsLastActivityAsInterrupted() throws {
        // Arrange: a session left open with a rep at 7 minutes, and one
        // started after the cutoff, still running
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let left = try Self.session(journal, for: sam)
        let step = try #require(left.orderedSteps.first)
        try journal.enter(step, at: Self.noon + 60)
        try journal.recordRep(
            clean: true, coldRun: false, tempoBPM: nil, in: step, at: Self.noon + 420)
        let live = try Self.session(journal, for: sam, at: Self.noon + 3_600)

        // Act
        let ended = try journal.endUnfinishedSessions(startedBefore: Self.noon + 1_800)

        // Assert: what was practiced counts; nothing is paced
        #expect(ended == 1)
        #expect(left.endedAt == Self.noon + 420)
        #expect(try journal.endings(of: [left]) == [left.id: .interrupted])
        #expect(live.endedAt == nil)
        #expect(try journal.stepTimes(for: sam).isEmpty)
        #expect(
            try journal.sessions(for: sam, in: DateInterval(start: Self.noon, duration: 7_200))
                .count == 1)
    }

    @Test func anUnfinishedSessionDoesntCountItsSavedPausesAsPractice() throws {
        // Arrange: a rep at 5 minutes, an hour's pause saved on resuming,
        // and a rep at 66 minutes; then the app quit
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let left = try Self.session(journal, for: sam)
        let step = try #require(left.orderedSteps.first)
        try journal.enter(step, at: Self.noon)
        try journal.recordRep(
            clean: true, coldRun: false, tempoBPM: nil, in: step, at: Self.noon + 300)
        try journal.savePaused(left, seconds: 3_600)
        try journal.recordRep(
            clean: true, coldRun: false, tempoBPM: nil, in: step, at: Self.noon + 3_960)

        // Act
        try journal.endUnfinishedSessions(startedBefore: Self.noon + 7_200)

        // Assert: six minutes practiced, not 66
        #expect(left.practicedSeconds == 360)
    }

    @Test func endingsAndDetailsAreKeptInABackup() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(
            journal, for: sam, steps: [.init(kind: "scale", minutes: 5, title: "A minor")])
        try journal.end(
            session, as: .stopped, at: Self.noon + 120, pausedSeconds: 0, stepSeconds: [nil])
        let data = try JSONEncoder().encode(try journal.archive())

        // Act
        let restored = try Journal(url: nil)
        _ = try restored.restore(try JSONDecoder().decode(JournalArchive.self, from: data))

        // Assert
        let person = try #require(try restored.people().first { $0.id == sam.id })
        let back = try #require(
            try restored.sessions(for: person, in: DateInterval(start: Self.noon, duration: 600))
                .first)
        #expect(try restored.endings(of: [back]) == [back.id: .stopped])
        #expect(try restored.details(of: back)[0]?.title == "A minor")
    }

    @Test func aBackupFromBeforeVersion13StillRestores() throws {
        // Arrange: an archive with no endings or details
        let journal = try Journal(url: nil)
        _ = try journal.addPerson(named: "Sam", role: .student)
        let json = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(try journal.archive()))
        var old = try #require(json as? [String: Any])
        old["sessionEndings"] = nil
        old["stepDetails"] = nil

        // Act
        let archive = try JSONDecoder().decode(
            JournalArchive.self, from: JSONSerialization.data(withJSONObject: old))

        // Assert
        #expect(archive.sessionEndings.isEmpty)
        #expect(archive.stepDetails.isEmpty)
        #expect(try Journal(url: nil).restore(archive).records >= 1)
    }

    @Test func endingsAndDetailsGoWithThePerson() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        let session = try Self.session(
            journal, for: sam, steps: [.init(kind: "scale", minutes: 5, title: "A minor")])
        try journal.end(
            session, as: .finished, at: Self.noon + 300, pausedSeconds: 0, stepSeconds: [300])

        // Act
        try journal.remove(sam)

        // Assert
        let context = journal.container.mainContext
        #expect(try context.fetchCount(FetchDescriptor<SessionEnding>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<StepDetail>()) == 0)
    }

    @Test func aVersionTwelveJournalOpensAndItsSessionsFinished() throws {
        // Arrange: a store written by version 12, with an ended session
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "SessionEndingTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV12.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(
                    schema: schema, url: url, cloudKitDatabase: .none))
            let person = Person(name: "Sam", role: .student, color: "blue")
            container.mainContext.insert(person)
            let session = PracticeSession(
                person: person, plannedMinutes: 10, songPath: nil, startedAt: Self.noon)
            session.endedAt = Self.noon + 600
            container.mainContext.insert(session)
            try container.mainContext.save()
        }

        // Act
        let journal = try Journal(url: url)
        let sam = try #require(try journal.people().first)
        let sessions = try journal.sessions(
            for: sam, in: DateInterval(start: Self.noon, duration: 3_600))

        // Assert
        #expect(sessions.count == 1)
        #expect(try journal.endings(of: sessions).values.allSatisfy { $0 == .finished })
    }
}
