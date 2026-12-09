import Foundation
import Journal
import Library
import Observation
import Practice

/// Saves a song's tempo, confirmed or corrected, everywhere it counts: in
/// the song's info beside it and, for everyone, in the journal's runs and
/// tempo goals at the old tempo, which move with it, so a run at half the
/// old tempo is still half speed. Every window then reads its songs again,
/// so Progress, the Journal and reports measure against the new tempo.
/// Shared with the player through the environment.
@MainActor
@Observable
final class TempoCorrector {
    @ObservationIgnored private let journal: Journal?

    /// Corrects tempos in `journal`'s runs and goals; with none, in the
    /// song's info alone.
    init(journal: Journal?) {
        self.journal = journal
    }

    /// Saves `info` as `song`'s, moving what the journal keeps at the old
    /// tempo on the song and its `sections`. Both are saved or neither.
    func save(_ info: SongInfo, for song: Song, sections: SongSections) throws {
        try info.save(to: SongInfo.url(in: song.folder), over: song.info) {
            guard let journal, let old = song.info.fullSpeedBPM, let new = info.fullSpeedBPM,
                let change = FullSpeedChange(from: old, to: new)
            else { return }
            try journal.rescaleTempos(
                ofSong: song.relativePath, items: Self.items(of: song, sections: sections),
                by: change)
        }
        NotificationCenter.default.post(name: .libraryChanged, object: nil)
    }

    /// The keys goals and reviews name `song` and its parts by.
    private static func items(of song: Song, sections: SongSections) -> Set<String> {
        Set(
            [PracticeItem.song(path: song.relativePath).key]
                + sections.all.map { PracticeItem.section(id: $0.id.uuidString).key })
    }
}
