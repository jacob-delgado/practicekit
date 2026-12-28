import Foundation
import PracticeVocabulary
import SwiftData

/// Each person's takes, as ``TakeRecord`` rows: only ever their own
/// listed, heard, changed or deleted; everyone's counted, never listed.
/// A take's sound is a file the app writes before its row, and deletes
/// after.
extension Journal {
    /// `person`'s takes of `song`, oldest first, those of one moment by
    /// identity.
    public func takes(of song: SongID, recordedBy person: Person) throws -> [TakeFacts] {
        let personID = person.persistentModelID
        let id = song.uuid
        let descriptor = FetchDescriptor<TakeRecord>(
            predicate: #Predicate { $0.person.persistentModelID == personID && $0.song.id == id },
            sortBy: [SortDescriptor(\.recordedAt), SortDescriptor(\.id)])
        return try context.fetch(descriptor).map(\.facts)
    }

    /// `person`'s takes of every song recorded within `interval`, its
    /// ends too, oldest first, each with its song: what their report
    /// offers to share, read at once.
    public func takes(
        recordedBy person: Person, in interval: DateInterval
    ) throws -> [(song: SongID, take: TakeFacts)] {
        let personID = person.persistentModelID
        let (start, end) = (interval.start, interval.end)
        let descriptor = FetchDescriptor<TakeRecord>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.recordedAt >= start
                    && $0.recordedAt <= end
            },
            sortBy: [SortDescriptor(\.recordedAt), SortDescriptor(\.id)])
        return try context.fetch(descriptor).map { (SongID($0.song.id), $0.facts) }
    }

    /// Keeps `take` as `person`'s, recorded over `song`: added, or, for a
    /// take of theirs of `song` kept already, as given, so Try Again after
    /// a save that failed never keeps it twice. Throws
    /// ``Failure/songUnknown`` for a song not ready,
    /// ``Failure/personBeingRemoved`` for someone being removed, and
    /// ``Failure/takeIdentityInUse`` for a take kept as another person's
    /// or of another song.
    public func addTake(_ take: TakeFacts, of song: SongID, recordedBy person: Person) throws {
        try write {
            let record = try record(of: song)
            try refuseChanges(of: person)
            guard let row = try takeRecord(take.id) else {
                context.insert(TakeRecord(take, of: record, recordedBy: person))
                return
            }
            guard row.person.persistentModelID == person.persistentModelID,
                row.song.persistentModelID == record.persistentModelID
            else { throw Failure.takeIdentityInUse }
            row.keep(take)
        }
    }

    /// Makes `person`'s take `id` play along, or not; another's take, or
    /// one not kept, is left as it is.
    public func setHeard(_ isHeard: Bool, ofTake id: UUID, recordedBy person: Person) throws {
        try write {
            try takeRecord(id, recordedBy: person)?.isHeard = isHeard
        }
    }

    /// Deletes `person`'s take `id`; another's take, or one not kept, is
    /// left as it is.
    public func deleteTake(_ id: UUID, recordedBy person: Person) throws {
        try write {
            if let row = try takeRecord(id, recordedBy: person) { context.delete(row) }
        }
    }

    /// The takes of `song`, everyone's, all of which go with its folder,
    /// by who recorded them: `person`'s, theirs, and the rest of the
    /// people's, others'. Those of someone being removed, and, with
    /// nobody practicing, everyone's, are nobody's in particular.
    public func takeCounts(of song: SongID, practicing person: Person?) throws -> TakeCount {
        let recorders = try takeRecorders(of: song)
        var count = TakeCount(all: recorders.count)
        guard let person else { return count }
        let removed = Set(try idsOfPeopleRemoved())
        let others = recorders.filter { $0 != person.id && !removed.contains($0) }
        count.yours = recorders.count { $0 == person.id }
        count.others = others.count
        count.otherPeople = Set(others).count
        return count
    }

    /// Whether anyone of the people now but `person` keeps takes of
    /// `song`, which only they see.
    public func othersHaveTakes(of song: SongID, besides person: Person) throws -> Bool {
        let removed = Set(try idsOfPeopleRemoved())
        return try takeRecorders(of: song).contains { $0 != person.id && !removed.contains($0) }
    }

    /// How many takes `person` keeps, of every song.
    public func takeCount(recordedBy person: Person) throws -> Int {
        let personID = person.persistentModelID
        return try context.fetchCount(
            FetchDescriptor<TakeRecord>(
                predicate: #Predicate { $0.person.persistentModelID == personID }))
    }

    /// Everyone removed, or being removed, kept on record once their rows
    /// are gone, in the order they went: whose takes' files are swept
    /// from the songs' folders, up to when they went.
    public func removedPeople() throws -> [RemovedPersonFacts] {
        try context.fetch(
            FetchDescriptor<RemovedPerson>(sortBy: [
                SortDescriptor(\.removedAt), SortDescriptor(\.id),
            ])
        ).map(\.facts)
    }

    /// Forgets the name of `id`, removed, once the sweep has deleted every
    /// take of theirs: the name is kept only to say whose takes couldn't
    /// be deleted. They stay on record, nameless, as a take of theirs can
    /// turn up after, in a song put back from the Trash. Anyone not
    /// removed is left as they are.
    public func forgetName(ofRemoved id: UUID) throws {
        try write {
            var descriptor = FetchDescriptor<RemovedPerson>(predicate: #Predicate { $0.id == id })
            descriptor.fetchLimit = 1
            try context.fetch(descriptor).first?.name = nil
        }
    }

    /// The take `id`, whoever's it is; nil when none is so named.
    private func takeRecord(_ id: UUID) throws -> TakeRecord? {
        var descriptor = FetchDescriptor<TakeRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// `person`'s take `id`; nil when they keep none so named.
    private func takeRecord(_ id: UUID, recordedBy person: Person) throws -> TakeRecord? {
        try takeRecord(id).flatMap {
            $0.person.persistentModelID == person.persistentModelID ? $0 : nil
        }
    }

    /// Who recorded each take of `song`, by their identity, one for each
    /// take.
    private func takeRecorders(of song: SongID) throws -> [UUID] {
        let id = song.uuid
        return try context.fetch(
            FetchDescriptor<TakeRecord>(predicate: #Predicate { $0.song.id == id })
        ).map(\.person.id)
    }
}
