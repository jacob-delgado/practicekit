import Foundation
import Library
import Navigation
import Observation

/// What the sidebar can show in the detail area.
enum SidebarItem: Hashable {
    case today
    case journal
    case importSongs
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

    /// The user's library, ~/Music/PracticeKit, or a synthesized one under UI test.
    init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        fileManager: FileManager = .default
    ) {
        #if DEBUG
            if let folder = UITestLibrary.make(from: environment) {
                location = LibraryLocation(folder: folder)
                return
            }
        #endif
        let music =
            fileManager.urls(for: .musicDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appending(path: "Music")
        location = LibraryLocation.standard(musicFolder: music)
    }

    var selectedSong: Song? {
        guard case .song(let id) = selection else { return nil }
        return songs.first { $0.id == id }
    }

    func reload() {
        do {
            songs = try LibraryScanner.songs(in: location)
            loadError = nil
        } catch {
            loadError = "The library folder could not be read."
        }
    }
}
