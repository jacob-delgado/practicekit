import Foundation
import PracticeVocabulary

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
    /// is found, made again from its picture (``CoverArt/cover(from:)``),
    /// and calling `found` after each. Stops when Apple is busy or the
    /// task is cancelled. Returns how many songs were given artwork.
    @discardableResult
    public func findMissing(
        in songs: [Song], notFoundAt: [SongID: Date], at date: Date,
        found: @Sendable (Song) async -> Void = { _ in },
        notFound: @Sendable (Song) async -> Void = { _ in }
    ) async -> Int {
        var given = 0
        for song in songs where song.coverArt == nil {
            guard let artist = song.facts.artist, !artist.isEmpty,
                CoverArt.shouldLookUp(notFoundAt: notFoundAt[song.id], at: date)
            else { continue }
            do {
                try await Task.sleep(for: pause)
                let asked = CoverArtLookup.Song(
                    title: song.name, artist: artist, album: song.facts.album)
                if let data = try await lookup.artwork(for: asked) {
                    // Its picture alone: a file from the network carries
                    // what its server left in it, for every mix to carry.
                    try CoverArt.save(try CoverArt.cover(from: data), in: song.folder)
                    given += 1
                    await found(song)
                } else {
                    await notFound(song)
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
