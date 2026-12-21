import Foundation
import PracticeVocabulary
import SwiftData

/// A song's lyrics, the same for everyone: imported or looked up, kept
/// line by line in place, and the mark a person's removal leaves, so they
/// aren't looked up again unasked.
extension Journal {
    /// `song`'s lyrics, in the order sung; nil while it has none, and for
    /// a song the journal has no record of.
    public func lyrics(of song: SongID) throws -> SongLyrics? {
        guard let record = try existingRecord(of: song) else { return nil }
        let lines = (record.lyricLines ?? []).sorted { $0.position < $1.position }.map(\.line)
        return lines.isEmpty ? nil : SongLyrics(lines: lines)
    }

    /// Whether a person removed `song`'s lyrics since they were last kept.
    public func lyricsWereRemoved(of song: SongID) throws -> Bool {
        try existingRecord(of: song)?.lyricsRemovedAt != nil
    }

    /// Keeps `lyrics` as `song`'s, for everyone, line by line in place:
    /// no longer removed. Throws ``Failure/songUnknown`` for a song not
    /// ready.
    public func keepLyrics(_ lyrics: SongLyrics, of song: SongID) throws {
        try write {
            let record = try record(of: song)
            let rows = Dictionary(
                (record.lyricLines ?? []).map { ($0.position, $0) },
                uniquingKeysWith: { first, _ in first })
            for (position, line) in lyrics.lines.enumerated() {
                if let row = rows[position] {
                    row.timeSeconds = line.time
                    row.text = line.text
                } else {
                    context.insert(LyricLine(line, at: position, of: record))
                }
            }
            for row in rows.values where row.position >= lyrics.lines.count { context.delete(row) }
            record.lyricsRemovedAt = nil
        }
    }

    /// Removes `song`'s lyrics, as a person did at `date`, and marks them
    /// removed, so they aren't looked up again unasked. Throws
    /// ``Failure/songUnknown`` for a song not ready.
    public func removeLyrics(of song: SongID, at date: Date = .now) throws {
        try write {
            let record = try record(of: song)
            for row in record.lyricLines ?? [] { context.delete(row) }
            record.lyricsRemovedAt = date
        }
    }
}
