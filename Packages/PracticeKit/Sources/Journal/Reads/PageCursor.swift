import Foundation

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
