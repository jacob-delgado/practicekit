import Foundation
import Separation

/// Why a song could not be imported, and whether importing it again can
/// help: a file that isn't audio stays so, while a model that wouldn't load
/// is downloaded again.
public enum ImportFailure: Error, Equatable, Sendable {
    /// Not a kind of file PracticeKit imports, such as a PDF.
    case notAudio
    /// Audio or video of a kind PracticeKit imports, but the Mac can't
    /// decode it.
    case unreadable
    /// The file has no sound in it.
    case silent
    /// The file isn't where it was, as on a disk since disconnected.
    case missing
    /// The library's disk filled up.
    case diskFull
    /// The separation model wouldn't load; importing again downloads it
    /// again.
    case modelUnavailable
    /// Anything else, which may not happen a second time.
    case unexpected

    /// Why an import that threw `error` failed.
    public init(_ error: any Error) {
        switch error {
        case SongImporter.Failure.unreadable: self = .unreadable
        case SongImporter.Failure.missing: self = .missing
        case let error as CocoaError where error.code == .fileWriteOutOfSpace: self = .diskFull
        case let error as POSIXError where error.code == .ENOSPC: self = .diskFull
        case StemSeparator.Failure.emptyAudio: self = .silent
        case StemSeparator.Failure.modelUnavailable: self = .modelUnavailable
        default: self = .unexpected
        }
    }

    /// The sentence the import screen shows, and VoiceOver says.
    public var explanation: String {
        switch self {
        case .notAudio: "PracticeKit can't import this kind of file."
        case .unreadable: "This file isn't audio PracticeKit can read."
        case .silent: "This file has no sound in it."
        case .missing:
            "PracticeKit can't find this file. If it's on a disk that was disconnected, connect it, then import it again."
        case .diskFull:
            "There isn't enough free space on the disk for this song. Make room, then import it again."
        case .modelUnavailable:
            "The separation model could not be loaded. Import again to download it again."
        case .unexpected: "Something went wrong while importing. Import it again to retry."
        }
    }

    /// Whether importing the same file again could end differently.
    public var canTryAgain: Bool {
        switch self {
        case .notAudio, .unreadable, .silent: false
        case .missing, .diskFull, .modelUnavailable, .unexpected: true
        }
    }
}

/// The songs waiting to be imported, in order, and what has happened to each.
/// Imports run one at a time: ``next`` is the first song still waiting.
public struct ImportQueue: Equatable, Sendable {
    /// What has happened to one song.
    public enum Status: Equatable, Sendable {
        /// In line behind the songs before it.
        case waiting
        /// Importing now, at this stage.
        case importing(ImportStage)
        /// In the library, as `song`: the file's name, or a number after it
        /// beside another song of the name.
        case imported(as: String)
        /// Left alone because the library already has it, as `song`.
        case alreadyInLibrary(as: String)
        /// Stopped by the person before it finished.
        case stopped
        /// Could not be imported, for this reason.
        case failed(ImportFailure)

        /// Whether the song is finished with, one way or another.
        public var isSettled: Bool {
            switch self {
            case .waiting, .importing: false
            case .imported, .alreadyInLibrary, .stopped, .failed: true
            }
        }

        /// Whether importing it again can help: a song in the library can
        /// be repaired, a stopped one finished, and some failures may not
        /// happen twice. A song just imported would only be made again
        /// the same.
        public var canImportAgain: Bool {
            switch self {
            case .alreadyInLibrary, .stopped: true
            case .failed(let failure): failure.canTryAgain
            case .waiting, .importing, .imported: false
            }
        }

        /// Whether it was imported here, not found in the library.
        public var isImported: Bool {
            if case .imported = self { true } else { false }
        }

        /// The song in the library it is, whose separated tracks importing
        /// it again replaces; nil when it isn't in the library.
        public var songInLibrary: String? {
            switch self {
            case .imported(let song), .alreadyInLibrary(let song): song
            case .waiting, .importing, .stopped, .failed: nil
            }
        }
    }

    /// One song file in the queue.
    public struct Item: Equatable, Identifiable, Sendable {
        /// The item's identity in the queue.
        public let id: UUID
        /// The file to import.
        public let file: URL
        /// What has happened to it.
        public internal(set) var status: Status
    }

    /// Every song, in the order it was added.
    public private(set) var items: [Item] = []

    /// An empty queue.
    public init() {}

    /// The song to import next: the first still waiting, unless one is
    /// importing now.
    public var next: Item? {
        guard !items.contains(where: { if case .importing = $0.status { true } else { false } })
        else {
            return nil
        }
        return items.first { $0.status == .waiting }
    }

    /// Adds `files` to the end of the queue. A file already queued and not
    /// settled is not added twice; one whose song `songInLibrary` names,
    /// as the library has it, is marked so and never imported; and one
    /// that isn't audio or video is listed as failed, so the person sees
    /// why nothing happened.
    public mutating func add(_ files: [URL], songInLibrary: (URL) -> String?) {
        for file in files {
            let queued = items.contains { $0.file == file && !$0.status.isSettled }
            guard !queued else { continue }
            items.append(Item(id: UUID(), file: file, status: Self.status(of: file, songInLibrary)))
        }
    }

    private static func status(of file: URL, _ songInLibrary: (URL) -> String?) -> Status {
        guard SongImporter.canImport(file) else { return .failed(.notAudio) }
        return songInLibrary(file).map { .alreadyInLibrary(as: $0) } ?? .waiting
    }

    /// Records what has happened to the song `id`.
    public mutating func update(_ id: Item.ID, to status: Status) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].status = status
    }

    /// Takes the song `id` out of the queue.
    public mutating func remove(_ id: Item.ID) {
        items.removeAll { $0.id == id }
    }

    /// Puts a settled song back in line to import again, even one the
    /// library already has, where that can help (``Status/canImportAgain``).
    public mutating func importAgain(_ id: Item.ID) {
        guard let item = items.first(where: { $0.id == id }), item.status.canImportAgain else {
            return
        }
        update(id, to: .waiting)
    }

    /// Takes every settled song out of the queue.
    public mutating func clearSettled() {
        items.removeAll { $0.status.isSettled }
    }
}
