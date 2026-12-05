import Foundation
import Journal
import Library
import Practice

/// The library the app has open and its journal: one for every window and
/// Settings, so a person added in Settings is the same record the window's
/// person menu reads.
@MainActor
final class OpenLibrary {
    let location: LibraryLocation
    let journal: Journal?

    private static var open: OpenLibrary?

    private init(location: LibraryLocation) {
        self.location = location
        journal = try? Journal(url: Journal.url(inLibrary: location.folder))
        // Chord changes drilled before chords were respelled keep counting.
        try? journal?.renameChanges(ChordChange.respelled)
        // A session left open when the app quit or crashed ends as
        // interrupted, keeping what was practiced. Only those started
        // before this opening: no window has started one yet.
        try? journal?.endUnfinishedSessions(startedBefore: .now)
    }

    /// The library chosen now, opened once and reused until the folder
    /// changes in Settings.
    static func current() -> OpenLibrary {
        let location = LibraryModel.currentLocation()
        if let open, open.location == location { return open }
        let library = OpenLibrary(location: location)
        open = library
        return library
    }
}
