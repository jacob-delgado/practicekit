import Foundation
import SwiftData

/// A person's song: placed once, and with one date it came into Can play.
struct PersonSong: Hashable {
    let personID: UUID
    let songPath: String
}

extension SongProgress {
    /// Where this song is, with another record of it taken in: `status`
    /// as of `date`. The later word on where it is stands, and it first
    /// reached Can play the earlier time either says. Returns whether the
    /// other record was the later word.
    @discardableResult
    func takeLater(_ status: Status, at date: Date, canPlaySince other: Date?) -> Bool {
        canPlaySince = [canPlaySince, other].compactMap(\.self).min()
        guard date > changedAt else { return false }
        statusValue = status.rawValue
        changedAt = date
        return true
    }
}

extension Journal {
    /// The name the journal's one-time tidy of songs placed twice goes by.
    static let songsPlacedOnceTidy = "placeEachSongOnce"

    /// Places each person's song once. A restore could add a second
    /// record of a song the journal had placed under another id, and which
    /// counted then depended on the order the store lists them in.
    func placeEachSongOnce() throws {
        var placed: [PersonSong: SongProgress] = [:]
        for progress in try context.fetch(FetchDescriptor<SongProgress>()) {
            guard let person = progress.person else { continue }
            let song = PersonSong(personID: person.id, songPath: progress.songPath)
            guard let kept = placed[song] else {
                placed[song] = progress
                continue
            }
            kept.takeLater(
                progress.status, at: progress.changedAt, canPlaySince: progress.canPlaySince)
            context.delete(progress)
        }
    }
}
