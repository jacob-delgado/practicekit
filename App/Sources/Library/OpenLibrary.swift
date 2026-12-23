import Foundation
import Journal
import Library

/// The library the app has open: one for every window and Settings, so a
/// failure in one is said in all. Its journal is the app's, which
/// ``JournalHost`` holds.
@MainActor
final class OpenLibrary {
    let location: LibraryLocation
    /// What couldn't be done with the library or the journal, said in every
    /// window.
    let problems = LibraryProblems(journalFailure: OpenLibrary.journalFailure)

    /// How `error` failed in the journal, nil when it isn't one of the
    /// journal's: a change the store refused as invalid would be refused
    /// again, so nothing offers to try it again; a read of what the
    /// journal derives while it updates it waits, as its page does.
    static func journalFailure(_ error: any Error) -> LibraryProblems.JournalFailure? {
        switch error as? Journal.Failure {
        case .notSaved: .refusedAsInvalid
        case .derivedFactsUpdating: .updating
        case .some: .other
        case nil: nil
        }
    }

    private static var open: OpenLibrary?

    private init(location: LibraryLocation) {
        self.location = location
    }

    #if DEBUG
        /// A new, empty library in a temporary folder, for a preview, which
        /// must never show the person's own.
        static func empty() -> OpenLibrary {
            let folder = FileManager.default.temporaryDirectory.appending(
                path: "PracticeKit Preview \(UUID().uuidString)", directoryHint: .isDirectory)
            return OpenLibrary(location: LibraryLocation(folder: folder))
        }
    #endif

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
