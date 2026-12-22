import Foundation
import PracticeVocabulary
import SwiftData

/// One minute of changes between two chords: how many clean changes the
/// person made.
@Model
final class ChangeDrill {
    #Index<ChangeDrill>([\.person, \.at])

    /// The identity.
    var id = UUID()
    /// Who drilled, one way.
    var person: Person
    /// The song drilled in, one way; nil for a drill on no song.
    var song: SongRecord?
    /// The change, by its ID, as "G→D".
    var changeID = ""
    /// Clean changes in the minute.
    var count = 0
    /// When the minute ended.
    var at = Date.now

    /// `count` changes of `changeID` in `song` by `person` at `date`.
    init(person: Person, song: SongRecord?, changeID: String, count: Int, at date: Date) {
        self.person = person
        self.song = song
        self.changeID = changeID
        self.count = count
        at = date
    }
}

/// One timed minute of a chord change: how many changes, and when.
public struct ChangeMinute: Equatable, Sendable {
    /// The change, such as "G→D".
    public let change: String
    /// Changes made in the minute.
    public let count: Int
    /// When.
    public let at: Date

    /// A minute of `count` changes of `change` at `date`.
    public init(change: String, count: Int, at date: Date) {
        self.change = change
        self.count = count
        at = date
    }
}

/// A change's last and best minute.
public struct ChangeScore: Equatable, Sendable {
    /// The most recent minute's count.
    public let last: Int
    /// The best minute's count.
    public let best: Int

    /// A last minute of `last` changes and a best of `best`.
    public init(last: Int, best: Int) {
        self.last = last
        self.best = best
    }
}

extension Journal {
    /// Records a minute of `count` changes of `change` in `song`, nil for
    /// a drill on no song.
    public func recordChanges(
        _ count: Int, of change: String, in song: SongID?, for person: Person, at date: Date
    ) throws {
        try write {
            context.insert(
                ChangeDrill(
                    person: person, song: try song.map(record(of:)), changeID: change,
                    count: count, at: date))
        }
    }

    /// Each drilled change's last and best minute in `song`, nil for drills
    /// on no song, by change.
    public func changeScores(
        in song: SongID?, for person: Person
    ) throws -> [String: ChangeScore] {
        let drills = try drills(of: person, in: song)
        return Dictionary(grouping: drills, by: \.changeID).compactMapValues { minutes in
            guard let last = minutes.last else { return nil }
            return ChangeScore(last: last.count, best: minutes.map(\.count).max() ?? last.count)
        }
    }

    /// `person`'s minutes in `song`, nil for those on no song, oldest
    /// first.
    private func drills(of person: Person, in song: SongID?) throws -> [ChangeDrill] {
        let personID = person.persistentModelID
        let oldestFirst = [SortDescriptor(\ChangeDrill.at)]
        guard let song else {
            return try context.fetch(
                FetchDescriptor<ChangeDrill>(
                    predicate: #Predicate {
                        $0.person.persistentModelID == personID && $0.song == nil
                    },
                    sortBy: oldestFirst))
        }
        guard let recordID = try existingRecord(of: song)?.persistentModelID else { return [] }
        return try context.fetch(
            FetchDescriptor<ChangeDrill>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID
                        && $0.song?.persistentModelID == recordID
                },
                sortBy: oldestFirst))
    }

    /// `person`'s timed minutes in `interval`, every song, oldest first: for
    /// charting each change's changes per minute over time.
    public func changeHistory(
        for person: Person, in interval: DateInterval
    ) throws -> [ChangeMinute] {
        let personID = person.persistentModelID
        let start = interval.start
        let end = interval.end
        return try context.fetch(
            FetchDescriptor<ChangeDrill>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.at >= start && $0.at < end
                },
                sortBy: [SortDescriptor(\.at)])
        ).map { ChangeMinute(change: $0.changeID, count: $0.count, at: $0.at) }
    }

    /// Whether `person` had timed a minute of changes before `date`: a
    /// count of one row at most, none read, not their whole history.
    public func hasDrilledAChange(for person: Person, before date: Date) throws -> Bool {
        let personID = person.persistentModelID
        var first = FetchDescriptor<ChangeDrill>(
            predicate: #Predicate { $0.person.persistentModelID == personID && $0.at < date })
        first.fetchLimit = 1
        return try context.fetchCount(first) > 0
    }
}
