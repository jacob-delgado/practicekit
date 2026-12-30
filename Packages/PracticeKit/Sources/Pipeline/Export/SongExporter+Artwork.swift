import Foundation
import Library

/// A song's mixes made before its artwork changed, given it.
extension SongExporter {
    /// Gives the song `tags` tags its artwork, changed since some of its
    /// mixes were made (``Options/madeBeforeTheArtwork(of:)``), on each
    /// of those, its audio left as it is: none where the song's cover
    /// can't go in a mix, as a song with none gives none. A mix that
    /// can't be retagged keeps the artwork it had, to say, and the next
    /// export tries it again, as it is still older than the artwork.
    /// Stopped, it returns those given it so far.
    func giveArtwork(_ tags: MixTags) async throws -> (given: [URL], notPut: [URL]) {
        guard tags.hasPicture else { return ([], []) }
        let mixes = SongFolder.mixes(in: tags.song.folder)
        var given: [URL] = []
        var notPut: [URL] = []
        for (variant, name) in try options.madeBeforeTheArtwork(of: tags.song) {
            guard !Task.isCancelled else { break }
            let mix = mixes.appending(path: name)
            do {
                try await retag(mix, as: mix, variant: variant, tags: tags)
                given.append(mix)
            } catch {
                // Kept as it was, with the artwork it had: said at the end.
                notPut.append(mix)
            }
        }
        return (given, notPut)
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
            guard Self.written(mixes.appending(path: name)).map({ $0 < written }) == true,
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
