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

/// The journal's one long read in flight: a newer read or a removal
/// cancels it, then waits for its end.
@MainActor
final class LongRead {
    private(set) var isCancelled = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    /// Asks the read to stop before its next slice.
    func cancel() {
        isCancelled = true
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

/// Where a read in pages has come to, in either order, by a moment each
/// row has: the moment of the last row read, and every row at that
/// moment already read, so two at the same moment are each read once and
/// none is read twice. The next page is fetched from that moment on,
/// leaving out `readAtIt`: by where the last ended, never by counting
/// past what was read, which reads every earlier row again.
struct PageCursor<ID: Equatable> {
    /// The last row's moment: `.distantPast` before reading oldest
    /// first, `.distantFuture` newest first.
    private(set) var edge: Date
    private(set) var readAtIt: [ID] = []

    /// A cursor before the first row, from `edge`.
    init(from edge: Date) {
        self.edge = edge
    }

    /// Moves past `rows`, in the order read, each with its moment.
    mutating func move(past rows: [(id: ID, at: Date)]) {
        guard let last = rows.last?.at else { return }
        let atLast = rows.filter { $0.at == last }.map(\.id)
        readAtIt = last == edge ? readAtIt + atLast : atLast
        edge = last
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

    private(set) var sessions = 8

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
