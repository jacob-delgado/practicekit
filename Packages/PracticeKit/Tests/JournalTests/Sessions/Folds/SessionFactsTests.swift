import Foundation
import Journal
import PracticeVocabulary
import Testing

/// A session's stored values, as the folds read them: copied as stored,
/// every decision about them left to a fold.
@MainActor
struct SessionFactsTests {
    /// 2026-12-07 09:00 UTC.
    private static let monday = Date(timeIntervalSince1970: 1_796_634_000)

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    @Test func aSpeedOfNoneReachesTheFoldAsStored() throws {
        // Arrange: a song step's rep kept at a speed of 0
        let song = SongID()
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: song, steps: [(.song, 10)], at: Self.monday)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(speed: 0), in: session.orderedSteps[0],
            at: Self.monday)

        // Act
        let facts = SessionFacts(session, calendar: Self.calendar)

        // Assert: as stored; the fold reads no speed
        let songRep = try #require(facts.steps.first?.reps.first)
        #expect(songRep.songSpeed == 0 && songRep.speed == nil)
        #expect(songRep.coverage == .song)
        #expect(songRep.day == Self.calendar.startOfDay(for: Self.monday))
    }

    @Test func theFactsHoldOnlyTheStepsThatPlayTheSessionsSong() throws {
        // Arrange: a session on a song with a rep in steps of every kind
        // that keeps one, and a session on no song
        let song = SongID()
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let kinds: [MethodStep] = [
            .hearIt, .coldRun, .song, .warmUp, .scale, .eyesClosed, .chordChanges,
            .partMissedMost, .putBackTogether,
        ]
        let onTheSong = try journal.startSession(
            for: sam, song: song, steps: kinds.map { ($0, 5) }, at: Self.monday)
        let onNoSong = try journal.startSession(
            for: sam, song: nil, steps: [(.scale, 5), (.song, 5)], at: Self.monday + 3_600)
        for (order, step) in (onTheSong.orderedSteps + onNoSong.orderedSteps).enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .unmeasured, in: step,
                at: Self.monday + Double(order))
        }

        // Act
        let facts = SessionFacts(onTheSong, calendar: Self.calendar)
        let noSong = SessionFacts(onNoSong, calendar: Self.calendar)

        // Assert: the song's own steps, with their reps; none of a session
        // on no song
        #expect(
            facts.steps.map(\.step) == [
                .coldRun, .song, .eyesClosed, .partMissedMost, .putBackTogether,
            ])
        #expect(facts.steps.map(\.reps.count) == [1, 1, 1, 1, 1])
        #expect(noSong.steps.isEmpty)
    }

    @Test func aRepThatDidNotSayCoversItsStepsPart() {
        // Arrange: a step on a part, one rep saying nothing, one a loop,
        // one a section kept without its section
        let part = SectionID()
        let other = SectionID()
        let reps = [
            RepFacts(isClean: true, playedAt: Self.monday, day: Self.monday),
            RepFacts(isClean: true, playedAt: Self.monday, day: Self.monday, coverage: .loop),
            RepFacts(isClean: true, playedAt: Self.monday, day: Self.monday, coverage: .section),
            RepFacts(
                isClean: true, playedAt: Self.monday, day: Self.monday, coverage: .section,
                coveredSection: other),
        ]
        let step = StepFacts(step: .partMissedMost, part: part, reps: reps)

        // Act
        let covered = reps.map(step.covered)

        // Assert
        #expect(covered == [.section(part), .loop, .loop, .section(other)])
    }

    /// Facts built by value hold whatever steps their builder chose: the
    /// folds keep only the steps that play the session's song, and none
    /// of a session on no song, as the journal's own copy would.
    @Test(arguments: [true, false])
    func theFoldsReadOnlyTheStepsThatPlayTheSessionsSong(onASong: Bool) {
        // Arrange: a review and a hear-it step, each a cold run of the
        // whole song and five clean runs at 0.8, on a song or on none
        let reps =
            [
                RepFacts(
                    songSpeed: 0.8, isClean: true, isColdRun: true, playedAt: Self.monday,
                    day: Self.monday)
            ]
            + (1...5).map { minute in
                RepFacts(
                    songSpeed: 0.8, isClean: true, playedAt: Self.monday + Double(minute) * 60,
                    day: Self.monday)
            }
        let facts = SessionFacts(
            id: UUID(), startedAt: Self.monday, song: onASong ? SongID() : nil,
            steps: [StepFacts(step: .review, reps: reps), StepFacts(step: .hearIt, reps: reps)])

        // Act
        let held = facts.heldSpeeds(inARow: 5)
        let clean = facts.cleanSpeeds
        let coldRuns = facts.wholeSongColdRuns
        let coldRunDays = facts.coldRunDays

        // Assert: none of another step's runs counts as the song's
        #expect(held.isEmpty)
        #expect(clean.isEmpty)
        #expect(coldRuns.isEmpty)
        #expect(coldRunDays.wholeSong.isEmpty && coldRunDays.aPart.isEmpty)
    }
}
