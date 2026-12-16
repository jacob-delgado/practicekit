import Foundation

/// Fills in the library's missing cover art, one song at a time, pausing
/// between asks so Apple isn't asked too often (about 20 a minute).
public struct CoverArtFinder: Sendable {
    private let lookup: CoverArtLookup
    private let pause: Duration

    /// A finder using `lookup`, waiting `pause` before each ask.
    public init(lookup: CoverArtLookup, pause: Duration = .seconds(3)) {
        self.lookup = lookup
        self.pause = pause
    }

    /// Looks up each song with no artwork whose title and artist are known
    /// and that is due (see ``CoverArt/shouldLookUp(in:at:)``), saving what
    /// is found and calling `found` after each. Stops when Apple is busy or
    /// the task is cancelled. Returns how many songs were given artwork.
    @discardableResult
    public func findMissing(
        in songs: [Song], at date: Date, found: @Sendable (Song) async -> Void = { _ in }
    ) async -> Int {
        var given = 0
        for song in songs where song.coverArt == nil {
            guard let title = song.info.title, let artist = song.info.artist, !artist.isEmpty,
                CoverArt.shouldLookUp(in: song.folder, at: date)
            else { continue }
            do {
                try await Task.sleep(for: pause)
                let asked = CoverArtLookup.Song(
                    title: title, artist: artist, album: song.info.album)
                if let data = try await lookup.artwork(for: asked) {
                    try CoverArt.save(data, in: song.folder)
                    given += 1
                    await found(song)
                } else {
                    CoverArt.noteNotFound(in: song.folder, at: date)
                }
            } catch is CancellationError {
                break
            } catch CoverArtLookup.Failure.busy {
                break
            } catch {
                // Unreachable or unreadable: left for the next time.
                continue
            }
        }
        return given
    }
}
