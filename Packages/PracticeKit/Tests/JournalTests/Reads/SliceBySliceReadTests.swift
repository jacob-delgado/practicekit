import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// A person's sessions read a few at a time, as Progress reads its range's
/// (`Journal.readSliceBySlice`): each read once, in order, with the app
/// free between slices, and given up for a newer read or the person's
/// removal.
@MainActor
struct SliceBySliceReadTests {
    private static let start = Date(timeIntervalSince1970: 1_796_040_000)
    private static let day = 86_400.0
    private static let song = SongID()
    private static let end = start + 200 * day

    /// A session on the song at `date`: a cold run, then five clean reps
    /// at `bpm`.
    private static func practice(
        _ person: Person, at date: Date, bpm: Int, in journal: Journal
    ) throws {
        let session = try journal.startSession(
            for: person, song: song, steps: [(.song, 10)], at: date)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: false, coldRun: true, tempo: .song(atBPM: bpm - 10), in: step, at: date + 10)
        for rep in 1...5 {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: bpm), in: step,
                at: date + 10 + Double(rep))
        }
        try journal.finish(session, at: date + 600, pausedSeconds: 0)
    }

    /// A journal and the two people in it.
    private struct Practiced {
        let journal: Journal
        let sam: Person
        let alex: Person
    }

    /// A journal with Sam's practice on `days` days after the start, at a
    /// tempo rising by one a day, and Alex's on the first three.
    private static func journal(days: [Int] = [0, 35, 70]) throws -> Practiced {
        let journal = try Journal.uncheckedInMemory(knowing: Self.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for daysIn in days {
            try practice(sam, at: start + Double(daysIn) * day, bpm: 80 + daysIn, in: journal)
        }
        for daysIn in [0, 35, 70] {
            try practice(alex, at: start + Double(daysIn) * day, bpm: 100, in: journal)
        }
        return Practiced(journal: journal, sam: sam, alex: alex)
    }

    /// The days after the start of the sessions of `person` on the days
    /// of `span` read a slice at a time from `journal`, in the order read,
    /// with `sessionsRead` told after each slice.
    private static func daysRead(
        of person: Person, in journal: Journal,
        span: DateInterval = DateInterval(start: .distantPast, end: end),
        sessionsRead: (SessionsRead) -> Void = { _ in }
    ) async throws -> [Int] {
        var days: [Int] = []
        try await journal.readSliceBySlice(
            of: person, in: span, calendar: .current,
            each: { sessions in
                days += sessions.map {
                    Int(($0.startedAt.timeIntervalSince(start) / day).rounded())
                }
            },
            sessionsRead: sessionsRead)
        return days
    }

    @Test func aSliceAtATimeReadsEachSessionOnceOldestFirst() async throws {
        // Arrange: more of Sam's sessions than one slice reads
        let practiced = try Self.journal(days: Array(0..<40))
        var read: [SessionsRead] = []

        // Act
        let days = try await Self.daysRead(of: practiced.sam, in: practiced.journal) {
            read.append($0)
        }

        // Assert: Sam's forty sessions, oldest first, in more than one
        // slice
        #expect(days == Array(0..<40))
        #expect(read.count > 1)
        #expect(read.map(\.done) == read.map(\.done).sorted() && read.last?.done == 40)
        #expect(read.allSatisfy { $0.total == 40 })
    }

    /// Progress's 30 days: the sessions of the range's days alone, and
    /// what it counts toward them.
    @Test func aRangesReadHandsOnlyTheSessionsOfItsDays() async throws {
        // Arrange
        let practiced = try Self.journal(days: Array(0..<40))
        let thirtieth = Calendar.current.startOfDay(for: Self.start + 30 * Self.day)
        let range = DateInterval(start: thirtieth, end: Self.end)
        var read: [SessionsRead] = []

        // Act
        let days = try await Self.daysRead(of: practiced.sam, in: practiced.journal, span: range) {
            read.append($0)
        }

        // Assert
        #expect(days == Array(30..<40))
        #expect(read.last?.total == 10)
    }

    /// A read past every session kept: a cursor that lost its place.
    private struct ReadAgain: Error {}

    // A cursor that loses its place reads the same sessions again forever:
    // a read past the twenty kept stops it, where a time limit would count
    // every other test's turn between slices too.
    @Test func sessionsBegunAtOneMomentAreEachReadOnce() async throws {
        // Arrange: more sessions begun together than one slice reads
        let journal = try Journal.uncheckedInMemory(knowing: Self.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for _ in 0..<20 { try Self.practice(sam, at: Self.start, bpm: 80, in: journal) }
        var ids: [UUID] = []

        // Act
        try await journal.readSliceBySlice(
            of: sam, in: DateInterval(start: .distantPast, end: Self.end), calendar: .current,
            each: { sessions in
                ids += sessions.map(\.id)
                if ids.count > 20 { throw ReadAgain() }
            },
            sessionsRead: { _ in })

        // Assert
        #expect(ids.count == 20 && Set(ids).count == 20)
    }

    @Test func aSessionKeptBetweenSlicesIsReadWhenItsTurnComes() async throws {
        // Arrange
        let practiced = try Self.journal()
        let (journal, sam) = (practiced.journal, practiced.sam)

        // Act: a session kept later than those read, once the first slice
        // is read
        let days = try await Self.daysRead(of: sam, in: journal) { read in
            guard read.done == 3 else { return }
            #expect(throws: Never.self) {
                try Self.practice(sam, at: Self.start + 100 * Self.day, bpm: 95, in: journal)
            }
        }

        // Assert
        #expect(days == [0, 35, 70, 100])
    }

    /// Two windows on Progress for one person, as at a launch that
    /// restores both: neither's read ends the other's.
    @Test func twoReadsInFlightAtOnceBothFinish() async throws {
        // Arrange
        let practiced = try Self.journal(days: Array(0..<40))
        let (journal, sam) = (practiced.journal, practiced.sam)
        var other: Task<[Int], any Error>?

        // Act: a second read begins once the first has read a slice
        let days = try await Self.daysRead(of: sam, in: journal) { _ in
            guard other == nil else { return }
            other = Task { try await Self.daysRead(of: sam, in: journal) }
        }
        let otherDays = try await other?.value

        // Assert: each read whole
        #expect(days.count == 40)
        #expect(otherDays?.count == 40)
    }

    /// A screen's newer read cancels the task of its older one, which
    /// ends there.
    @Test func aReadWhoseTaskIsCancelledEnds() async throws {
        // Arrange
        let practiced = try Self.journal(days: Array(0..<40))
        let (journal, sam) = (practiced.journal, practiced.sam)
        let read = Task { try await Self.daysRead(of: sam, in: journal) }

        // Act
        read.cancel()

        // Assert
        await #expect(throws: CancellationError.self) { try await read.value }
    }

    @Test func aRemovalCarriedOnWithNobodyBeingRemovedLeavesTheReadAlone() async throws {
        // Arrange
        let practiced = try Self.journal(days: Array(0..<40))
        let (journal, sam) = (practiced.journal, practiced.sam)
        var removal: Task<Void, any Error>?

        // Act: a removal carried on once a slice is read, as each window
        // and Settings do as they open
        let days = try await Self.daysRead(of: sam, in: journal) { _ in
            guard removal == nil else { return }
            removal = Task { try await journal.continueRemoval() }
        }
        try await removal?.value

        // Assert: the read went on, whole
        #expect(days.count == 40)
    }

    /// `beginRemoving` ends the read of the person removed, at its next
    /// slice, before the removal deletes a row; the removal's own wait
    /// for the read to end is a second guard, which this doesn't tell
    /// apart.
    @Test func aRemovalBegunDuringTheReadEndsItBeforeDeletingAnything() async throws {
        // Arrange
        let practiced = try Self.journal()
        let (journal, sam) = (practiced.journal, practiced.sam)
        var slices = 0
        var removal: Task<Void, any Error>?

        // Act: Sam's removal begins once a slice of theirs is read
        await #expect(throws: CancellationError.self) {
            try await Self.daysRead(of: sam, in: journal) { _ in
                slices += 1
                guard removal == nil else { return }
                #expect(throws: Never.self) { try journal.beginRemoving(sam) }
                removal = Task { try await journal.continueRemoval() }
            }
        }
        try await removal?.value

        // Assert: one slice read, then the removal, which went through
        #expect(slices == 1)
        #expect(try journal.people().map(\.name) == ["Alex"])
        #expect(try journal.rowCounts()["PracticeSession"] == 3)
        let violations = try journal.invariantViolations()
        #expect(violations == [])
    }

    /// Another person's slices seek through their own person link and
    /// never reach the rows removed, so their read goes on while Alex's
    /// rows go.
    @Test func aRemovalOfSomeoneElseBegunDuringTheReadLeavesItAlone() async throws {
        // Arrange
        let practiced = try Self.journal(days: Array(0..<40))
        let (journal, sam, alex) = (practiced.journal, practiced.sam, practiced.alex)
        var removal: Task<Void, any Error>?

        // Act: Alex's removal begins, and is carried on, once a slice of
        // Sam's is read
        let days = try await Self.daysRead(of: sam, in: journal) { _ in
            guard removal == nil else { return }
            #expect(throws: Never.self) { try journal.beginRemoving(alex) }
            removal = Task { try await journal.continueRemoval() }
        }
        try await removal?.value

        // Assert: Sam's read whole, and Alex gone
        #expect(days.count == 40)
        #expect(try journal.people().map(\.name) == ["Sam"])
        #expect(try journal.rowCounts()["PracticeSession"] == 40)
        let violations = try journal.invariantViolations()
        #expect(violations == [])
    }

    /// A window opening carries on a removal begun before the read: it
    /// waits only for the reads of the person being removed.
    @Test func aRemovalOfSomeoneElseCarriedOnDuringTheReadLeavesItAlone() async throws {
        // Arrange: Alex's removal begun, not yet carried on
        let practiced = try Self.journal(days: Array(0..<40))
        let (journal, sam, alex) = (practiced.journal, practiced.sam, practiced.alex)
        try journal.beginRemoving(alex)
        var removal: Task<Void, any Error>?

        // Act: the removal carried on once a slice of Sam's is read
        let days = try await Self.daysRead(of: sam, in: journal) { _ in
            guard removal == nil else { return }
            removal = Task { try await journal.continueRemoval() }
        }
        try await removal?.value

        // Assert: Sam's read whole, and Alex gone
        #expect(days.count == 40)
        #expect(try journal.people().map(\.name) == ["Sam"])
        #expect(try journal.rowCounts()["PracticeSession"] == 40)
    }

    /// Both of a person's reads in flight end before their removal
    /// deletes a row.
    @Test func aRemovalEndsBothReadsInFlightBeforeDeletingAnything() async throws {
        // Arrange
        let practiced = try Self.journal(days: Array(0..<40))
        let (journal, sam) = (practiced.journal, practiced.sam)
        var other: Task<[Int], any Error>?
        var removal: Task<Void, any Error>?

        // Act: a second read begins once the first has read a slice, and
        // Sam's removal once it has read another
        await #expect(throws: CancellationError.self) {
            try await Self.daysRead(of: sam, in: journal) { _ in
                guard other != nil else {
                    other = Task { try await Self.daysRead(of: sam, in: journal) }
                    return
                }
                guard removal == nil else { return }
                #expect(throws: Never.self) { try journal.beginRemoving(sam) }
                removal = Task { try await journal.continueRemoval() }
            }
        }
        await #expect(throws: CancellationError.self) { try await other?.value }
        try await removal?.value

        // Assert: both ended, then the removal went through
        #expect(removal != nil)
        #expect(try journal.people().map(\.name) == ["Alex"])
        #expect(try journal.rowCounts()["PracticeSession"] == 3)
        let violations = try journal.invariantViolations()
        #expect(violations == [])
    }
}
