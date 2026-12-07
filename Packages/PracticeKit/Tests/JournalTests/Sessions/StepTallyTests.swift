import Foundation
import Journal
import Testing

@MainActor
struct StepTallyTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)  // 2026-12-07 00:00 UTC

    @Test(arguments: [
        (StepTally(clean: 4, missed: 1, cleanTempos: 80...88), "4 clean at 80–88 BPM, 1 missed"),
        (StepTally(clean: 3, missed: 0, cleanTempos: 88...88), "3 clean at 88 BPM, 0 missed"),
        (StepTally(clean: 0, missed: 2), "0 clean, 2 missed"),
        (
            StepTally(
                clean: 0, missed: 0,
                changes: [.init(change: "G→C", count: 18), .init(change: "G→C", count: 21)]),
            "G→C: 18 then 21 in a minute"
        ),
        (
            StepTally(
                clean: 2, missed: 1,
                changes: [.init(change: "G→C", count: 21), .init(change: "C→D", count: 15)]),
            "2 clean, 1 missed; G→C: 21 in a minute; C→D: 15 in a minute"
        ),
    ])
    func aTallyReadsAsALine(tally: StepTally, line: String) {
        // Act
        let said = tally.line

        // Assert
        #expect(said == line)
    }

    @Test func aStepWithNothingPlayedHasNoLine() {
        // Arrange
        let tally = StepTally(clean: 0, missed: 0)

        // Act
        let said = tally.line

        // Assert
        #expect(said == nil)
    }

    @Test func aStepTalliesItsRepsAfterTheColdRunAndTheChangesTimedInIt() throws {
        // Arrange: a cold run, clean reps at 80 and 88, a miss, and a
        // minute of changes, all in the step; another minute after it
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 10, songPath: "Song A", steps: [("chordChanges", 10)],
            at: Self.monday)
        let step = try #require(session.orderedSteps.first)
        try journal.enter(step, at: Self.monday)
        for (offset, rep) in [
            (true, 70, true), (false, 80, true), (false, 88, true), (false, 90, false),
        ]
        .enumerated() {
            try journal.recordRep(
                clean: rep.2, coldRun: rep.0, tempoBPM: rep.1, in: step,
                at: Self.monday + Double(offset + 1) * 30)
        }
        try journal.recordChanges(21, of: "G→C", in: "Song A", for: sam, at: Self.monday + 200)
        try journal.leave(step, at: Self.monday + 300)
        try journal.recordChanges(30, of: "G→C", in: "Song A", for: sam, at: Self.monday + 400)
        try journal.finish(session, at: Self.monday + 300, pausedSeconds: 0)

        // Act
        let tally = try journal.tally(of: step)

        // Assert
        #expect(
            tally
                == StepTally(
                    clean: 2, missed: 1, cleanTempos: 80...88,
                    changes: [.init(change: "G→C", count: 21)]))
    }

    @Test func aStepReturnedToCountsNoChangesTimedInTheStepBetween() throws {
        // Arrange: the song, then a minute of changes in the chord step,
        // then back to the song
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 10, songPath: "Song A",
            steps: [("song", 5), ("chordChanges", 5)], at: Self.monday)
        let (song, chords) = (session.orderedSteps[0], session.orderedSteps[1])
        try journal.enter(song, at: Self.monday)
        try journal.leave(song, at: Self.monday + 100)
        try journal.enter(chords, at: Self.monday + 100)
        try journal.recordChanges(21, of: "G→C", in: "Song A", for: sam, at: Self.monday + 180)
        try journal.leave(chords, at: Self.monday + 200)
        try journal.enter(song, at: Self.monday + 200)
        try journal.leave(song, at: Self.monday + 300)

        // Act
        let songTally = try journal.tally(of: song)
        let chordsTally = try journal.tally(of: chords)

        // Assert: the minute is the chord step's alone
        #expect(songTally.changes.isEmpty)
        #expect(chordsTally.changes == [.init(change: "G→C", count: 21)])
    }

    @Test func aChordStepReturnedToCountsNoMinuteTimedInALaterOne() throws {
        // Arrange: a long session's two chord steps, a minute timed in the
        // second, then back to the first and a minute there
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 40, songPath: "Song A",
            steps: [("chordChanges", 15), ("rest", 5), ("chordChanges", 15)], at: Self.monday)
        let (first, rest, second) = (
            session.orderedSteps[0], session.orderedSteps[1], session.orderedSteps[2]
        )
        try journal.enter(first, at: Self.monday)
        try journal.leave(first, at: Self.monday + 100)
        try journal.enter(rest, at: Self.monday + 100)
        try journal.leave(rest, at: Self.monday + 200)
        try journal.enter(second, at: Self.monday + 200)
        try journal.recordChanges(21, of: "G→C", in: "Song A", for: sam, at: Self.monday + 280)
        try journal.leave(second, at: Self.monday + 300)
        try journal.enter(first, at: Self.monday + 300)
        try journal.recordChanges(24, of: "G→C", in: "Song A", for: sam, at: Self.monday + 380)
        try journal.leave(first, at: Self.monday + 400)

        // Act
        let firstTally = try journal.tally(of: first)
        let secondTally = try journal.tally(of: second)

        // Assert: each minute counted once, in the step it was timed in
        #expect(firstTally.changes == [.init(change: "G→C", count: 24)])
        #expect(secondTally.changes == [.init(change: "G→C", count: 21)])
    }
}
