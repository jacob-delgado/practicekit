import Foundation
import PracticeVocabulary

/// Fills in the library's missing cover art, one song at a time, pausing
/// between asks so Apple isn't asked too often (about 20 a minute).
public struct CoverArtFinder: Sendable {
    /// Keeps `cover`, found for `song`, unless the song has one now, as
    /// one a person chose while it was looked up: whether it kept it.
    public typealias Keep = @Sendable (_ cover: Data, _ song: Song) async throws -> Bool

    private let lookup: CoverArtLookup
    private let pause: Duration
    private let keep: Keep

    /// A finder using `lookup`, waiting `pause` before each ask, keeping
    /// what it finds by `keep`: the app's writes it in the song's turn,
    /// as a cover chosen is written, so it never lands over one.
    public init(
        lookup: CoverArtLookup, pause: Duration = .seconds(3),
        keep: @escaping Keep = { cover, song in try CoverArt.saveUnlessOne(cover, in: song.folder) }
    ) {
        self.lookup = lookup
        self.pause = pause
        self.keep = keep
    }

    /// Looks up each song with no artwork whose title and artist are known
    /// and that is due (see ``CoverArt/shouldLookUp(in:at:)``), keeping
    /// what is found, made again from its picture (``CoverArt/cover(from:)``),
    /// unless the song has a cover by then, and calling `found` after
    /// each kept. Stops when Apple is busy or the task is cancelled.
    /// Returns how many songs were given artwork.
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
                    guard try await keep(try CoverArt.cover(from: data), song) else { continue }
                    given += 1
                    await found(song)
                } else {
                    await notFound(song)
                }
            } catch is CancellationError {
                break
            } catch CoverArtLookup.Failure.busy {
                break
            } catch is CoverArt.Unreadable {
                // Apple's artwork isn't a picture: none to find, so the
                // song waits a month, as one Apple has nothing for.
                await notFound(song)
            } catch {
                // Unreachable, or an answer not read: left for next time.
                continue
            }
        }
        return given
    }
}
