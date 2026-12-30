import Foundation
import Library
import PracticeVocabulary

extension SongImporter {
    /// Why Save Artwork Again didn't save a song's artwork.
    public enum ArtworkFailure: Error, Equatable, Sendable {
        /// The file isn't where it was, as on a disk since disconnected.
        case missing
        /// The file couldn't be read, which may not happen twice.
        case unreadable
        /// The file, read, has no artwork, or none that is a picture: the
        /// song stays as it is, but for a cover looked up online.
        case noArtwork
        /// The library couldn't be reached: its disk disconnected, most
        /// likely.
        case libraryGone
        /// The song's folder was moved to the Trash, which Put Back
        /// brings back.
        case songInTheTrash
        /// The song's folder left the library: moved out of it, or
        /// deleted.
        case songGone
        /// The library's disk filled up.
        case diskFull
        /// The artwork couldn't be written in the song's folder.
        case unwritable

        /// Whether choosing Save Artwork Again once more could save it:
        /// not from a file that has no artwork, nor into a song gone.
        public var canTryAgain: Bool {
            switch self {
            case .noArtwork, .songGone: false
            case .missing, .unreadable, .libraryGone, .songInTheTrash, .diskFull, .unwritable:
                true
            }
        }

        /// Whether the song left the library for good, as far as can be
        /// told, so importing the file again makes it anew: moved out of
        /// the library, or deleted. One in the Trash comes back with Put
        /// Back.
        public var songLeftTheLibrary: Bool { self == .songGone }

        /// Why the artwork isn't saved, and what to do, in the sentences
        /// that follow the one saying it isn't
        /// (``SongImporter/Unsaved/explanation``).
        var whyAndWhatToDo: String {
            switch self {
            case .missing:
                "PracticeKit can't find this file. If it's on a disk that was disconnected, connect it, then choose Save Artwork Again."
            case .unreadable:
                "This file couldn't be read just now. Choose Save Artwork Again to try once more."
            case .noArtwork:
                "This file has no artwork PracticeKit can read. The song plays as it is, and Clear Finished takes it off this list. To give it artwork, click Choose Artwork…, or turn on Look up missing artwork in Settings › General."
            case .libraryGone:
                "PracticeKit can't reach your library. If it's on an external drive, connect the drive, then choose Save Artwork Again."
            case .songInTheTrash:
                "The song was moved to the Trash. Put it back (choose it in the sidebar's Trash, then Song › Put Back), then choose Save Artwork Again."
            case .songGone:
                "The song was moved out of your library or deleted. Choose Import Again to import this file as a new song."
            case .diskFull:
                "There isn't enough free space on your library's disk for it. Make room, then choose Save Artwork Again."
            case .unwritable:
                "It couldn't be written in your library. \(LibraryLocation.checkTheFolder) Then choose Save Artwork Again."
            }
        }
    }

    /// Saves the artwork of `file` as the cover of the song `song`, whose
    /// new tracks are in but whose artwork wasn't saved with them: read
    /// from the file and written in a moment, in the song's turn
    /// (``SongSaves``) as an import's save writes it, without separating
    /// the song again. Never makes the song's folder: a song gone from
    /// the library stays gone.
    public func saveArtworkAgain(from file: URL, toSong song: SongID) async throws(ArtworkFailure) {
        guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else {
            throw .missing
        }
        let read: Data?
        do {
            read = try await SongTags.artwork(of: file)
        } catch {
            throw .unreadable
        }
        guard let read else { throw .noArtwork }
        // Made again from its picture, as the import makes it.
        let artwork: Data
        do {
            artwork = try CoverArt.cover(from: read)
        } catch {
            throw .noArtwork
        }
        let folder = SongFolder.folder(of: song, in: library)
        do {
            try await SongSaves.shared.oneAtATime(.tracks(of: song)) {
                try CoverArt.save(artwork, in: folder)
            }
        } catch {
            throw artworkFailure(writing: error, in: folder)
        }
    }
}

extension SongImporter {
    /// Why writing a cover in the song's `folder` threw `error`
    /// (``SongImporter/ArtworkFailure/writing(_:in:of:trashFolder:)``).
    func artworkFailure(writing error: any Error, in folder: URL) -> ArtworkFailure {
        .writing(error, in: folder, of: library, trashFolder: trashFolder)
    }
}

extension SongImporter.ArtworkFailure {
    /// Why writing a cover in the song's `folder`, in `library`, threw
    /// `error`: the library out of reach, asked first, as a disk
    /// disconnected takes the song's folder with it; the folder gone,
    /// which the write never makes again, in the Trash `trashFolder`
    /// finds for the library's disk or not; the disk full; or anything
    /// else that stops a write.
    static func writing(
        _ error: any Error, in folder: URL, of library: LibraryLocation,
        trashFolder: (URL) -> URL?
    ) -> Self {
        guard exists(library.folder) else { return .libraryGone }
        guard exists(folder) else {
            let trash = trashFolder(library.folder)
            let isInTheTrash = trash.map { exists($0.appending(path: folder.lastPathComponent)) }
            return isInTheTrash == true ? .songInTheTrash : .songGone
        }
        switch error {
        case let error as CocoaError where error.code == .fileWriteOutOfSpace: return .diskFull
        case let error as POSIXError where error.code == .ENOSPC: return .diskFull
        default: return .unwritable
        }
    }

    private static func exists(_ item: URL) -> Bool {
        FileManager.default.fileExists(atPath: item.path(percentEncoded: false))
    }
}
