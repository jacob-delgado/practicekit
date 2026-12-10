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
        /// In the library.
        case imported
        /// Left alone because the library already has it.
        case alreadyInLibrary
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

        /// Whether its song is in the library, as importing it again
        /// replaces its separated tracks.
        public var isInLibrary: Bool {
            switch self {
            case .imported, .alreadyInLibrary: true
            case .waiting, .importing, .stopped, .failed: false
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
    /// settled is not added twice; one `isImported` says the library already
    /// has is marked so and never imported.
    public mutating func add(_ files: [URL], isImported: (URL) -> Bool) {
        for file in files {
            let queued = items.contains { $0.file == file && !$0.status.isSettled }
            guard !queued else { continue }
            let status: Status = isImported(file) ? .alreadyInLibrary : .waiting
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
