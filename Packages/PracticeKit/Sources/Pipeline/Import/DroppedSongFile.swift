import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A song's file dropped on a window: audio or video, as the Import Songs
/// panel offers. A file opened where it is, as Finder's are, is imported
/// from there, as Import copies a song only as it imports it. One lent
/// only for the drop, as Mail lends an attachment and Voice Memos a
/// recording, is gone moments after, before Import reads it, so it is
/// copied first into a folder of this launch's own, which the app
/// removes as it quits (``removeCopies()``); one a crash left is
/// macOS's to empty, with the rest of the temporary folder.
public struct DroppedSongFile: Transferable, Sendable {
    /// Where the song's file is, for Import to read.
    public let url: URL

    /// Audio or video, which Import takes; anything else isn't taken.
    public static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .audio, shouldAttemptToOpenInPlace: true) {
            try taken($0)
        }
        FileRepresentation(importedContentType: .movie, shouldAttemptToOpenInPlace: true) {
            try taken($0)
        }
    }

    /// Where this launch copies the files lent only for a drop, a folder
    /// of its own, so a quit removes no other copy of the app's.
    private static let copies = FileManager.default.temporaryDirectory.appending(
        path: "Dropped Songs/\(UUID().uuidString)", directoryHint: .isDirectory)

    /// The file `received`, kept where it is, or copied when it is only
    /// lent for the drop: each copy in a folder of its own, under its
    /// name, which the import list shows.
    private static func taken(_ received: ReceivedTransferredFile) throws -> DroppedSongFile {
        guard !received.isOriginalFile else { return DroppedSongFile(url: received.file) }
        let folder = copies.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appending(path: received.file.lastPathComponent)
        try FileManager.default.copyItem(at: received.file, to: copy)
        return DroppedSongFile(url: copy)
    }

    /// Removes the copies this launch made of files lent for a drop, as
    /// the app quits: no import reads them after.
    public static func removeCopies() throws {
        guard FileManager.default.fileExists(atPath: copies.path) else { return }
        try FileManager.default.removeItem(at: copies)
    }
}
