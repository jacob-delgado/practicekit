import Foundation

/// Someone removed, as the journal keeps them on record: whose takes'
/// files are swept from the songs' folders, up to when they went.
public struct RemovedPersonFacts: Equatable, Sendable {
    /// Their identity, which their takes' folders are named for.
    public let id: UUID
    /// Their name, to say whose takes couldn't be deleted; nil once every
    /// take of theirs has been swept, as nothing then needs to say it.
    public let name: String?
    /// When their removal began: only what they recorded until then is
    /// theirs to sweep.
    public let removedAt: Date

    /// `name`, whose identity was `id`, removed at `removedAt`.
    public init(id: UUID, name: String?, removedAt: Date) {
        self.id = id
        self.name = name
        self.removedAt = removedAt
    }
}
