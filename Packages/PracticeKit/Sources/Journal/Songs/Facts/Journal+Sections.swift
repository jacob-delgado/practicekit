import Foundation
import PracticeVocabulary
import SwiftData

/// A section as history names it: the section, retired or not, and the
/// song it is a section of.
public struct SectionOfSong: Equatable, Sendable {
    /// The song.
    public let song: SongID
    /// The section, as it is now.
    public let section: SongSection
}

/// A song's sections: kept in place, by their identities, so history
/// goes on naming each through a rename, a moved edge or its removal.
extension Journal {
    /// `song`'s sections, in song order: those it has now, not one
    /// retired. None for a song the journal has no record of.
    public func sections(of song: SongID) throws -> SongSections {
        try sections(ofSongs: [song])[song] ?? SongSections()
    }

    /// The sections each of `songs` has now, by song, for a list of songs;
    /// a song with none isn't there.
    public func sections(ofSongs songs: Set<SongID>) throws -> [SongID: SongSections] {
        let uuids = songs.map(\.uuid)
        let records = try context.fetch(
            FetchDescriptor<SectionRecord>(
                predicate: #Predicate { $0.retiredAt == nil && uuids.contains($0.song.id) }))
        return Dictionary(grouping: records) { $0.song.songID }.mapValues {
            SongSections($0.map(\.section))
        }
    }

    /// The sections `ids` name, by identity, retired ones too, each with
    /// its song: how a goal or a line of history names its part. An
    /// identity the journal has no section for isn't there.
    public func sections(withIDs ids: Set<String>) throws -> [String: SectionOfSong] {
        let uuids = ids.compactMap(UUID.init(uuidString:))
        let records = try context.fetch(
            FetchDescriptor<SectionRecord>(predicate: #Predicate { uuids.contains($0.id) }))
        return Dictionary(
            records.map {
                ($0.id.uuidString, SectionOfSong(song: $0.song.songID, section: $0.section))
            },
            uniquingKeysWith: { first, _ in first })
    }

    /// Keeps `sections` as `song`'s, for everyone, in one write: each one
    /// it has by identity changed in place, each new one added, and each
    /// it had and no longer has retired while history names it, so a step,
    /// a run or a goal on it still names it, and deleted otherwise. One
    /// retired that comes back, as with Undo, is one of the song's again;
    /// one retired before is left as it is. Throws ``Failure/songUnknown``
    /// for a song not ready.
    public func setSections(
        _ sections: SongSections, of song: SongID, at date: Date = .now
    )
        throws
    {
        try write {
            let record = try record(of: song)
            let kept = Dictionary(
                (record.sections ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }
            )
            for section in sections.all {
                if let row = kept[section.id] {
                    row.keep(section)
                    row.retiredAt = nil
                } else {
                    context.insert(SectionRecord(section, of: record))
                }
            }
            let wanted = Set(sections.all.map(\.id))
            for row in kept.values where row.retiredAt == nil && !wanted.contains(row.id) {
                try retireOrDelete(row, at: date)
            }
        }
    }

    /// Whether sections were ever found in `song`'s sound, none found
    /// included: then the song opening doesn't look for them again. False
    /// for a song the journal has no record of.
    public func sectionsWereFound(of song: SongID) throws -> Bool {
        try existingRecord(of: song)?.sectionsFoundAt != nil
    }

    /// Keeps `found`, the sections found in `song`'s sound, unless some
    /// were found before: whether it kept them. A found section the song
    /// has one of, or had one retired of, keeps that one's identity, so
    /// history goes on naming it, and the person's name and edges: one
    /// the song had retired is one of its sections again. A match is the
    /// section a found one spans to within `leeway` seconds past each
    /// edge (``SongSections/section(spanning:leeway:)``), a bar as the
    /// player looks for them. The rest are added as found. Throws
    /// ``Failure/songUnknown`` for a song not ready.
    @discardableResult
    public func keepFoundSections(
        _ found: [SongSection], of song: SongID, leeway: Double, at date: Date = .now
    ) throws -> Bool {
        try write {
            let record = try record(of: song)
            guard record.sectionsFoundAt == nil else { return false }
            let rows = record.sections ?? []
            let byID = Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var current = SongSections(rows.filter { $0.retiredAt == nil }.map(\.section))
            var retired = SongSections(rows.filter { $0.retiredAt != nil }.map(\.section))
            for section in found {
                if current.section(spanning: section.range, leeway: leeway) != nil { continue }
                if let match = retired.section(spanning: section.range, leeway: leeway) {
                    byID[match.id]?.retiredAt = nil
                    retired.remove(match.id)
                    current.add(match)
                    continue
                }
                context.insert(SectionRecord(section, of: record))
                current.add(section)
            }
            record.sectionsFoundAt = date
            return true
        }
    }

    /// Retires `section` at `date` while history names it, and deletes it
    /// otherwise: each history link to a section is counted, as
    /// `oneWayLinks` lists them.
    private func retireOrDelete(_ section: SectionRecord, at date: Date) throws {
        let named = try Self.oneWayLinks.filter { $0.parent == "SectionRecord" }
            .contains { try $0.rowsNaming(context, [section.persistentModelID]) > 0 }
        if named {
            section.retiredAt = date
        } else {
            context.delete(section)
        }
    }

    /// The section `id` names, retired or not, of any song; nil when the
    /// journal has none, or `id` names none.
    func sectionRecord(_ id: String) throws -> SectionRecord? {
        guard let uuid = UUID(uuidString: id) else { return nil }
        var descriptor = FetchDescriptor<SectionRecord>(predicate: #Predicate { $0.id == uuid })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// The section `id` names, retired or not, when it is one of `song`'s;
    /// nil for another song's, or with no song.
    func sectionRecord(_ id: String, of song: SongRecord?) throws -> SectionRecord? {
        guard let song, let section = try sectionRecord(id),
            section.song.persistentModelID == song.persistentModelID
        else { return nil }
        return section
    }
}
