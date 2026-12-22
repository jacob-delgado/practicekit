import Foundation
import SwiftData

/// What a page of a read newest first says of the next: go on to it,
/// or stop, the answer had.
enum Walk {
    case goOn
    case stop
}

extension Journal {
    /// Hands `page` the rows `fetch` describes, newest first, `size` at a
    /// time, until it says stop or they run out: a read that needs only
    /// the latest of a history stops there. `fetch` makes the fetch of the
    /// rows past a cursor, sorted newest first by the moment `at` gives;
    /// each page is fetched by where the last ended (``PageCursor``).
    func readNewestFirst<Row: PersistentModel>(
        _ size: Int, at moment: (Row) -> Date,
        fetch: (PageCursor<PersistentIdentifier>) -> FetchDescriptor<Row>,
        each page: ([Row]) throws -> Walk
    ) throws {
        var cursor = PageCursor<PersistentIdentifier>(from: .distantFuture)
        while true {
            var descriptor = fetch(cursor)
            descriptor.fetchLimit = size
            let rows = try context.fetch(descriptor)
            guard !rows.isEmpty, try page(rows) == .goOn, rows.count == size else { return }
            cursor.move(past: rows.map { ($0.persistentModelID, moment($0)) })
        }
    }
}

/// A person's finished sessions begun in a time, or counting for a range
/// of days, on one song or any: the one description of them, read oldest
/// first whole or newest first in pages.
struct SessionsWanted {
    /// Which of the person's sessions: those begun in a time, or those
    /// whose days, as ``DayNumber`` raw values, are in a range.
    private enum Span {
        case began(DateInterval)
        case days(Range<Int>)
    }

    private let person: PersistentIdentifier
    /// The song's record; nil for sessions on any song, or none.
    private let song: PersistentIdentifier?
    private let span: Span

    /// `person`'s sessions begun in `interval`, on `song`'s record when
    /// given.
    init(of person: Person, onSong song: PersistentIdentifier? = nil, in interval: DateInterval) {
        self.person = person.persistentModelID
        self.song = song
        span = .began(interval)
    }

    /// `person`'s sessions that count for `days`, ``DayNumber`` raw
    /// values, through their (person, day) index, on `song`'s record when
    /// given.
    init(of person: Person, onSong song: PersistentIdentifier? = nil, days: Range<Int>) {
        self.person = person.persistentModelID
        self.song = song
        span = .days(days)
    }

    /// The fetch of them all, oldest first.
    func oldestFirst() -> FetchDescriptor<PracticeSession> {
        FetchDescriptor(predicate: wanted(), sortBy: [SortDescriptor(\.startedAt)])
    }

    /// The fetch of those of them with `ids`, oldest first: the person's
    /// index finds the interval's, and the ids filter beside it.
    func oldestFirst(withIDs ids: [UUID]) -> FetchDescriptor<PracticeSession> {
        let wanted = wanted()
        return FetchDescriptor(
            predicate: #Predicate { wanted.evaluate($0) && ids.contains($0.id) },
            sortBy: [SortDescriptor(\.startedAt)])
    }

    /// The fetch of those past `cursor`, newest first: begun no later
    /// than its edge, but those it read there.
    func newestFirst(
        past cursor: PageCursor<PersistentIdentifier>
    )
        -> FetchDescriptor<PracticeSession>
    {
        let wanted = wanted()
        let (edge, readAtIt) = (cursor.edge, cursor.readAtIt)
        return FetchDescriptor(
            predicate: #Predicate {
                wanted.evaluate($0) && $0.startedAt <= edge
                    && !readAtIt.contains($0.persistentModelID)
            },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
    }

    private func wanted() -> Predicate<PracticeSession> {
        let byPerson = byPerson()
        guard let recordID = song else { return byPerson }
        return #Predicate {
            $0.song?.persistentModelID == recordID && byPerson.evaluate($0)
        }
    }

    /// The person's finished sessions in the span, found through the
    /// person's index.
    private func byPerson() -> Predicate<PracticeSession> {
        let personID = person
        switch span {
        case .began(let interval):
            let (start, end) = (interval.start, interval.end)
            return #Predicate {
                $0.person.persistentModelID == personID && $0.startedAt >= start
                    && $0.startedAt < end && $0.endedAt != nil
            }
        case .days(let days):
            let (first, end) = (days.lowerBound, days.upperBound)
            return #Predicate {
                $0.person.persistentModelID == personID && $0.dayValue >= first
                    && $0.dayValue < end && $0.endedAt != nil
            }
        }
    }
}
