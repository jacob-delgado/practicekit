import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// Begins removing `person`, as of `date`: from this write on they are
    /// left out of ``people()``, and a write that adds a row of theirs is
    /// refused (``Failure/personBeingRemoved``).
    /// ``continueRemoval()`` then deletes what is theirs, and them. The
    /// last person left stays (``Failure/lastPerson``).
    public func beginRemoving(_ person: Person, at date: Date = .now) throws {
        try write {
            let removed = try idsOfPeopleRemoved()
            guard !removed.contains(person.id) else { return }
            let left = FetchDescriptor<Person>(predicate: #Predicate { !removed.contains($0.id) })
            guard try context.fetchCount(left) > 1 else { throw Failure.lastPerson }
            context.insert(RemovedPerson(person, removedAt: date))
        }
        for read in longReads where read.person == person.id { read.cancel() }
    }

    /// Deletes everything of each person being removed, and then them: one
    /// statement for a kind of row or a range of them, each saved on its
    /// own, yielding between them, so no other write waits long behind
    /// one. A removal the last open left unfinished goes on too. Stops
    /// between statements once its task is cancelled, for the next open to
    /// carry on; called again while it runs, returns at once, as the run
    /// under way takes in anyone whose removal began since.
    public func continueRemoval() async throws {
        try await continueRemoval(between: { await Task.yield() })
    }

    /// Carries on removing as ``continueRemoval()`` does, running
    /// `between` after each statement where that yields: a test's step,
    /// to see the journal or cut the removal short at a statement of its
    /// choosing.
    package func continueRemoval(between: () async throws -> Void) async throws {
        guard !isContinuingRemoval else { return }
        isContinuingRemoval = true
        defer { isContinuingRemoval = false }
        while let person = try nextPersonBeingRemoved() {
            // A long read of theirs in flight may hold the rows about to
            // go: each ends first. Another person's reads go on, as each
            // seeks through its own person's link and never reaches
            // these rows.
            await cancelLongReads(of: [person.id])
            guard try await removeEverything(of: person, between: between) else { return }
        }
    }

    /// The IDs of everyone removed, or being removed.
    func idsOfPeopleRemoved() throws -> [UUID] {
        try context.fetch(FetchDescriptor<RemovedPerson>()).map(\.id)
    }

    /// Throws ``Failure/personBeingRemoved`` if the write under way adds a
    /// row for someone being removed: their rows of that kind may already
    /// be gone, and nothing of theirs may be added after.
    func refuseRowsOfPeopleRemoved() throws {
        let owners = Set(
            context.insertedModelsArray.compactMap { ($0 as? any PersonsRow)?.person.id })
        guard !owners.isEmpty, !owners.isDisjoint(with: try idsOfPeopleRemoved()) else { return }
        throw Failure.personBeingRemoved
    }

    /// Throws ``Failure/personBeingRemoved`` if `person` is being
    /// removed: a write that changes a row of theirs is refused, as one
    /// that adds a row is (``refuseRowsOfPeopleRemoved()``).
    func refuseChanges(of person: Person) throws {
        guard try idsOfPeopleRemoved().contains(person.id) else { return }
        throw Failure.personBeingRemoved
    }

    /// Someone being removed: a person whose ID is among those removed.
    private struct Removal {
        let id: UUID
        let row: PersistentIdentifier
    }

    private func nextPersonBeingRemoved() throws -> Removal? {
        let removed = try idsOfPeopleRemoved()
        var descriptor = FetchDescriptor<Person>(predicate: #Predicate { removed.contains($0.id) })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first.map {
            Removal(id: $0.id, row: $0.persistentModelID)
        }
    }

    /// Deletes every row of `person`'s, link by link, with each sound
    /// device no one else chose, and then them, once a count finds none of
    /// theirs left; false if it stopped as its task was
    /// cancelled. A row left can only be one written since its link's last
    /// statement, which ``refuseRowsOfPeopleRemoved()`` refuses: the count
    /// is a guard, and the links go round again only if it finds one.
    /// Runs `between` after each statement.
    private func removeEverything(
        of person: Removal, between: OneWayLink.Removal.Step
    ) async throws -> Bool {
        while true {
            for removal in Self.removals {
                guard try await removal.removeRows(self, person.row, between) else { return false }
            }
            let isGone = try write {
                guard try !Self.removals.contains(where: { try $0.hasRows(self, person.row) })
                else {
                    return false
                }
                let id = person.id
                let them = FetchDescriptor<Person>(predicate: #Predicate { $0.id == id })
                for left in try context.fetch(them) { context.delete(left) }
                return true
            }
            if isGone { return true }
        }
    }

    /// How a person's rows go with them, link by link, in the order a
    /// removal deletes them.
    private static var removals: [OneWayLink.Removal] { oneWayLinks.compactMap(\.removal) }

    /// Deletes the rows `link` ties to the person `person`, `split` says
    /// how, and then any left in one statement, running `between` after
    /// each; false if it stopped as its task was cancelled.
    func removeRows<Row: PersistentModel>(
        linkedBy link: KeyPath<Row, Person> & Sendable, to person: PersistentIdentifier,
        split: OneWayLink.Split<Row>, between: OneWayLink.Removal.Step
    ) async throws -> Bool {
        let rows = RowsOfPerson(link: link, person: person)
        let isDone =
            switch split {
            case .whole: true
            case .quarters(let time):
                try await removeRanges(of: rows, by: time, between: between) {
                    Self.quarter(containing: $0)
                }
            case .years(let time):
                try await removeRanges(of: rows, by: time, between: between) {
                    Self.year(containing: $0)
                }
            case .yearsOfDays(let day):
                try await removeRanges(of: rows, by: day, between: between) {
                    DayNumber.rawValues(ofYearOf: $0)
                }
            case .fifties:
                try await removeFifties(of: rows, between: between)
            }
        guard isDone else { return false }
        return try await delete(LinkPredicate.rows(linkedBy: link, to: person), between: between)
    }

    /// Whether any row `link` ties to the person `person` is left.
    func hasRows<Row: PersistentModel>(
        linkedBy link: KeyPath<Row, Person> & Sendable, to person: PersistentIdentifier
    ) throws -> Bool {
        var descriptor = FetchDescriptor<Row>(
            predicate: LinkPredicate.rows(linkedBy: link, to: person))
        descriptor.fetchLimit = 1
        return try context.fetchCount(descriptor) > 0
    }

    /// The rows a link ties to one person.
    private struct RowsOfPerson<Row: PersistentModel> {
        let link: KeyPath<Row, Person> & Sendable
        let person: PersistentIdentifier

        var all: Predicate<Row> { LinkPredicate.rows(linkedBy: link, to: person) }

        func whose<Value: Comparable & Codable & Sendable>(
            _ key: KeyPath<Row, Value> & Sendable, isIn range: Range<Value>
        ) -> Predicate<Row> {
            LinkPredicate.rows(linkedBy: link, to: person, whose: key, isIn: range)
        }
    }

    /// Deletes `rows` a range of `key` at a time, each the range `range`
    /// gives for the oldest row left: no range without a row costs a
    /// statement, so rows dated decades apart by a clock set wrong cost
    /// one each, not one for every range between. Ends once none is left,
    /// or one the last range should have taken is still there, for the
    /// statement on the person alone, running `between` after each; false
    /// if it stopped as its task was cancelled.
    private func removeRanges<Row: PersistentModel, Value: Comparable & Codable & Sendable>(
        of rows: RowsOfPerson<Row>, by key: KeyPath<Row, Value> & Sendable,
        between: OneWayLink.Removal.Step, each range: (Value) -> Range<Value>
    ) async throws -> Bool {
        var deletedBefore: Value?
        while let oldest = try oldest(of: rows, by: key) {
            if let deletedBefore, oldest < deletedBefore { break }
            let next = range(oldest)
            guard next.contains(oldest) else { break }
            guard try await delete(rows.whose(key, isIn: next), between: between) else {
                return false
            }
            deletedBefore = next.upperBound
        }
        return true
    }

    /// Deletes `rows` fifty at a time, by their identifiers, fetched first,
    /// running `between` after each fifty; false if it stopped as its task
    /// was cancelled.
    private func removeFifties<Row: PersistentModel>(
        of rows: RowsOfPerson<Row>, between: OneWayLink.Removal.Step
    ) async throws
        -> Bool
    {
        let identifiers = try context.fetchIdentifiers(FetchDescriptor<Row>(predicate: rows.all))
        for start in stride(from: 0, to: identifiers.count, by: 50) {
            let fifty = Array(identifiers[start..<min(start + 50, identifiers.count)])
            let among: Predicate<Row> = LinkPredicate.rows(among: fifty)
            guard try await delete(among, between: between) else {
                return false
            }
        }
        return true
    }

    /// The oldest of `rows`' `key`: one row, fetched sorted, read into its
    /// value.
    private func oldest<Row: PersistentModel, Value: Comparable>(
        of rows: RowsOfPerson<Row>, by key: KeyPath<Row, Value> & Sendable
    ) throws -> Value? {
        var descriptor = FetchDescriptor<Row>(predicate: rows.all, sortBy: [SortDescriptor(key)])
        descriptor.fetchLimit = 1
        descriptor.propertiesToFetch = [key]
        return try context.fetch(descriptor).first?[keyPath: key]
    }

    /// The calendar quarter `date` is in.
    private static func quarter(containing date: Date) -> Range<Date> {
        let calendar = Calendar(identifier: .gregorian)
        let year = calendar.component(.year, from: date)
        let month = (calendar.component(.month, from: date) - 1) / 3 * 3 + 1
        guard let start = calendar.date(from: DateComponents(year: year, month: month)),
            let end = calendar.date(byAdding: .month, value: 3, to: start)
        else { return date..<Date.distantFuture }
        return start..<end
    }

    /// The calendar year `date` is in.
    private static func year(containing date: Date) -> Range<Date> {
        let interval = Calendar(identifier: .gregorian).dateInterval(of: .year, for: date)
        return interval.map { $0.start..<$0.end } ?? date..<Date.distantFuture
    }

    /// Deletes the rows `predicate` finds, in one statement saved on its
    /// own, and runs `between`; false if its task is cancelled.
    private func delete<Row: PersistentModel>(
        _ predicate: Predicate<Row>, between: OneWayLink.Removal.Step
    ) async throws -> Bool {
        try write { try context.delete(model: Row.self, where: predicate) }
        try await between()
        return !Task.isCancelled
    }

    /// Deletes `person`'s preferences, and each sound device only they
    /// chose, in one write, and runs `between`; false if its task is
    /// cancelled. Each device's choices are counted before the deletes,
    /// as ``chooseSoundDevice(_:as:of:at:)`` counts them.
    func removePreferences(
        of person: PersistentIdentifier, between: OneWayLink.Removal.Step
    ) async throws -> Bool {
        try write {
            let rows = try context.fetch(
                FetchDescriptor(
                    predicate: LinkPredicate.rows(linkedBy: \PersonPreferences.person, to: person)))
            let onlyTheirs = try devicesOnlyChosen(by: rows)
            rows.forEach(context.delete)
            onlyTheirs.forEach(context.delete)
        }
        try await between()
        return !Task.isCancelled
    }

    /// The sound devices no choice but those of `rows` names.
    private func devicesOnlyChosen(by rows: [PersonPreferences]) throws -> [SoundDeviceRecord] {
        let named = rows.flatMap { [$0.inputDevice, $0.outputDevice].compactMap(\.self) }
        let theirNames = Dictionary(grouping: named, by: \.persistentModelID)
        return try theirNames.values.compactMap { names in
            guard let device = names.first else { return nil }
            return try choicesNaming(device) <= names.count ? device : nil
        }
    }
}
