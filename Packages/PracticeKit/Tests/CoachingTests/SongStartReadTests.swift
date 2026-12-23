import Coaching
import Foundation
import Journal
import Practice
import PracticeVocabulary
import Testing

/// What a session's start reads of its song from the day summaries, a few
/// rows: where it was left off, how far past full speed it is and the
/// cold run's day, and where a passing step's ladder goes, each as the
/// song's every session before says it. Seeded random practice of a
/// song and two of its parts over most of a year, with a break of more
/// than the recent days, read at points along it.
@MainActor
struct SongStartReadTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
    /// Friday, December 4, 2026, 00:00 UTC: the history's first day.
    private static let firstDay = Date(timeIntervalSince1970: 1_796_342_400)
    private static let fullSpeedBPM = 100
    /// The days read at, each at noon, some after a sitting that morning.
    private static let daysRead = [40, 95, 150, 200, 330]
    private static let passedBPMs = [60, 72, 80, 88, 95, 99, 100, 104]

    @Test(arguments: [UInt64(1), 2, 3])
    func theStartAndALadderReadWhatEverySessionBeforeSays(seed: UInt64) throws {
        // Arrange
        var history = try History(seed: seed)

        for day in Self.daysRead {
            try history.practice(through: day)
            let today = Self.day(day) + 12 * 3_600

            // Act: the start's read
            let read = SongPracticed(
                try history.journal.songHistory(
                    of: history.song, for: history.person, asOf: today,
                    coldRunDaysToPass: PracticeRules().coldRunDaysToPass,
                    calendar: Self.calendar))

            // Assert: as every session before says
            let shipped = history.shippedPracticed()
            #expect(
                read.leftOff(on: today, calendar: Self.calendar)
                    == shipped.leftOff(on: today, calendar: Self.calendar), "day \(day)")
            #expect(
                read.coldRunLeftOff(
                    fullSpeedBPM: Self.fullSpeedBPM, on: today, calendar: Self.calendar)
                    == shipped.coldRunLeftOff(
                        fullSpeedBPM: Self.fullSpeedBPM, on: today, calendar: Self.calendar),
                "day \(day)")
            #expect(Self.stage(of: read) == Self.stage(of: shipped), "day \(day)")
            #expect(Self.coldRunDay(of: read) == Self.coldRunDay(of: shipped), "day \(day)")

            // Act: each ladder's read, as a step passes today
            let ladders = try history.ladders(passing: Self.passedBPMs, on: Self.day(day))

            // Assert: as every day before says
            for ladder in ladders {
                #expect(ladder.read == ladder.shipped, "day \(day), \(ladder.said)")
            }
        }
    }

    private static func day(_ number: Int) -> Date {
        firstDay + Double(number) * 86_400
    }

    private static func stage(of song: SongPracticed) -> FullSpeedStage {
        FullSpeedStage(
            held: song.held, coldRuns: song.coldRuns, fullSpeedBPM: fullSpeedBPM,
            coldRunDaysNeeded: PracticeRules().coldRunDaysToPass)
    }

    private static func coldRunDay(of song: SongPracticed) -> ColdRunDay? {
        ColdRunDay(
            held: song.held, coldRuns: song.coldRuns, fullSpeedBPM: fullSpeedBPM,
            needed: PracticeRules().coldRunDaysToPass)
    }

    /// A person's practice of one song, written at random through the
    /// journal's own writes, a sitting on about half the days, slower
    /// early and faster later, with no practice from day 210 to 329: a
    /// cold run of the whole song (at full speed or near, the guitar
    /// heard or off, Key moved now and then), then runs of the song, its
    /// verse or its chorus, mostly clean.
    @MainActor
    private struct History {
        let journal: Journal
        let person: Person
        let song = SongID()
        let lines: [TempoLine]
        private let parts: [SongSection]
        private var generator: SeededGenerator
        private var sessions: [PracticeSession] = []
        private var nextDay = 0

        init(seed: UInt64) throws {
            generator = SeededGenerator(seed: seed)
            journal = try Journal(storage: .inMemory)
            try journal.begin(
                FoundSong(
                    id: song, title: "Harbor Road", recordingSeconds: 180, stemsID: UUID(),
                    foundTempoBPM: Double(SongStartReadTests.fullSpeedBPM)))
            try journal.finish(song)
            parts = [
                SongSection(name: "Verse", start: 10, end: 30),
                SongSection(name: "Chorus", start: 30, end: 50),
            ]
            var sections = try journal.sections(of: song)
            for part in parts { sections.add(part) }
            try journal.setSections(sections, of: song)
            person = try journal.addPerson(named: "Ana", role: .student)
            let song = song
            lines =
                [TempoLine(song: song, sectionID: nil)]
                + parts.map { TempoLine(song: song, sectionID: $0.id) }
        }

        /// Practices each day before `day`, and the morning of `day` now
        /// and then.
        mutating func practice(through day: Int) throws {
            while nextDay < day {
                if !(210..<330).contains(nextDay), chance(0.4) {
                    try sitting(on: nextDay, at: 18)
                }
                nextDay += 1
            }
            if chance(0.5) { try sitting(on: day, at: 8) }
        }

        /// The ladder of a step passing on `today` at each of
        /// `passedBPMs` on each line, by two and by three days to a step
        /// up: as read from the day summaries, as every day before says,
        /// and which it is.
        func ladders(
            passing passedBPMs: [Int], on today: Date
        ) throws -> [LadderRead] {
            let everyDay = shippedLines()
            var ladders: [LadderRead] = []
            for line in lines {
                let before = everyDay.days(of: line).filter { $0.day < today }
                for passedBPM in passedBPMs {
                    for daysToTempoUp in [2, 3] {
                        var rules = PracticeRules()
                        rules.daysToTempoUp = daysToTempoUp
                        let earlier = try journal.earlierDays(
                            of: line, for: person,
                            before: DayNumber(today, in: SongStartReadTests.calendar),
                            passedAtBPM: passedBPM, passesCounted: daysToTempoUp - 1,
                            calendar: SongStartReadTests.calendar)
                        ladders.append(
                            LadderRead(
                                read: Self.ladder(
                                    passedBPM, from: earlier, today: today, rules: rules),
                                shipped: Self.ladder(
                                    passedBPM, from: before, today: today, rules: rules),
                                said: "\(line.sectionID == nil ? "song" : "part"), "
                                    + "\(passedBPM) BPM, \(daysToTempoUp) days"))
                    }
                }
            }
            return ladders
        }

        typealias Ladder = PracticeProgress.TempoLadder

        /// A step's ladder as read from the day summaries, as every day
        /// before says it, and which it is.
        struct LadderRead {
            let read: Ladder
            let shipped: Ladder
            let said: String
        }

        private static func ladder(
            _ passedBPM: Int, from days: [DayTempo], today: Date, rules: PracticeRules
        ) -> Ladder {
            Ladder(
                passedBPM: passedBPM,
                earlierDays: days.map { Ladder.Day(day: $0.day, bpm: $0.bpm) },
                fullSpeedBPM: SongStartReadTests.fullSpeedBPM, today: today,
                calendar: SongStartReadTests.calendar, rules: rules)
        }

        /// What the song's every session before says.
        func shippedPracticed() -> SongPracticed {
            let lastPlayed = sessions.last { $0.songTempoBPM != nil }.flatMap { session in
                session.songTempoBPM.map {
                    DayTempo(day: session.day.start(in: SongStartReadTests.calendar), bpm: $0)
                }
            }
            return SongPracticed(
                held: shippedLines().songs[song] ?? [],
                coldRuns: journal.coldRuns(of: sessions, calendar: SongStartReadTests.calendar)[
                    song] ?? [],
                lastPlayed: lastPlayed)
        }

        /// The song's lines, as its every session says them.
        func shippedLines() -> HeldTempoLines {
            journal.heldTempoLines(
                of: sessions, inARow: PracticeMethod.cleanInARow,
                calendar: SongStartReadTests.calendar)
        }

        private mutating func sitting(on day: Int, at hour: Int) throws {
            let start = SongStartReadTests.day(day) + Double(hour) * 3_600
            let session = try journal.startSession(
                for: person, song: song, steps: [(.coldRun, 2), (.song, 20)], at: start,
                calendar: SongStartReadTests.calendar)
            let (cold, runs) = (session.orderedSteps[0], session.orderedSteps[1])
            try journal.recordRep(
                clean: chance(0.7), coldRun: true,
                tempo: .song(speed: pick([0.9, 0.97, 1, 1, 1.04])),
                guitar: chance(0.6) ? .silent : .heard,
                keyShiftSemitones: chance(0.15) ? 2 : 0, in: cold, at: start + 60)
            let pace = min(0.55 + 0.5 * Double(day) / 200, 1.04)
            for minute in 2..<Int.random(in: 8...12, using: &generator) {
                let part = chance(0.4) ? pick(parts) : nil
                let speed = (pace + Double(Int.random(in: -4...3, using: &generator)) / 100)
                try journal.recordRep(
                    clean: chance(0.85), coldRun: false, tempo: .song(speed: speed),
                    covering: part.map { .section(id: $0.id, name: $0.name) } ?? .wholeSong,
                    in: runs, at: start + Double(minute) * 60)
            }
            try journal.finish(session, at: start + 1_200, pausedSeconds: 0)
            sessions.append(session)
        }

        private mutating func chance(_ probability: Double) -> Bool {
            Double.random(in: 0..<1, using: &generator) < probability
        }

        private mutating func pick<Element>(_ elements: [Element]) -> Element {
            elements[Int.random(in: 0..<elements.count, using: &generator)]
        }
    }
}

/// SplitMix64: a seed replays the same numbers on every Mac and every
/// run, where the system's generator never does.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
