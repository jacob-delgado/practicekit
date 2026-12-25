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
    public func sections(withIDs ids: Set<SectionID>) throws -> [SectionID: SectionOfSong] {
        let uuids = ids.map(\.uuid)
        let records = try context.fetch(
            FetchDescriptor<SectionRecord>(predicate: #Predicate { uuids.contains($0.id) }))
        return Dictionary(
            records.map {
                ($0.sectionID, SectionOfSong(song: $0.song.songID, section: $0.section))
            },
            uniquingKeysWith: { first, _ in first })
    }

    /// Keeps `sections` as `song`'s, for everyone, in one write: each one
    /// it has by identity changed in place, each new one added, and each
    /// it had and no longer has retired while history names it, so a step,
    /// a run or a goal on it still names it, and deleted otherwise. One
    /// retired that comes back, as with Undo, is one of the song's again,
    /// and so is one a new section is the same part as, within `leeway`
    /// seconds of each edge (``SongSection/isSamePart(as:leeway:)``; none
    /// by default, the same edges only): it takes the new one's name and
    /// edges, so history and Progress never split into two choruses.
    /// One retired before is otherwise left as it is. Throws
    /// ``Failure/songUnknown`` for a song not ready.
    public func setSections(
        _ sections: SongSections, of song: SongID, leeway: Double = 0, at date: Date = .now
    )
        throws
    {
        try write {
            let record = try record(of: song)
            let rows = record.sections ?? []
            let byID = Dictionary(
                rows.map { ($0.sectionID, $0) }, uniquingKeysWith: { first, _ in first })
            let wanted = Set(sections.all.map(\.id))
            // Those not back by identity: what a new section may be.
            var retired = SongSections(
                rows.filter { $0.retiredAt != nil && !wanted.contains($0.sectionID) }
                    .map(\.section))
            var kept = Set<SectionID>()
            for section in sections.all {
                let same =
                    byID[section.id] == nil ? retired.samePart(as: section, leeway: leeway) : nil
                guard let row = byID[same?.id ?? section.id] else {
                    context.insert(SectionRecord(section, of: record))
                    continue
                }
                row.keep(section)
                row.retiredAt = nil
                retired.remove(row.sectionID)
                kept.insert(row.sectionID)
            }
            for row in rows where row.retiredAt == nil && !kept.contains(row.sectionID) {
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
    /// same part of the song, within `leeway` seconds of each edge, a bar
    /// as the player looks for them, as ``setSections(_:of:leeway:at:)``
    /// matches (``SongSection/isSamePart(as:leeway:)``). The rest are
    /// added as found. Throws
    /// ``Failure/songUnknown`` for a song not ready.
    @discardableResult
    public func keepFoundSections(
        _ found: [SongSection], of song: SongID, leeway: Double, at date: Date = .now
    ) throws -> Bool {
        try write {
            let record = try record(of: song)
            guard record.sectionsFoundAt == nil else { return false }
            let rows = record.sections ?? []
            let byID = Dictionary(
                rows.map { ($0.sectionID, $0) }, uniquingKeysWith: { first, _ in first })
            var current = SongSections(rows.filter { $0.retiredAt == nil }.map(\.section))
            var retired = SongSections(rows.filter { $0.retiredAt != nil }.map(\.section))
            for section in found {
                if current.samePart(as: section, leeway: leeway) != nil { continue }
                if let match = retired.samePart(as: section, leeway: leeway) {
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
    /// otherwise, deleting first every choice about it, everyone's rig
    /// for it: each `history` link to a section is counted, and each
    /// `choice` link's rows deleted, as `oneWayLinks` lists them.
    private func retireOrDelete(_ section: SectionRecord, at date: Date) throws {
        let links = Self.oneWayLinks.filter { $0.parent == "SectionRecord" }
        let id = section.persistentModelID
        for link in links where link.role == .choice {
            try link.deleteRowsNaming?(context, [id])
        }
        let named = try links.filter { $0.role == .history }
            .contains { try $0.rowsNaming(context, [id]) > 0 }
        if named {
            section.retiredAt = date
        } else {
            context.delete(section)
        }
    }

    /// The section `id` names, retired or not, of any song; nil when the
    /// journal has none, or `id` names none.
    func sectionRecord(_ id: SectionID) throws -> SectionRecord? {
        let uuid = id.uuid
        var descriptor = FetchDescriptor<SectionRecord>(predicate: #Predicate { $0.id == uuid })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// The section `id` names, retired or not, when it is one of `song`'s;
    /// nil for another song's, or with no song.
    func sectionRecord(_ id: SectionID, of song: SongRecord?) throws -> SectionRecord? {
        guard let song, let section = try sectionRecord(id),
            section.song.persistentModelID == song.persistentModelID
        else { return nil }
        return section
    }
}
