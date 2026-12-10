import Foundation

/// A person's song: placed once, and with one date it came into Can play.
struct PersonSong: Hashable {
    let personID: UUID
    let songPath: String
}

extension SongProgress {
    /// Where this song is, with another record of it taken in: `status`
    /// as of `date`. The later word on where it is stands, and it first
    /// reached Can play the earlier time either says.
    func takeLater(_ status: Status, at date: Date, canPlaySince other: Date?) {
        if date > changedAt {
            statusValue = status.rawValue
            changedAt = date
        }
        canPlaySince = [canPlaySince, other].compactMap(\.self).min()
    }
}
