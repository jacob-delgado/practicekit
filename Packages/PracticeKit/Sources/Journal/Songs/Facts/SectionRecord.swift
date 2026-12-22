import Foundation
import PracticeVocabulary
import SwiftData

/// A section of a song (Verse, Chorus), the same for everyone, which
/// history names one way: a step on it, a run over it, a review's part,
/// a goal on it. Changed in place, so a rename or a moved edge leaves
/// history naming it; removed while history names it, it is retired,
/// never deleted, and history goes on naming it.
@Model
final class SectionRecord {
    #Index<SectionRecord>([\.id])

    /// The section's identity, as the player and history name it.
    var id = UUID()
    /// The song it is a section of.
    var song: SongRecord
    var name = ""
    var startSeconds = 0.0
    var endSeconds = 0.0
    /// Whether a person confirmed it; a section suggested isn't until
    /// one does.
    var isConfirmed = false
    /// When it was removed from its song while history named it; nil
    /// while it is one of the song's sections.
    var retiredAt: Date?

    /// `section`, a section of `song`.
    init(_ section: SongSection, of song: SongRecord) {
        id = section.id.uuid
        self.song = song
        keep(section)
    }

    /// Keeps what `section` says of it: its name, its edges, and whether
    /// it was confirmed.
    func keep(_ section: SongSection) {
        name = section.name
        startSeconds = section.start
        endSeconds = section.end
        isConfirmed = section.isConfirmed
    }

    /// The section's identity, as history names it.
    var sectionID: SectionID { SectionID(id) }

    /// The section, as a value.
    var section: SongSection {
        SongSection(
            id: sectionID, name: name, start: startSeconds, end: endSeconds,
            isConfirmed: isConfirmed)
    }
}

extension SongRecord {
    /// Each of its sections' names now, retired ones too, by identity.
    var sectionNames: [SectionID: String] {
        Dictionary((sections ?? []).map { ($0.sectionID, $0.name) }) { _, later in later }
    }
}
