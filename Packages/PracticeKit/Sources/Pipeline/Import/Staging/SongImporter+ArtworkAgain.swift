import Foundation
import Library
import PracticeVocabulary

extension SongImporter {
    /// Why Save Artwork Again didn't save a song's artwork.
    public enum ArtworkFailure: Error, Equatable, Sendable {
        /// The file isn't where it was, as on a disk since disconnected.
        case missing
        /// The file has no artwork PracticeKit can read now.
        case noArtwork
        /// The song's folder left the library: moved to the Trash, out of
        /// the library, or deleted.
        case songGone
        /// The library's disk filled up.
        case diskFull
        /// The artwork couldn't be written in the song's folder.
        case unwritable

        /// Whether choosing Save Artwork Again once more could save it:
        /// not from a file that has no artwork now.
        public var canTryAgain: Bool {
            switch self {
            case .noArtwork: false
            case .missing, .songGone, .diskFull, .unwritable: true
            }
        }

        /// Why the artwork isn't saved, and what to do, in the sentences
        /// that follow the one saying it isn't
        /// (``SongImporter/Unsaved/explanation``).
        var whyAndWhatToDo: String {
            switch self {
            case .missing:
                "PracticeKit can't find this file. If it's on a disk that was disconnected, connect it, then choose Save Artwork Again."
            case .noArtwork:
                "This file has no artwork PracticeKit can read now, so there's none to save."
            case .songGone:
                "The song was moved to the Trash, out of your library or deleted. If you put it back in your library, choose Save Artwork Again."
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
        guard let artwork = await SongTags.read(from: file).artwork else { throw .noArtwork }
        let folder = SongFolder.folder(of: song, in: library)
        do {
            try await SongSaves.shared.oneAtATime(.tracks(of: song)) {
                try CoverArt.save(artwork, in: folder)
            }
        } catch {
            throw ArtworkFailure(writing: error, in: folder)
        }
    }
}

extension SongImporter.ArtworkFailure {
    /// Why writing a cover in the song's `folder` threw `error`: the
    /// folder gone, which the write never makes again, the disk full, or
    /// anything else that stops a write.
    init(writing error: any Error, in folder: URL) {
        guard FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) else {
            self = .songGone
            return
        }
        switch error {
        case let error as CocoaError where error.code == .fileWriteOutOfSpace: self = .diskFull
        case let error as POSIXError where error.code == .ENOSPC: self = .diskFull
        default: self = .unwritable
        }
    }
}
