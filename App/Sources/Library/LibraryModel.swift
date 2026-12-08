import Foundation
import Library
import Navigation
import Observation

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
}

/// The songs in the user's library and which one is selected.
@MainActor
@Observable
final class LibraryModel {
    let location: LibraryLocation
    private(set) var songs: [Song] = []
    private(set) var loadError: String?
    private(set) var history = History<SidebarItem>(start: .today)

    /// The screen showing; choosing one is a visit Back can return from.
    var selection: SidebarItem? {
        get { history.current }
        set { history.visit(newValue) }
    }

    func goBack() { history.goBack() }
    func goForward() { history.goForward() }

    /// The songs of the library at `location`.
    init(location: LibraryLocation) {
        self.location = location
    }

    /// Where the library is: a synthesized one under UI test, else the folder
    /// chosen in Settings, else ~/Music/PracticeKit.
    static func currentLocation(fileManager: FileManager = .default) -> LibraryLocation {
        #if DEBUG
            if let folder = UITestLibrary.folder { return LibraryLocation(folder: folder) }
        #endif
        if let chosen = UserDefaults.standard.string(forKey: AppSettings.libraryFolder),
            !chosen.isEmpty
        {
            return LibraryLocation(folder: URL(filePath: chosen, directoryHint: .isDirectory))
        }
        let music =
            fileManager.urls(for: .musicDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appending(path: "Music")
        return LibraryLocation.standard(musicFolder: music)
    }

    var selectedSong: Song? {
        guard case .song(let id) = selection else { return nil }
        return songs.first { $0.id == id }
    }

    /// Reads the songs again, after an import or a deletion in Settings.
    func reload() {
        do {
            songs = try LibraryScanner.songs(in: location)
            loadError = nil
        } catch {
            loadError = "The library folder could not be read."
        }
    }
}

extension Notification.Name {
    /// Songs were added to, deleted from or changed in the library outside
    /// the window's list (Settings deleted stems, a player corrected a
    /// song's tempo), so its song list should be read again.
    static let libraryChanged = Notification.Name("PracticeKitLibraryChanged")
}
