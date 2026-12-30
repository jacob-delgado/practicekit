import Foundation
import Library

/// The mixes an export gave their song's new artwork, and those it
/// couldn't, which keep the artwork they had.
struct ArtworkGiven {
    /// The mixes given it.
    var given: [URL] = []
    /// The mixes that couldn't be.
    var notPut: [URL] = []

    static func += (lhs: inout Self, rhs: Self) {
        lhs.given += rhs.given
        lhs.notPut += rhs.notPut
    }
}

/// A song's mixes made before its artwork changed, given it.
extension SongExporter {
    /// The mixes of `song` made before its artwork was written
    /// (``Options/madeBeforeTheArtwork(of:)``), by variant, each where it
    /// is. Throws ``Failure/mixesNotRead`` when its mixes folder can't be
    /// read.
    func madeBeforeTheArtwork(of song: Song) throws -> [(variant: ExportVariant, file: URL)] {
        let mixes = SongFolder.mixes(in: song.folder)
        return try options.madeBeforeTheArtwork(of: song).map {
            ($0.variant, mixes.appending(path: $0.file))
        }
    }

    /// Gives `mixes`, by variant, the song's artwork `tags` carries, on
    /// each, its audio left as it is: none where the song's cover can't
    /// go in a mix, as a song with none gives none. A mix that can't be
    /// retagged keeps the artwork it had, to say, and the next export
    /// tries it again, as it is still older than the artwork. Stopped,
    /// it returns those given it so far.
    func giveArtwork(
        _ tags: MixTags, to mixes: [(variant: ExportVariant, file: URL)]
    ) async -> ArtworkGiven {
        guard tags.hasPicture else { return ArtworkGiven() }
        var artwork = ArtworkGiven()
        for (variant, mix) in mixes {
            guard !Task.isCancelled else { break }
            do {
                try await retag(mix, as: mix, variant: variant, tags: tags)
                artwork.given.append(mix)
            } catch {
                // Kept as it was, with the artwork it had: said at the end.
                artwork.notPut.append(mix)
            }
        }
        return artwork
    }

    /// Gives the song its artwork where it changed as `song` exported,
    /// read again once its mixes are made, as a cover chosen or found
    /// meanwhile: to `made`, the mixes this export made or renamed with
    /// the artwork it read first, even once the export is stopped, as a
    /// mix made then is never older than the artwork to be given it
    /// later; and to those made before, now older than the artwork.
    /// None where it didn't change. Those this export made count as made,
    /// so only one it couldn't give the artwork is said.
    func artworkChanged(
        since song: Song, on made: [(variant: ExportVariant, file: URL)]
    ) async -> ArtworkGiven {
        let now = song.withCoverAsSaved()
        guard now.coverArt != song.coverArt else { return ArtworkGiven() }
        let tags = MixTags(now)
        let again = await Task { await giveArtwork(tags, to: made) }.value
        let ours = Set(made.map(\.file))
        let earlier: [(variant: ExportVariant, file: URL)]
        do {
            earlier = try madeBeforeTheArtwork(of: now).filter { !ours.contains($0.file) }
        } catch {
            // Its mixes folder can't be read now: those made before this
            // export are older than the artwork still, for the next.
            earlier = []
        }
        var artwork = await giveArtwork(tags, to: earlier)
        artwork.notPut += again.notPut
        return artwork
    }
}

extension Song {
    /// The song with its cover as its folder holds it now, rather than
    /// as the library listed it.
    func withCoverAsSaved() -> Song {
        Song(
            id: id, folder: folder, stems: stems, facts: facts,
            coverArt: CoverArt.file(in: folder))
    }
}

extension SongExporter.Options {
    /// The mixes of `song` these options keep that were made before its
    /// artwork was written, carrying the artwork it had then, by
    /// variant, each a file's name in its mixes folder: those an export
    /// gives the artwork, never making them again. None where these
    /// options make every mix again, or their format carries no
    /// artwork. Throws ``SongExporter/Failure/mixesNotRead`` when the
    /// song's mixes folder can't be read.
    func madeBeforeTheArtwork(
        of song: Song
    ) throws -> [(variant: ExportVariant, file: String)] {
        guard !replacesExisting, MixTags.carriesCover(format),
            let written = song.coverArt?.written
        else { return [] }
        let mixes = song.folder.appending(path: "mixes")
        let variants = ExportVariant.all(transpose: transpose, speeds: slowerSpeeds)
        return try made(for: song).compactMap { name in
            // One dated as the artwork may be older, on a disk that keeps
            // times to two seconds: given it once more at worst, as its
            // retag dates it anew.
            guard Self.written(mixes.appending(path: name)).map({ $0 <= written }) == true,
                let variant = variants.first(where: {
                    $0.names(name, fileExtension: format.fileExtension)
                })
            else { return nil }
            return (variant, name)
        }
    }

    /// When `file` was last written; nil when that can't be read.
    private static func written(_ file: URL) -> Date? {
        do {
            return try file.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate
        } catch {
            // Gone since its folder was read, or unreadable: not said to
            // be older than the artwork, which would only be a guess.
            return nil
        }
    }
}
