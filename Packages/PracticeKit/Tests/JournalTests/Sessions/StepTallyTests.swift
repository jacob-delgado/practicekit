import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

@MainActor
struct StepTallyTests {
    /// Friday, December 4, 2026, 00:00 UTC, which these tests call Monday.
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)

    /// A rep in the session's step at `step`.
    private struct Played {
        let step: Int
        let isColdRun: Bool
        let isClean: Bool
    }

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    @Test(arguments: [
        (StepTally(clean: 4, missed: 1, cleanTempos: 80...88), "4 clean at 80–88 BPM, 1 miss"),
        (StepTally(clean: 3, missed: 0, cleanTempos: 88...88), "3 clean at 88 BPM, 0 misses"),
        (StepTally(clean: 0, missed: 2), "0 clean, 2 misses"),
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
            "2 clean, 1 miss; G→C: 21 in a minute; C→D: 15 in a minute"
        ),
    ])
    func aTallyReadsAsALine(tally: StepTally, line: String) {
        // Act
        let said = tally.line

        // Assert
        #expect(said == line)
    }

    @Test(arguments: [
        (
            StepTally.FirstRun(isDaysColdRun: true, isClean: true),
            "cold run clean; 4 clean, 1 miss"
        ),
        (
            StepTally.FirstRun(isDaysColdRun: false, isClean: false),
            "first run not clean; 4 clean, 1 miss"
        ),
    ])
    func aSongStepsLineLeadsWithItsFirstRun(firstRun: StepTally.FirstRun, line: String) {
        // Arrange
        let tally = StepTally(clean: 4, missed: 1, firstRun: firstRun)

        // Act
        let said = tally.line

        // Assert
        #expect(said == line)
    }

    @Test func aLaterSittingsSongStepMarksItsFirstRun() throws {
        // Arrange: the day's cold run in the morning's sitting; the evening's
        // first run is a miss, then a clean rep
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let morning = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)],
            at: Self.monday + 8 * 3_600)
        let morningSong = try #require(morning.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: true, tempo: .song(atBPM: 80), in: morningSong,
            at: Self.monday + 8 * 3_600)
        let evening = try journal.startSession(
            for: sam, song: songA, steps: [(.warmUp, 5), (.song, 5)],
            at: Self.monday + 18 * 3_600)
        let eveningSong = try #require(evening.orderedSteps.last)
        for (offset, clean) in [false, true].enumerated() {
            try journal.recordRep(
                clean: clean, coldRun: false, tempo: .song(atBPM: 80), in: eveningSong,
                at: Self.monday + 18 * 3_600 + Double(offset + 1) * 30)
        }

        // Act
        let tallies = try [morningSong, eveningSong].map {
            try journal.tally(of: $0, calendar: Self.calendar)
        }

        // Assert: the first run counts as a rep, and is marked
        #expect(
            tallies.map(\.firstRun) == [
                StepTally.FirstRun(isDaysColdRun: true, isClean: true),
                StepTally.FirstRun(isDaysColdRun: false, isClean: false),
            ])
        #expect(tallies[1].line == "first run not clean; 1 clean at 80 BPM, 1 miss")
    }

    @Test func aSongStepInALaterStretchMarksItsFirstRunAndEyesClosedNone() throws {
        // Arrange: one session, the cold run in the first stretch's song
        // step; after a break, the song again (a miss, then clean), then
        // eyes closed
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA,
            steps: [(.song, 10), (.rest, 5), (.song, 10), (.eyesClosed, 5)],
            at: Self.monday + 9 * 3_600)
        let steps = session.orderedSteps
        let plays = [
            Played(step: 0, isColdRun: true, isClean: true),
            Played(step: 2, isColdRun: false, isClean: false),
            Played(step: 2, isColdRun: false, isClean: true),
            Played(step: 3, isColdRun: false, isClean: true),
        ]
        for (offset, play) in plays.enumerated() {
            try journal.recordRep(
                clean: play.isClean, coldRun: play.isColdRun, tempo: .song(atBPM: 80),
                in: steps[play.step],
                at: Self.monday + 9 * 3_600 + Double(offset + 1) * 60)
        }

        // Act
        let firstRuns = try steps.map {
            try journal.tally(of: $0, calendar: Self.calendar).firstRun
        }

        // Assert: the coach asked the later song step for its first run, and
        // eyes closed for none
        #expect(
            firstRuns == [
                StepTally.FirstRun(isDaysColdRun: true, isClean: true), nil,
                StepTally.FirstRun(isDaysColdRun: false, isClean: false), nil,
            ])
    }

    @Test func aStepsLineSaysWhatElseItsRunsWereOver() {
        // Arrange
        let tally = StepTally(
            clean: 4, missed: 1, cleanTempos: 80...88,
            passages: [
                .init(
                    over: .section("Chorus"), clean: 5, missed: 0, cleanTempos: 70...70, minutes: 8),
                .init(
                    over: .loop(62...68.5), clean: 5, missed: 1, cleanTempos: 70...72, minutes: 3),
                .init(over: .wholeSong, clean: 1, missed: 0, cleanTempos: nil, minutes: 0),
            ])

        // Act
        let said = tally.line

        // Assert
        #expect(
            said
                == "4 clean at 80–88 BPM, 1 miss; Chorus: 5 clean at 70 BPM, 0 misses, 8 min; loop 1:02–1:08: 5 clean at 70–72 BPM, 1 miss, 3 min; the whole song: 1 clean, 0 misses"
        )
    }

    @Test func aSongStepCountsItsOwnRunsApartFromALoopsWithTheLoopsMinutes() throws {
        // Arrange: two runs of the whole song, three over a loop four
        // minutes on, the whole song once more, then the loop again
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)],
            at: Self.monday)
        let step = try #require(session.orderedSteps.first)
        try journal.enter(step, at: Self.monday)
        let loop = RepLoop(seconds: 62...68, leeway: 2)
        let overTheLoop: Set<Double> = [180, 300, 360, 460]
        for (offset, bpm) in [
            (60.0, 80), (120, 80), (180, 70), (300, 70), (360, 72), (400, 82), (460, 74),
        ] {
            let over = overTheLoop.contains(offset) ? loop : nil
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: bpm),
                covering: over == nil ? .wholeSong : .loop, over: over, in: step,
                at: Self.monday + offset)
        }
        try journal.finish(session, at: Self.monday + 600, pausedSeconds: 0)

        // Act
        let tally = try journal.tally(of: step)

        // Assert: the song's three, and the loop's four over five minutes
        #expect(tally.clean == 3)
        #expect(tally.cleanTempos == 80...82)
        #expect(
            tally.passages == [
                .init(over: .loop(62...68), clean: 4, missed: 0, cleanTempos: 70...74, minutes: 5)
            ])
    }

    @Test func aPassagesMinutesLeaveOutABreakTakenOverIt() throws {
        // Arrange: a loop's runs a minute apart, then one after a 20-minute
        // break
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 30)],
            at: Self.monday)
        let step = try #require(session.orderedSteps.first)
        try journal.enter(step, at: Self.monday)
        let loop = RepLoop(seconds: 62...68, leeway: 2)
        for offset in [60.0, 120, 1320] {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: 70), covering: .loop, over: loop,
                in: step,
                at: Self.monday + offset)
        }
        try journal.finish(session, at: Self.monday + 1400, pausedSeconds: 0)

        // Act
        let tally = try journal.tally(of: step)

        // Assert: two minutes, and at most five for the run after the break
        #expect(tally.passages.map(\.minutes) == [7])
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
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.chordChanges, 10)],
            at: Self.monday)
        let step = try #require(session.orderedSteps.first)
        try journal.enter(step, at: Self.monday)
        for (offset, rep) in [
            (true, 70, true), (false, 80, true), (false, 88, true), (false, 90, false),
        ]
        .enumerated() {
            try journal.recordRep(
                clean: rep.2, coldRun: rep.0, tempo: .metronome(bpm: rep.1), in: step,
                at: Self.monday + Double(offset + 1) * 30)
        }
        try journal.recordChanges(21, of: "G→C", in: songA, for: sam, at: Self.monday + 200)
        try journal.leave(step, at: Self.monday + 300)
        try journal.recordChanges(30, of: "G→C", in: songA, for: sam, at: Self.monday + 400)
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
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA,
            steps: [(.song, 5), (.chordChanges, 5)], at: Self.monday)
        let (song, chords) = (session.orderedSteps[0], session.orderedSteps[1])
        try journal.enter(song, at: Self.monday)
        try journal.leave(song, at: Self.monday + 100)
        try journal.enter(chords, at: Self.monday + 100)
        try journal.recordChanges(21, of: "G→C", in: songA, for: sam, at: Self.monday + 180)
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
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA,
            steps: [(.chordChanges, 15), (.rest, 5), (.chordChanges, 15)], at: Self.monday)
        let (first, rest, second) = (
            session.orderedSteps[0], session.orderedSteps[1], session.orderedSteps[2]
        )
        try journal.enter(first, at: Self.monday)
        try journal.leave(first, at: Self.monday + 100)
        try journal.enter(rest, at: Self.monday + 100)
        try journal.leave(rest, at: Self.monday + 200)
        try journal.enter(second, at: Self.monday + 200)
        try journal.recordChanges(21, of: "G→C", in: songA, for: sam, at: Self.monday + 280)
        try journal.leave(second, at: Self.monday + 300)
        try journal.enter(first, at: Self.monday + 300)
        try journal.recordChanges(24, of: "G→C", in: songA, for: sam, at: Self.monday + 380)
        try journal.leave(first, at: Self.monday + 400)

        // Act
        let firstTally = try journal.tally(of: first)
        let secondTally = try journal.tally(of: second)

        // Assert: each minute counted once, in the step it was timed in
        #expect(firstTally.changes == [.init(change: "G→C", count: 24)])
        #expect(secondTally.changes == [.init(change: "G→C", count: 21)])
    }
}

/// A month's tallies, read a few sessions a part.
extension StepTallyTests {
    @Test func aMonthsTalliesAreItsSessionsStepsReadAfreshByID() throws {
        // Arrange: Sam's morning and evening sittings and Alex's, finished
        // in December, each a minute of changes in its chord step and runs
        // in its song step, the morning's first a cold run; a minute of
        // Sam's changes between sittings; Sam's session still running; and
        // one no longer kept
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        var finished: [PracticeSession] = []
        for (person, hour, changes) in [(sam, 8.0, 21), (alex, 9.0, 27), (sam, 18.0, 25)] {
            let start = Self.monday + hour * 3_600
            let session = try journal.startSession(
                for: person, song: songA, steps: [(.chordChanges, 5), (.song, 10)], at: start)
            let (chords, song) = (session.orderedSteps[0], session.orderedSteps[1])
            try journal.enter(chords, at: start)
            try journal.recordChanges(changes, of: "G→C", in: songA, for: person, at: start + 120)
            try journal.leave(chords, at: start + 300)
            try journal.enter(song, at: start + 300)
            for (offset, clean) in [true, false, true].enumerated() {
                try journal.recordRep(
                    clean: clean, coldRun: hour == 8 && offset == 0, tempo: .song(atBPM: 80),
                    in: song, at: start + 300 + Double(offset + 1) * 30)
            }
            try journal.leave(song, at: start + 900)
            try journal.finish(session, at: start + 900, pausedSeconds: 0)
            finished.append(session)
        }
        try journal.recordChanges(30, of: "G→C", in: songA, for: sam, at: Self.monday + 43_200)
        let running = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)], at: Self.monday + 20 * 3_600)
        let december = try #require(Self.calendar.dateInterval(of: .month, for: Self.monday))
        let ids = (finished + [running]).map(\.id) + [UUID()]

        // Act
        let tallies = try journal.tallies(
            ofSessions: ids, of: sam, in: december, calendar: Self.calendar)

        // Assert: Sam's two finished, each step as tallied alone: each
        // chord step its own minute, and the evening's first run after the
        // morning's cold run
        let (morning, evening) = (finished[0], finished[2])
        var each: [UUID: [Int: StepTally]] = [:]
        for session in [morning, evening] {
            for step in session.orderedSteps {
                each[session.id, default: [:]][step.order] = try journal.tally(
                    of: step, calendar: Self.calendar)
            }
        }
        #expect(tallies == each)
        let (chordStep, songStep) = (evening.orderedSteps[0].order, evening.orderedSteps[1].order)
        #expect(tallies[morning.id]?[chordStep]?.changes == [.init(change: "G→C", count: 21)])
        #expect(tallies[evening.id]?[chordStep]?.changes == [.init(change: "G→C", count: 25)])
        #expect(tallies[morning.id]?[songStep]?.firstRun?.isDaysColdRun == true)
        #expect(
            tallies[evening.id]?[songStep]?.firstRun
                == StepTally.FirstRun(isDaysColdRun: false, isClean: true))
    }
}
