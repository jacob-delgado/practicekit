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

    /// Puts `cover` in as the cover of the song `song`, or takes its
    /// cover away for nil, in the song's turn (``SongSaves``), as an
    /// import's save writes one; returns the cover it replaced, if any,
    /// for Undo to put back. Never makes the song's folder: a song gone
    /// stays gone.
    public func replaceCover(
        of song: SongID, with cover: Data?
    ) async throws(SongImporter.ArtworkFailure) -> Data? {
        let folder = SongFolder.folder(of: song, in: library)
        do {
            return try await SongSaves.shared.oneAtATime(.tracks(of: song)) {
                try Self.replaceCover(in: folder, with: cover)
            }
        } catch {
            throw .writing(error, in: folder, of: library, trashFolder: trashFolder)
        }
    }

    /// Why a cover chosen wasn't saved (``replaceCover(of:with:)``), and
    /// what to do, under the alert's title, "Couldn't Save the Artwork":
    /// Try Again ends the sentence where trying again can work
    /// (``SongImporter/ArtworkFailure/canTryAgain``).
    public static func unsaved(_ failure: SongImporter.ArtworkFailure) -> String {
        switch failure {
        case .libraryGone:
            "PracticeKit can't reach your library. If it's on an external drive, connect the drive, then choose Try Again."
        case .songInTheTrash:
            "The song was moved to the Trash. Put it back (in the Trash, choose Song › Put Back), then choose Try Again."
        case .songGone:
            "The song was moved out of your library or deleted, so there's nowhere to keep its artwork."
        case .diskFull:
            "There isn't enough free space on your library's disk for it. Make room, then choose Try Again."
        case .unwritable, .missing, .unreadable, .noArtwork:
            "It couldn't be written in your library. \(LibraryLocation.checkTheFolder) Then choose Try Again."
        }
    }

    private static func replaceCover(in folder: URL, with cover: Data?) throws -> Data? {
        guard FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let old = try CoverArt.names.lazy.map { folder.appending(path: $0) }
            .first { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
            .map { try Data(contentsOf: $0) }
        if let cover {
            try CoverArt.save(cover, in: folder)
        } else {
            for name in CoverArt.names {
                do {
                    try FileManager.default.removeItem(at: folder.appending(path: name))
                } catch CocoaError.fileNoSuchFile {
                    // None under this name, as a song has one cover at most.
                }
            }
        }
        return old
    }
}
