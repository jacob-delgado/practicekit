import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song a session in these tests is on, and the one it reviews.
private let songA = SongID()
private let songB = SongID()

/// What a session's step keeps: the step of the method it played and
/// what it worked on.
@MainActor
struct SessionStepTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    /// A session on Song A of the steps `plans`.
    private static func session(_ plans: [SessionStep.Plan]) throws -> PracticeSession {
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        return try journal.startSession(for: sam, song: songA, steps: plans, at: noon)
    }

    @Test func eachStepKeepsTheStepOfTheMethodItPlayed() throws {
        // Arrange
        let plans = MethodStep.allCases.map { SessionStep.Plan(step: $0, minutes: 1) }

        // Act
        let session = try Self.session(plans)

        // Assert: a cold run is kept as one, and shown as a song step
        #expect(session.orderedSteps.map(\.step) == MethodStep.allCases)
        #expect(session.orderedSteps.map(\.kind) == MethodStep.allCases.map(\.kind))
    }

    @Test func eachStepKeepsWhatItWorksOn() throws {
        // Arrange
        let plans: [SessionStep.Plan] = [
            .init(step: .warmUp, minutes: 3, exerciseID: "fingerOrder-2-1-3-4"),
            .init(step: .coldRun, minutes: 2, item: .section(id: "verse-id"), sectionName: "Verse"),
            .init(step: .scaleFromMemory, minutes: 4, item: .scale(id: "5-major-3")),
            .init(step: .chordChanges, minutes: 3, item: .change(id: "G→C")),
            .init(step: .review, minutes: 5, item: .song(songB)),
            .init(step: .putBackTogether, minutes: 5, item: .song(songA)),
        ]

        // Act
        let steps = try Self.session(plans).orderedSteps

        // Assert
        #expect(steps.map(\.itemID) == ["fingerOrder-2-1-3-4", nil, "5-major-3", "G→C", nil, nil])
        #expect(steps[1].itemSectionName == "Verse")
        #expect(
            steps.map(\.item) == [
                nil, .section(id: "verse-id"), .scale(id: "5-major-3"), .change(id: "G→C"),
                .song(songB), .song(songA),
            ])
        #expect(steps.map(\.song) == [nil, songA, nil, nil, songB, songA])
    }

    @Test func anItemAStepCantWorkOnIsntKept() throws {
        // Arrange: a scale on the song step, a song on the scale step
        let plans: [SessionStep.Plan] = [
            .init(step: .song, minutes: 5, item: .scale(id: "5-major-3")),
            .init(step: .scale, minutes: 5, item: .song(songB)),
        ]

        // Act
        let steps = try Self.session(plans).orderedSteps

        // Assert: the song step plays the session's song
        #expect(steps.map(\.item) == [.song(songA), nil])
        #expect(steps.map(\.itemID) == [nil, nil])
    }

    @Test func aSessionIsPlannedForItsStepsMinutes() throws {
        // Act
        let session = try Self.session([
            .init(step: .tune, minutes: 2), .init(step: .song, minutes: 10),
            .init(step: .rest, minutes: 3),
        ])

        // Assert
        #expect(session.plannedMinutes == 15)
    }
}
