import Foundation

/// Where a replacement put its song's mixes aside, noted in its working
/// folder until it ends (``ImportStaging/keep(_:naming:)`` or
/// ``ImportStaging/undo(_:)``), so a sweep after a crash can settle them:
/// the folder they went to, and the new tracks they weren't made from.
struct MixesAside: Codable, Equatable {
    /// The folder in the song's they were put aside in.
    let folder: String
    /// The folder of the new tracks, which they weren't made from.
    let newStems: String

    /// Mixes put aside in `earlier`, made before the tracks `newStems`.
    init(in earlier: URL, notMadeFrom newStems: URL) {
        folder = earlier.lastPathComponent
        self.newStems = newStems.lastPathComponent
    }

    /// Notes it in the working folder `working`.
    func write(in working: URL) throws {
        try JSONEncoder().encode(self).write(to: Self.file(in: working), options: .atomic)
    }

    /// What the working folder `working` notes; nil when nothing was put
    /// aside, or the note can't be read.
    static func read(in working: URL) -> Self? {
        do {
            return try JSONDecoder().decode(Self.self, from: Data(contentsOf: file(in: working)))
        } catch {
            // None noted, or lost with the power: nothing known to be aside.
            return nil
        }
    }

    /// Forgets the note in `working`, the replacement ended.
    static func forget(in working: URL) {
        FileManager.default.removeWorkingItem(at: file(in: working))
    }

    private static func file(in working: URL) -> URL {
        working.appending(path: "mixes-aside")
    }
}
