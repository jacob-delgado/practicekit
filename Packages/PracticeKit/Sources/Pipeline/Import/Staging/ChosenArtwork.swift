import Foundation
import Library
import PracticeVocabulary
import UniformTypeIdentifiers

/// A cover a person chooses for a library song from a file (Song ›
/// Choose Artwork…): a picture, or a song file that has artwork.
public struct ChosenArtwork: Sendable {
    /// Why a file chosen gives no cover.
    public enum Unusable: Error, Equatable, Sendable {
        /// A song file without artwork.
        case noArtwork
        /// A file ImageIO can't read whole as a picture.
        case notAPicture
        /// A song file whose artwork ImageIO can't read whole as a
        /// picture.
        case artworkNotAPicture
        /// The file couldn't be read: gone since it was chosen, or not
        /// read just now.
        case unreadable
    }

    let library: LibraryLocation
    let trashFolder: @Sendable (URL) -> URL?

    /// Covers chosen for the songs of `library`; `trashFolder` says where
    /// the Trash of an item's disk is.
    public init(
        library: LibraryLocation,
        trashFolder: @escaping @Sendable (URL) -> URL? = SongImporter.trashFolder
    ) {
        self.library = library
        self.trashFolder = trashFolder
    }

    /// The cover `file` gives, as a song's cover is kept
    /// (``CoverArt/cover(at:)``): for a song file, audio or video, the
    /// artwork it carries; for any other, the picture it is, as ImageIO
    /// reads more kinds of picture than are known as pictures.
    public static func cover(from file: URL) async throws(Unusable) -> Data {
        let path = file.path(percentEncoded: false)
        guard FileManager.default.isReadableFile(atPath: path) else { throw .unreadable }
        let type: UTType?
        do {
            type = try file.resourceValues(forKeys: [.contentTypeKey]).contentType
        } catch {
            throw .unreadable
        }
        guard let type, type.conforms(to: .audiovisualContent) else {
            do {
                return try CoverArt.cover(at: file)
            } catch {
                throw .notAPicture
            }
        }
        let artwork: Data?
        do {
            artwork = try await SongTags.artwork(of: file)
        } catch {
            throw .unreadable
        }
        guard let artwork else { throw .noArtwork }
        do {
            return try CoverArt.cover(from: artwork)
        } catch {
            throw .artworkNotAPicture
        }
    }

    /// What putting a cover in changed in its song's folder.
    public struct Change: Equatable, Sendable {
        /// The cover it replaced, if any, for Undo to put back.
        public let replaced: Data?
        /// The cover it wrote, as the library lists it; nil where it took
        /// the cover away.
        public let cover: CoverArtFile?
    }

    /// Puts `cover` in as the cover of the song `song`, or takes its
    /// cover away for nil, in the song's turn (``SongSaves``), as an
    /// import's save writes one. Never makes the song's folder: a song
    /// gone stays gone.
    public func replaceCover(
        of song: SongID, with cover: Data?
    ) async throws(SongImporter.ArtworkFailure) -> Change {
        let folder = SongFolder.folder(of: song, in: library)
        do {
            return try await SongSaves.shared.oneAtATime(.tracks(of: song)) {
                try Self.replaceCover(in: folder, with: cover)
            }
        } catch {
            throw .writing(error, in: folder, of: library, trashFolder: trashFolder)
        }
    }

    /// Keeps `cover`, found online for the song `song`, as its cover
    /// unless it has one now, in the song's turn (``SongSaves``), as a
    /// cover chosen is written: one a person chose while it was looked
    /// up is never replaced. Returns whether it kept it.
    public func keepFound(_ cover: Data, of song: SongID) async throws -> Bool {
        let folder = SongFolder.folder(of: song, in: library)
        return try await SongSaves.shared.oneAtATime(.tracks(of: song)) {
            try CoverArt.saveUnlessOne(cover, in: folder)
        }
    }

    /// Covers written one after another, each once the one asked before
    /// it is written, in the order asked: a quick Undo and Redo of a
    /// cover would otherwise race to the disk, and leave the one undone.
    @MainActor
    public final class Writes {
        /// One cover written: `song`'s put in, or taken away for nil.
        public typealias Write =
            @Sendable (_ song: SongID, _ cover: Data?) async -> Result<
                Change, SongImporter.ArtworkFailure
            >

        private let write: Write
        private var last: Task<Result<Change, SongImporter.ArtworkFailure>, Never>?

        /// Writes `artwork`'s covers in turn
        /// (``ChosenArtwork/replaceCover(of:with:)``).
        public convenience init(_ artwork: ChosenArtwork) {
            self.init { song, cover in
                do throws(SongImporter.ArtworkFailure) {
                    return .success(try await artwork.replaceCover(of: song, with: cover))
                } catch {
                    return .failure(error)
                }
            }
        }

        /// Writes covers in turn by `write`: a test's, to hold one write
        /// and see the next wait for it.
        public init(writingBy write: @escaping Write) {
            self.write = write
        }

        /// Puts `cover` in as the cover of `song`, or takes it away for
        /// nil, once every write asked before is done, whether it worked
        /// or not.
        public func replaceCover(
            of song: SongID, with cover: Data?
        ) -> Task<Result<Change, SongImporter.ArtworkFailure>, Never> {
            let before = last
            let write = write
            let written = Task { () -> Result<Change, SongImporter.ArtworkFailure> in
                _ = await before?.value
                return await write(song, cover)
            }
            last = written
            return written
        }
    }

    /// Why a cover chosen wasn't saved (``replaceCover(of:with:)``), and
    /// what to do, under the alert's title, "Couldn't Save the Artwork":
    /// Try Again ends the sentence where trying again can work
    /// (``SongImporter/ArtworkFailure/canTryAgain``).
    public static func unsaved(_ failure: SongImporter.ArtworkFailure, of song: String) -> String {
        switch failure {
        case .libraryGone:
            "PracticeKit can't reach your library. If it's on an external drive, connect the drive, then choose Try Again."
        case .songInTheTrash:
            "“\(song)” is in the sidebar's Trash. Put Back takes it out and saves its artwork."
        case .songGone:
            "The song was moved out of your library or deleted, so there's nowhere to keep its artwork."
        case .diskFull:
            "There isn't enough free space on your library's disk for it. Make room, then choose Try Again."
        case .unwritable, .missing, .unreadable, .noArtwork:
            "It couldn't be written in your library. \(LibraryLocation.checkTheFolder) Then choose Try Again."
        }
    }

    private static func replaceCover(in folder: URL, with cover: Data?) throws -> Change {
        guard FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let old = try CoverArt.names.lazy.map { folder.appending(path: $0) }
            .first { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
            .map { try Data(contentsOf: $0) }
        guard let cover else {
            for name in CoverArt.names {
                do {
                    try FileManager.default.removeItem(at: folder.appending(path: name))
                } catch CocoaError.fileNoSuchFile {
                    // None under this name, as a song has one cover at most.
                }
            }
            return Change(replaced: old, cover: nil)
        }
        try CoverArt.save(cover, in: folder)
        let written = folder.appending(path: CoverArt.fileName(for: cover))
        return Change(replaced: old, cover: CoverArtFile(at: written))
    }
}
