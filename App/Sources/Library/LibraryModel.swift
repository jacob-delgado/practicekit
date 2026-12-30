import Foundation
import Journal
import Library
import Navigation
import Observation
import Pipeline
import PracticeVocabulary
import Tabs

/// What the sidebar can show in the detail area.
enum SidebarItem: Hashable {
    case play
    case today
    case progress
    case journal
    case importSongs
    case learn
    case quiz
    case setlists
    case song(Song.ID)
    case trashed(Song.ID)
}

/// The songs in the user's library, as its folders and the journal's
/// facts of them together say, and which one is selected.
@MainActor
@Observable
final class LibraryModel {
    let location: LibraryLocation
    /// What the journal keeps of the songs: their titles, tags, length
    /// and tracks.
    @ObservationIgnored private let journal: Journal
    /// The songs, once the library is first read: until then a screen
    /// waits rather than say there are none.
    private(set) var listing = SongListing.notYetRead
    /// What each song the journal knows is called, listed or gone from
    /// the library, as its practice still names it: read with the songs.
    private(set) var names = SongNames()
    private let problems: LibraryProblems
    private(set) var history: History<SidebarItem>
    /// The read of the songs under way, given up for a later one.
    @ObservationIgnored private var reading: Task<Void, Never>?
    /// Add Again's way through the songs, given up by Stop or as the
    /// window closes.
    @ObservationIgnored private var addingAgain: Task<Void, Never>?
    /// The song folders of the library the journal has no details for,
    /// and Add Again's way through them.
    private(set) var withoutDetails = SongsWithoutDetails()
    /// The songs in the Trash that Put Back can bring back, read with the
    /// songs.
    private(set) var trashed: [TrashedSong] = []
    /// When the window began reading its library, as it opened: what the
    /// first read shows counts from it, however often it is shown again.
    let readingSince = ContinuousClock.now

    /// The screen showing; choosing one is a visit Back can return from.
    var selection: SidebarItem? {
        get { history.current }
        set { history.visit(newValue) }
    }

    func goBack() { history.goBack() }
    func goForward() { history.goForward() }

    /// The songs of the library at `location`, as `journal` knows them,
    /// whose reads that fail are said by `problems`, showing `start`
    /// first: Today, as a window opens.
    init(
        location: LibraryLocation, journal: Journal, problems: LibraryProblems,
        showing start: SidebarItem? = .today
    ) {
        self.location = location
        self.journal = journal
        self.problems = problems
        history = History(start: start)
    }

    /// Where the library is: a synthesized one under UI test, else the folder
    /// chosen in Settings, else ~/Music/PracticeKit (a Debug build's own,
    /// ~/Music/PracticeKit Debug).
    static func currentLocation(fileManager: FileManager = .default) -> LibraryLocation {
        #if DEBUG
            if let folder = UITestLibrary.folder { return LibraryLocation(folder: folder) }
        #endif
        if let chosen = AppSettings.store.string(forKey: AppSettings.libraryFolder),
            !chosen.isEmpty
        {
            return LibraryLocation(folder: URL(filePath: chosen, directoryHint: .isDirectory))
        }
        let music =
            fileManager.urls(for: .musicDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appending(path: "Music")
        #if DEBUG
            return LibraryLocation.standard(musicFolder: music, build: .debug)
        #else
            return LibraryLocation.standard(musicFolder: music)
        #endif
    }

    /// The songs listed: none until the library is first read.
    var songs: [Song] { listing.songs }

    var selectedSong: Song? {
        guard case .song(let id) = selection else { return nil }
        return songs.first { $0.id == id }
    }

    /// The song in the Trash chosen in the sidebar, if one is.
    var selectedTrashed: TrashedSong? {
        guard case .trashed(let id) = selection else { return nil }
        return trashed.first { $0.id == id }
    }

    /// Reads the songs again, after an import or a deletion in Settings:
    /// the library's folders away from the main thread, each a folder to
    /// list, then what the journal keeps of them. A song whose import a
    /// crash cut short once its folder was in is finished as it is found
    /// (``Journal/syncSongs(_:scanStartedAt:)``), and one whose folder a
    /// crash left in the Trash before its move was noted is listed there
    /// (``AppTrash/songFolders(of:)``); a folder the journal
    /// knows nothing of isn't listed, but offered to add again once every
    /// folder could be opened. A read begun earlier is given up for
    /// this one, changing nothing. A folder of the library that can't be
    /// opened is skipped and named, and a library that can't be read at
    /// all is said, the songs listed kept, or none listed if it was never
    /// read; Try Again reads it again.
    func reload() {
        reading?.cancel()
        reading = Task { await read() }
    }

    private func read() async {
        let location = location
        let problem = LibraryProblems.Problem.songsNotListed(by: ObjectIdentifier(self))
        // Try Again reads anew through reload(), so a read begun since
        // gives the retry up as it gives up any older read.
        let readAgain: @MainActor () -> Void = { [weak self] in self?.reload() }
        let listed = await problems.attempt(problem, beginAgain: readAgain) { [weak self] in
            #if DEBUG
                await UITestLibrary.holdReadIfAsked()
            #endif
            let scanStartedAt = Date.now
            let scan: LibraryScanner.Scan
            do {
                scan = try await LibraryScanner.scanInBackground(in: location)
            } catch _ where Task.isCancelled {
                // Given up for a later read, which says how that went.
                return
            }
            guard let self else { return }
            let read: LibraryRead
            do {
                read = try await journal.songsListed(
                    among: scan.ids, scanStartedAt: scanStartedAt,
                    findingInTheTrashBy: AppTrash.songFolders(of: location))
            } catch is CancellationError {
                // Given up for a later read: that read shows what it
                // finds, this one nothing.
                return
            }
            let songs = read.songs
            listing = .listed(scan.songs(knowing: songs.listed))
            names = songs.names
            trashed = read.trashed
            // A song noted in the Trash here is listed there by every
            // window, Today and Settings, read again; that read notes
            // nothing more.
            if !read.notedInTrash.isEmpty {
                NotificationCenter.default.post(name: .libraryChanged, object: nil)
            }
            followPutBack()
            guard scan.unopenedFolders.isEmpty else {
                throw LibraryProblems.FoldersNotOpened(scan.unopenedFolders, in: location.folder)
            }
            withoutDetails.found(scan.folders.filter { songs.withoutDetails.contains($0.id) })
        }
        if !listed, !Task.isCancelled { listing = listing.afterFailedRead() }
    }

    /// Opens a song chosen in the Trash once a read lists it, put back
    /// by any command, window or Edit › Undo: till then it shows as in
    /// the Trash, not as no song at all. One put back from a row not
    /// chosen leaves the window where it was, as Finder's Put Back does.
    private func followPutBack() {
        guard case .trashed(let id) = selection, songs.contains(where: { $0.id == id })
        else { return }
        selection = .song(id)
    }

    /// Adds every song found without details again, one at a time, each
    /// listed in every window once its tracks are heard again: named from
    /// its mixes, its tab kept if one is beside it. A song whose tracks
    /// can't be read is left, said so, to try again. Stop, or the window
    /// closing, gives up the rest (``stopAddingAgain()``).
    func addAgain() {
        do {
            try withoutDetails.beginAdding()
        } catch {
            // The notice offers Add Again only when it applies.
            return Mistake.report("Add Again was refused: \(error)")
        }
        addingAgain = Task { [weak self] in
            // The model held for one song at a time, so a window that
            // closes lets it go between them.
            while !Task.isCancelled, let folder = self?.nextToAddAgain() {
                await self?.add(folder)
            }
            self?.endAddingAgain()
        }
    }

    /// The next song for Add Again to add, nil once none is left: one
    /// another window listed meanwhile is passed over
    /// (`SongsWithoutDetails.nextToAdd()`).
    private func nextToAddAgain() -> SongFolderFound? {
        do {
            return try withoutDetails.nextToAdd()
        } catch {
            // Only Add Again's task asks, while it adds.
            Mistake.report("Add Again ended while it handed out songs: \(error)")
            return nil
        }
    }

    /// Gives Add Again up, the song being read with it: the notice offers
    /// the songs left again.
    func stopAddingAgain() {
        addingAgain?.cancel()
    }

    /// Adds the song in `folder` again, telling every window the library
    /// changed, so each lists it; or leaves it named, said, unless Add
    /// Again was given up as its tracks were read.
    private func add(_ folder: SongFolderFound) async {
        let added = await addOne(folder)
        do {
            if added {
                try withoutDetails.added(folder.id)
                NotificationCenter.default.post(name: .libraryChanged, object: nil)
            } else if !Task.isCancelled {
                try withoutDetails.couldNotAdd()
            }
        } catch {
            Mistake.report("Add Again ended while it added: \(error)")
        }
    }

    /// Ends Add Again: given up, the notice offers the songs left again;
    /// done, it goes, or says which it couldn't add.
    private func endAddingAgain() {
        do {
            if Task.isCancelled {
                try withoutDetails.stopped()
            } else {
                try withoutDetails.finished()
            }
        } catch {
            Mistake.report("Add Again ended while it wasn't adding: \(error)")
        }
    }

    /// Adds the song in `folder` again, returning whether it could.
    private func addOne(_ folder: SongFolderFound) async -> Bool {
        do {
            let (found, tab) = try await Self.foundAgain(folder)
            try journal.addAgain(found, tab: tab)
            return true
        } catch {
            // Its tracks couldn't be read, or the journal couldn't keep it:
            // left without details, and said so, for Add Again to try
            // again; a journal that closed shows its own screen. Given
            // up, it is offered again, unsaid.
            return false
        }
    }

    /// What `folder` holds of its song, and its tab, read away from the
    /// main actor: its tracks are read whole.
    @concurrent
    private nonisolated static func foundAgain(
        _ folder: SongFolderFound
    ) async throws -> (FoundSong, AdoptedTab?) {
        (try await SongFoundAgain.found(in: folder), SongTab.foundAgain(in: folder.folder))
    }

    /// Puts the notice of songs without details away, until another is
    /// found.
    func putAwayWithoutDetails() {
        do {
            try withoutDetails.putAway()
        } catch {
            // The notice offers no Dismiss while Add Again adds.
            Mistake.report("Putting the notice away was refused: \(error)")
        }
    }

    /// Fills in the songs' missing cover art as `finder` finds it, the
    /// songs listed again as art arrives: a song a lookup found none for
    /// waits a month, as the journal notes for everyone.
    func findMissingCoverArt(using finder: CoverArtFinder, at date: Date = .now) async {
        let songs = songs
        let notFoundAt: [Song.ID: Date]
        do {
            notFoundAt = try journal.coverArtNotFoundAt(of: Set(songs.map(\.id)))
        } catch {
            // Nothing is asked of Apple blind; the journal's own screen says
            // why it can't be read, and the next round asks.
            return
        }
        await finder.findMissing(in: songs, notFoundAt: notFoundAt, at: date) { [weak self] _ in
            await self?.reload()
        } notFound: { [weak self] song in
            await self?.noteCoverArtNotFound(of: song.id, at: date)
        }
    }

    /// Notes that a lookup at `date` found no cover art for `song`. A note
    /// that can't be kept means the song is looked up again next time,
    /// which is all the note saves.
    private func noteCoverArtNotFound(of song: Song.ID, at date: Date) {
        do {
            try journal.noteCoverArtNotFound(of: song, at: date)
        } catch {
            // Looked up again next time: see above.
        }
    }
}

extension Notification.Name {
    /// Songs were added to, deleted from or changed in the library outside
    /// the window's list (Settings deleted stems, a player corrected a
    /// song's tempo), so its song list should be read again.
    static let libraryChanged = Notification.Name("PracticeKitLibraryChanged")
}
