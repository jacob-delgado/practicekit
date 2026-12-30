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
    /// it had and no longer has retired while history or someone's rig
    /// names it, so a step, a run or a goal on it still names it, and
    /// deleted otherwise. One retired that comes back, as with Undo, is
    /// one of the song's again, with everyone's rig for it,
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
    /// same part of the song, within a bar of each edge, as the player
    /// looks for them, and as ``setSections(_:of:leeway:at:)`` matches
    /// (``SongSection/isSamePart(as:leeway:)``): `barSeconds` gives a
    /// bar's length over a stretch of the song, where it lies, and a
    /// guess's edge is judged by at least ``SongSections/guessLeeway(bar:)``.
    /// The rest are added as found, but for an edge a section of the
    /// person's beside it in the song's form reaches under a bar across,
    /// and more than a bar past: that edge meets theirs, as it would had
    /// they saved it after (``SongSections/meetingSaved(_:amid:leeway:)``).
    /// One around a part of theirs, or around a spot of theirs across its
    /// edge, is kept whole. Throws ``Failure/songUnknown`` for a song not
    /// ready.
    @discardableResult
    public func keepFoundSections(
        _ found: [SongSection], of song: SongID,
        barSeconds: (ClosedRange<Double>) -> Double, at date: Date = .now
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
                let bar = barSeconds(section.range)
                let leeway = SongSections.guessLeeway(bar: bar)
                if current.samePart(as: section, leeway: leeway) != nil { continue }
                if let match = retired.samePart(as: section, leeway: leeway) {
                    byID[match.id]?.retiredAt = nil
                    retired.remove(match.id)
                    current.add(match)
                    continue
                }
                let met = current.meetingSaved(section, amid: found, leeway: bar)
                context.insert(SectionRecord(met, of: record))
                current.add(met)
            }
            record.sectionsFoundAt = date
            return true
        }
    }

    /// Retires `section` at `date` while a row names it, and deletes it
    /// otherwise: history, and everyone's choice about it, their rig for
    /// it, kept for it to come back to, as with Undo. Each link to a
    /// section is counted, as `oneWayLinks` lists them.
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
