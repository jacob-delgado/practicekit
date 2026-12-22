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

    @Test func aSpeedOfNoneAndARepThatDidNotSayReachTheFoldAsStored() throws {
        // Arrange: a song step's rep kept at a speed of 0, and a scale
        // step's rep, which says nothing of the song
        let song = SongID()
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: song, steps: [(.song, 10), (.scale, 5)], at: Self.monday)
        let steps = session.orderedSteps
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(speed: 0), in: steps[0], at: Self.monday)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .metronome(bpm: 80), in: steps[1],
            at: Self.monday + 60)

        // Act
        let facts = SessionFacts(session, calendar: Self.calendar)

        // Assert: as stored; the fold reads no speed, and the step's part
        let songRep = try #require(facts.steps.first?.reps.first)
        let scaleRep = try #require(facts.steps.last?.reps.first)
        #expect(songRep.songSpeed == 0 && songRep.speed == nil)
        #expect(songRep.coverage == .song)
        #expect(songRep.day == Self.calendar.startOfDay(for: Self.monday))
        #expect(scaleRep.coverage == nil && scaleRep.metronomeBPM == 80)
        #expect(facts.steps.last?.covered(scaleRep) == .wholeSong)
        #expect(facts.steps.map(\.playsTheSessionsSong) == [true, false])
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
}
