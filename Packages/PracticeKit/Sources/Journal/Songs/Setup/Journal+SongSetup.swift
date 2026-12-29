import Foundation
import PracticeVocabulary
import SwiftData

/// Each person's setup of a song in the player, kept as their
/// ``SongSetup``: a row made by the first write of any part of it, and
/// each part written alone, so the player's settings never write over a
/// part chosen elsewhere. A read never makes a row, and finds only the
/// person's own.
extension Journal {
    /// The player's settings `person` keeps for `song`; as recorded
    /// (``SongSettings/init()``) where they kept none. The bar is the
    /// song's (``SongFacts/bar``).
    public func songSettings(of song: SongID, for person: Person) throws -> SongSettings {
        try existingSetup(of: song, for: person)?.settings ?? SongSettings()
    }

    /// The player's settings `person` keeps for each of `songs`, by song:
    /// as recorded for a song they kept none for, or the journal doesn't
    /// know.
    public func songSettings(
        ofSongs songs: Set<SongID>, for person: Person
    ) throws -> [SongID: SongSettings] {
        let personID = person.persistentModelID
        let ids = songs.map(\.uuid)
        let setups = try context.fetch(
            FetchDescriptor<SongSetup>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && ids.contains($0.song.id)
                }))
        let kept = Dictionary(
            setups.map { ($0.song.songID, $0.settings) }, uniquingKeysWith: { first, _ in first })
        return Dictionary(uniqueKeysWithValues: songs.map { ($0, kept[$0] ?? SongSettings()) })
    }

    /// Keeps `settings` as `person`'s for `song`, changed at `date`: their
    /// mix, speed, key, tuning correction and click, and no other part of
    /// their setup. A stem `settings` has no strip for plays at its
    /// defaults. Throws ``Failure/songUnknown`` for a song not ready, and
    /// ``Failure/personBeingRemoved`` for someone being removed.
    public func setSongSettings(
        _ settings: SongSettings, of song: SongID, for person: Person, at date: Date
    ) throws {
        try write {
            let setup = try setup(of: song, for: person)
            setup.keepColumns(of: settings, at: date)
            keepStrips(settings.strips, in: setup)
        }
    }

    /// `person`'s setup of `song`, found or made: the one way a setup is
    /// inserted, and the one way a write reaches one. Called inside a
    /// write. Throws ``Failure/songUnknown`` for a song not ready, and
    /// ``Failure/personBeingRemoved`` for someone being removed, whether
    /// or not they have a setup of it.
    func setup(of song: SongID, for person: Person) throws -> SongSetup {
        let record = try record(of: song)
        try refuseChanges(of: person)
        if let setup = try existingSetup(of: song, for: person) { return setup }
        let setup = SongSetup(person: person, song: record)
        context.insert(setup)
        return setup
    }

    /// `person`'s setup of `song`; nil while they have none.
    func existingSetup(of song: SongID, for person: Person) throws -> SongSetup? {
        let personID = person.persistentModelID
        let id = song.uuid
        var descriptor = FetchDescriptor<SongSetup>(
            predicate: #Predicate { $0.person.persistentModelID == personID && $0.song.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Keeps `strips` as `setup`'s, each stem's row found, or made from
    /// the row of a stem with none, and only the rest made or deleted:
    /// this write sets the setup's columns first, and on macOS 27.0.1 the
    /// rollback of a write that did that, then deleted a strip and
    /// inserted one, trapped (the Journal guide, *Writes and reads*). A
    /// row of a stem this build doesn't know is kept as it is: a later
    /// build of the same journal version may add a stem, a raw value
    /// added, and this build opening its journal must not delete that
    /// stem's strip. No test writes one, as ``Stem`` is closed and the
    /// strip internal.
    private func keepStrips(_ strips: [Stem: StemSettings], in setup: SongSetup) {
        var kept: [StemStrip] = []
        var unwanted: [StemStrip] = []
        for row in setup.strips ?? [] {
            guard let stem = row.stem else {
                kept.append(row)
                continue
            }
            if let strip = strips[stem] {
                row.settings = strip
                kept.append(row)
            } else {
                unwanted.append(row)
            }
        }
        let held = Set(kept.compactMap(\.stem))
        for (stem, strip) in strips where !held.contains(stem) {
            let reused = unwanted.popLast()
            reused?.reset(to: stem)
            let row = reused ?? StemStrip(setup: setup, stem: stem)
            row.settings = strip
            if reused == nil { context.insert(row) }
            kept.append(row)
        }
        for row in unwanted { context.delete(row) }
        // Through the setup's own setter, so a read of it in this
        // context finds its strips whatever SwiftData tells of the
        // inverse (``setSongs(_:of:)`` says why).
        setup.strips = kept
    }
}
