import Foundation
import PracticeVocabulary

/// The library's songs as one read of their records gives them, after a
/// scan of its folders (``Journal/syncSongs(_:scanStartedAt:)``): what a
/// reload lists, names, offers to add again and shows in the Trash.
public struct LibrarySongs: Equatable, Sendable {
    /// The facts of the songs ready among the folders found, by ID: the
    /// songs the library lists, as ``Journal/songs(withIDs:)`` reads them.
    public let listed: [SongID: SongFacts]
    /// The folders found that the journal has no record of: songs
    /// PracticeKit has no details for, which Add Again lists
    /// (``Journal/addAgain(_:tab:at:)``).
    public let withoutDetails: Set<SongID>
    /// What each song ready or in the Trash is called, as
    /// ``Journal/songTitles()`` reads it.
    public let names: SongNames
    /// The songs moved to the Trash and not put back, the newest first,
    /// whether or not the Trash still holds their folders: which it does
    /// is ``TrashedSong/stillHeld(_:)``'s to say, away from the journal's
    /// actor.
    public let inTrash: [TrashedSong]
    /// The songs ready whose folders the scan didn't find: listed
    /// nowhere, unless the Trash holds their folders unnoted
    /// (``Journal/songsListed(among:scanStartedAt:findingInTheTrashBy:lookingInTheTrashBy:)``).
    public let notFound: Set<SongID>

    /// The songs `records` hold, with `folders` those a scan found, and
    /// `foundInTrash` those found in the Trash undated.
    init(_ records: [SongRecord], folders: Set<SongID>, foundInTrash: Set<SongID>) {
        var listed: [SongID: SongFacts] = [:]
        var titles: [SongID: String] = [:]
        var inTrash: [TrashedSong] = []
        var notFound: Set<SongID> = []
        for record in records {
            let song = record.songID
            let kind = SongRecord.State.Kind(rawValue: record.stateValue)
            if kind == .ready, folders.contains(song), listed[song] == nil {
                listed[song] = record.facts
            }
            if kind == .ready, !folders.contains(song) { notFound.insert(song) }
            if case .inTrash(let folder) = record.state {
                inTrash.append(
                    TrashedSong(
                        id: song, title: record.title, since: record.stateChangedAt,
                        folder: folder, arrival: foundInTrash.contains(song) ? .found : .moved))
            }
            // Named as songTitles() names: every record not importing.
            if kind != .importing, titles[song] == nil {
                titles[song] = record.title
            }
        }
        self.listed = listed
        withoutDetails = folders.subtracting(records.map(\.songID))
        names = SongNames(titles)
        self.inTrash = inTrash.sorted { $0.since > $1.since }
        self.notFound = notFound
    }
}

/// What a read of the library lists
/// (``Journal/songsListed(among:scanStartedAt:findingInTheTrashBy:lookingInTheTrashBy:)``):
/// its songs, those in the Trash Put Back can bring back, and those it
/// noted in the Trash itself, which every other window, Today and
/// Settings read again to list there too.
public struct LibraryRead: Equatable, Sendable {
    /// The songs, as their records give them.
    public let songs: LibrarySongs
    /// The songs in the Trash whose folders it still holds, the newest
    /// first.
    public let trashed: [TrashedSong]
    /// The songs this read found in the Trash unnoted, and noted there.
    public let notedInTrash: Set<SongID>
}
