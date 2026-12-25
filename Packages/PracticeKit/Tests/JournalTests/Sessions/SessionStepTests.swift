import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song a session in these tests is on, and the one it reviews.
private let songA = SongID()
private let songB = SongID()
/// Song A's verse.
private let verse = SongSection(name: "Verse", start: 0, end: 10)

/// What a session's step keeps: the step of the method it played and
/// what it worked on.
@MainActor
struct SessionStepTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    /// A session on Song A of the steps `plans`.
    private static func session(_ plans: [SessionStep.Plan]) throws -> PracticeSession {
        let journal = try Journal.inMemory(knowing: songA, songB)
        try journal.section(verse, of: songA)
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
            .init(step: .coldRun, minutes: 2, item: .section(id: verse.id)),
            .init(step: .scaleFromMemory, minutes: 4, item: .scale(id: "5-major-3")),
            .init(step: .chordChanges, minutes: 3, item: .change(id: "G→C")),
            .init(step: .review, minutes: 5, item: .song(songB)),
            .init(step: .putBackTogether, minutes: 5, item: .song(songA)),
        ]

        // Act
        let steps = try Self.session(plans).orderedSteps

        // Assert
        #expect(steps.map(\.itemID) == ["fingerOrder-2-1-3-4", nil, "5-major-3", "G→C", nil, nil])
        #expect(steps[1].part == verse)
        #expect(
            steps.map(\.item) == [
                nil, .section(id: verse.id), .scale(id: "5-major-3"), .change(id: "G→C"),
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

    @Test func aSessionIsPlannedForItsTimedStepsMinutes() throws {
        // Act
        let session = try Self.session([
            .init(step: .tune, minutes: 2), .init(step: .song, minutes: 10),
            .init(step: .rest, minutes: 3),
        ])

        // Assert: the song's and the break's, tuning left out
        #expect(session.plannedMinutes == 13)
    }

    @Test func aStepNamesItsPartAsThePartIsNamedNow() throws {
        // Arrange: a step on the verse, then the verse renamed
        let journal = try Journal.inMemory(knowing: songA)
        let id = try journal.section("Verse", of: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA,
            steps: [.init(step: .song, minutes: 5, item: .section(id: id))], at: Self.noon)
        var renamed = try #require(try journal.sections(of: songA).all.first)
        renamed.name = "Verse 1"

        // Act
        try journal.setSections(SongSections([renamed]), of: songA)

        // Assert
        #expect(session.orderedSteps.first?.part?.name == "Verse 1")
    }

    @Test func aPartOfAnotherSongIsRefused() throws {
        // Arrange: Song B's chorus
        let journal = try Journal.inMemory(knowing: songA, songB)
        let chorus = try journal.section("Chorus", of: songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act & Assert
        #expect(throws: Journal.Failure.sectionUnknown) {
            try journal.startSession(
                for: sam, song: songA,
                steps: [.init(step: .song, minutes: 5, item: .section(id: chorus))], at: Self.noon)
        }
    }
}

/// What a step's time is known to be, as the journal words a step with
/// nothing marked in it: paced where its session kept its time; else at
/// most its span from first start to last leaving, pauses and other
/// steps between its visits included; and unknown for the step a session
/// was on as the app crashed or was forced to quit.
@MainActor
struct SessionStepTimeTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    /// A session of `steps`, with its journal.
    private static func session(
        _ steps: [(step: MethodStep, minutes: Int)] = [(.hearIt, 2), (.song, 3)]
    ) throws -> (Journal, PracticeSession) {
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(for: sam, song: songA, steps: steps, at: noon)
        return (journal, session)
    }

    @Test func aStepPassedThroughTookAtMostItsSpan() throws {
        // Arrange: Hear it first left 3 seconds in, the song 4 seconds
        // after, each too short to pace
        let (journal, session) = try Self.session()
        let steps = session.orderedSteps
        try journal.enter(steps[0], at: Self.noon)
        try journal.leave(steps[0], at: Self.noon + 3)
        try journal.enter(steps[1], at: Self.noon + 3)
        try journal.leave(steps[1], at: Self.noon + 7)

        // Act
        try journal.end(
            session, as: .finished, at: Self.noon + 7,
            measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: [nil, nil]))

        // Assert
        #expect(steps.map(\.timeTaken) == [.atMost(3), .atMost(4)])
    }

    @Test func aStepStoppedAfterAPauseTookAtMostItsSpanPauseAndAll() throws {
        // Arrange: the song played 40 seconds, then paused 10 minutes, then
        // the session stopped, which leaves the step unpaced
        let (journal, session) = try Self.session([(.song, 5)])
        let song = session.orderedSteps[0]
        try journal.enter(song, at: Self.noon)
        try journal.leave(song, at: Self.noon + 640)

        // Act
        try journal.end(
            session, as: .stopped, at: Self.noon + 640,
            measured: .init(pausedSeconds: 600, tuningSeconds: 0, stepSeconds: [nil]))

        // Assert: an upper bound, not 640 seconds played
        #expect(song.timeTaken == .atMost(640))
    }

    @Test func aStepPassedThroughTwiceTookAtMostItsSpanTheStepBetweenIncluded() throws {
        // Arrange: the warm-up passed through, 6 minutes of the song, then
        // the warm-up passed through again on the way back
        let (journal, session) = try Self.session([(.warmUp, 2), (.song, 6)])
        let steps = session.orderedSteps
        try journal.enter(steps[0], at: Self.noon)
        try journal.leave(steps[0], at: Self.noon + 2)
        try journal.enter(steps[1], at: Self.noon + 2)
        try journal.leave(steps[1], at: Self.noon + 362)
        try journal.enter(steps[0], at: Self.noon + 362)
        try journal.leave(steps[0], at: Self.noon + 364)

        // Act
        try journal.end(
            session, as: .finished, at: Self.noon + 364,
            measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: [nil, 360]))

        // Assert: the warm-up's span holds the song's 6 minutes
        #expect(steps.map(\.timeTaken) == [.atMost(364), .paced(360)])
    }

    @Test func aStepComeBackToAndOnAsTheAppCrashedTookTimeUnknown() throws {
        // Arrange: the warm-up passed through, 2 minutes of the song, then
        // back to the warm-up, played unmarked until the app crashed
        let (journal, session) = try Self.session([(.warmUp, 2), (.song, 6)])
        let steps = session.orderedSteps
        try journal.enter(steps[0], at: Self.noon)
        try journal.leave(steps[0], at: Self.noon + 3)
        try journal.enter(steps[1], at: Self.noon + 3)
        try journal.leave(steps[1], at: Self.noon + 123)
        try journal.enter(steps[0], at: Self.noon + 123)

        // Act: ended at the next launch, at the warm-up's return
        try journal.endUnfinishedSessions(startedBefore: Self.noon + 3_600)

        // Assert: the warm-up's first leaving bounds none of it
        #expect(steps.map(\.timeTaken) == [.unknown, .atMost(120)])
    }

    @Test func aPacedStepTookItsPacedSecondsWithoutItsPauses() throws {
        // Arrange: Hear it first left 130 seconds in, 30 of them paused
        let (journal, session) = try Self.session()
        let hearIt = session.orderedSteps[0]
        try journal.enter(hearIt, at: Self.noon)
        try journal.leave(hearIt, at: Self.noon + 130)

        // Act
        try journal.end(
            session, as: .finished, at: Self.noon + 130,
            measured: .init(pausedSeconds: 30, tuningSeconds: 0, stepSeconds: [100, nil]))

        // Assert
        #expect(hearIt.timeTaken == .paced(100))
    }

    @Test func aStepNeverEnteredTookNone() throws {
        // Arrange
        let (journal, session) = try Self.session()

        // Act
        try journal.end(
            session, as: .finished, at: Self.noon + 10,
            measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: [nil, nil]))

        // Assert
        #expect(session.orderedSteps.map(\.timeTaken) == [.atMost(0), .atMost(0)])
    }

    @Test func theStepACrashedSessionWasOnTookTimeUnknown() throws {
        // Arrange: Hear it first passed through, then the song entered and
        // played unmarked until the app crashed, which keeps no sign of
        // how long
        let (journal, session) = try Self.session()
        let steps = session.orderedSteps
        try journal.enter(steps[0], at: Self.noon)
        try journal.leave(steps[0], at: Self.noon + 3)
        try journal.enter(steps[1], at: Self.noon + 3)

        // Act: ended at the next launch, at the song's entry
        try journal.endUnfinishedSessions(startedBefore: Self.noon + 3_600)

        // Assert: the song's span ends at its own start, the last thing
        // the session kept; Hear it first's, at its leaving
        #expect(steps.map(\.timeTaken) == [.atMost(3), .unknown])
    }
}
