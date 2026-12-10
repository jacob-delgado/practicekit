import Foundation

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
        /// Could not be imported, with a sentence saying why.
        case failed(String)

        /// Whether the song is finished with, one way or another.
        public var isSettled: Bool {
            switch self {
            case .waiting, .importing: false
            case .imported, .alreadyInLibrary, .stopped, .failed: true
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
    /// as the library has it, is marked so and never imported.
    public mutating func add(_ files: [URL], songInLibrary: (URL) -> String?) {
        for file in files {
            let queued = items.contains { $0.file == file && !$0.status.isSettled }
            guard !queued else { continue }
            let status: Status = songInLibrary(file).map { .alreadyInLibrary(as: $0) } ?? .waiting
            items.append(Item(id: UUID(), file: file, status: status))
        }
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
    /// library already has.
    public mutating func importAgain(_ id: Item.ID) {
        guard let item = items.first(where: { $0.id == id }), item.status.isSettled else { return }
        update(id, to: .waiting)
    }

    /// Takes every settled song out of the queue.
    public mutating func clearSettled() {
        items.removeAll { $0.status.isSettled }
    }
}
