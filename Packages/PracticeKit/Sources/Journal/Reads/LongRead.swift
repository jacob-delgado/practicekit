import Foundation

/// How far a long read has come, by the sessions read.
public struct SessionsRead: Equatable, Sendable {
    /// The sessions read so far.
    public let done: Int
    /// Every session it reads, as far as it knows: one finished while it
    /// reads adds to it.
    public let total: Int
    /// The first day of the month the last session read began in.
    public let month: Date

    /// `done` sessions of `total` read, the last of them begun in the
    /// month beginning on `month`.
    public init(done: Int, total: Int, month: Date) {
        self.done = done
        self.total = total
        self.month = month
    }
}

/// A long read in flight, of one person's rows: their removal cancels it,
/// then waits for its end. Its own task's cancellation ends it too, as a
/// screen's newer read cancels its older one.
@MainActor
final class LongRead {
    /// Whose rows it reads, by ``Person/id``.
    let person: UUID
    private(set) var isCancelled = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    /// A read of the rows of the person with the ID `person`.
    init(of person: UUID) {
        self.person = person
    }

    /// Asks the read to stop before its next slice.
    func cancel() {
        isCancelled = true
    }

    /// Throws `CancellationError` once the read, or its task, is
    /// cancelled: between slices, before the next.
    func checkCancellation() throws {
        if isCancelled { throw CancellationError() }
        try Task.checkCancellation()
    }

    /// Lets go of everyone waiting for its end.
    func end() {
        for waiter in waiting { waiter.resume() }
        waiting = []
    }

    /// Returns once ``end()`` has run.
    func ended() async {
        await withCheckedContinuation { waiting.append($0) }
    }
}

/// How many sessions a slice reads: as many as fit in about
/// ``SliceSize/aim`` on this Mac, by how long the last slice took, since
/// sessions differ in their reps and Macs in their speed.
struct SliceSize {
    /// The main actor's longest wait on a slice it aims for, under the
    /// 30–40 ms a slice the read was measured to need (the Journal guide,
    /// *A read too long for one turn*).
    static let aim = Duration.milliseconds(25)
    private static let most = 64

    private(set) var sessions: Int

    /// A size starting at `sessions`: a long read's 8, a rebuild's fewer,
    /// as its first slice reads a file that may be cold.
    init(sessions: Int = 8) {
        self.sessions = sessions
    }

    /// Sizes the next slice by how long one of the size now took.
    mutating func adjust(took: Duration) {
        guard took > .zero else {
            sessions = min(sessions * 2, Self.most)
            return
        }
        let fitting = Double(sessions) * (Self.aim / took)
        sessions = min(max(Int(fitting), 1), Self.most)
    }
}

/// The days a slice of a long read by day spans, sized by how long the
/// last slice took, aiming at ``SliceSize/aim``, as days differ in their
/// rows and Macs in their speed.
struct DaySpan {
    private static let longest = 4_096

    /// The days the next slice spans: few to start, as the file may be
    /// cold.
    private(set) var days: Int

    /// Sizes the next slice by how long one of the span now took.
    mutating func adjust(took: Duration) {
        guard took > .zero else {
            days = min(days * 2, Self.longest)
            return
        }
        days = min(max(Int(Double(days) * (SliceSize.aim / took)), 1), Self.longest)
    }
}

/// Where a long read by day slices: a day's raw number, or a moment.
protocol DaySliceBound: Comparable {
    /// The bound `days` whole days on.
    func advanced(byDays days: Int) -> Self
}

extension Int: DaySliceBound {
    /// The day `days` days on, of a ``DayNumber``'s raw value.
    func advanced(byDays days: Int) -> Int { self + days }
}

extension Date: DaySliceBound {
    /// The moment `days` days of 86,400 seconds on.
    func advanced(byDays days: Int) -> Date { self + Double(days) * 86_400 }
}

extension LongRead {
    /// Reads `bounds`, nil for nothing to read, a span of days a slice,
    /// oldest first, each with `slice`: `daysASlice` days, one at least,
    /// or as many as ``SliceSize/aim`` allows (``DaySpan``), starting at
    /// `firstSpan`, one at least, as the file may be cold. Checks the
    /// read's cancellation before each slice and after the last, so a
    /// read given up fetches no slice more and hands nothing on, and
    /// runs `between` after each.
    func bySlices<Bound: DaySliceBound>(
        of bounds: Range<Bound>?, daysASlice: Int?, firstSpan: Int,
        between: () async throws -> Void, _ slice: (Range<Bound>) throws -> Void
    ) async throws {
        precondition(
            (daysASlice ?? firstSpan) > 0 && firstSpan > 0, "A slice spans a day at least.")
        guard let bounds else { return }
        var span = DaySpan(days: firstSpan)
        var cursor = bounds.lowerBound
        while cursor < bounds.upperBound {
            try checkCancellation()
            let began = ContinuousClock.now
            let next = min(cursor.advanced(byDays: daysASlice ?? span.days), bounds.upperBound)
            try slice(cursor..<next)
            cursor = next
            span.adjust(took: ContinuousClock.now - began)
            try await between()
        }
        // Given up in the last slice's turn: before the caller works out
        // anything from what was read.
        try checkCancellation()
    }
}
