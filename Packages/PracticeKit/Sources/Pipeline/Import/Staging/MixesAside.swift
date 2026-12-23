import Foundation
import Library

/// Where a replacement put its song's mixes aside, noted in its working
/// folder until it ends (``ImportStaging/keep(_:naming:)`` or
/// ``ImportStaging/undo(_:)``), so a sweep after a crash can settle them:
/// the folder they went to, and the new tracks they weren't made from.
/// The note is a file a sweep reads back, so it holds names, never
/// paths, and one naming anything but a folder of earlier mixes and a
/// folder of tracks is unreadable.
struct MixesAside: Equatable {
    /// The folder in the song's they were put aside in, a name
    /// ``SongFolder/earlierMixes(in:)`` gives.
    let folder: String
    /// The ID of the new tracks' folder, which they weren't made from.
    let newStemsID: UUID
    /// The new tracks' folder's name, as noted.
    private let newStems: String

    /// The note as written: names alone.
    private struct Note: Codable {
        let folder: String
        let newStems: String
    }

    /// Mixes put aside in `earlier`, made before the tracks `newStems`;
    /// nil for folders not named so.
    init?(in earlier: URL, notMadeFrom newStems: URL) {
        self.init(Note(folder: earlier.lastPathComponent, newStems: newStems.lastPathComponent))
    }

    private init?(_ note: Note) {
        guard SongFolder.isEarlierMixes(note.folder), !note.newStems.contains("/"),
            let newStemsID = SongFolder.stemsID(of: URL(filePath: note.newStems))
        else { return nil }
        folder = note.folder
        newStems = note.newStems
        self.newStemsID = newStemsID
    }

    /// Notes it in the working folder `working`.
    func write(in working: URL) throws {
        let note = Note(folder: folder, newStems: newStems)
        try JSONEncoder().encode(note).write(to: Self.file(in: working), options: .atomic)
    }

    /// What the working folder `working` notes; nil when nothing was put
    /// aside, or the note can't be read or names anything else.
    static func read(in working: URL) -> Self? {
        let note: Note
        do {
            note = try JSONDecoder().decode(Note.self, from: Data(contentsOf: file(in: working)))
        } catch {
            // None noted, or lost with the power: nothing known to be aside.
            return nil
        }
        return Self(note)
    }

    /// Forgets the note in `working`, the replacement ended.
    static func forget(in working: URL) {
        FileManager.default.removeWorkingItem(at: file(in: working))
    }

    private static func file(in working: URL) -> URL {
        working.appending(path: "mixes-aside")
    }
}
