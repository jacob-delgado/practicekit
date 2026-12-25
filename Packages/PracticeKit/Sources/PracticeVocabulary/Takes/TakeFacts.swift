import Foundation

/// A take as the journal keeps it: where it starts in the song, the
/// speed it was recorded at, when, and whether it plays along. Its sound
/// is a file beside the song, named for its identity.
public struct TakeFacts: Equatable, Sendable, Identifiable {
    /// The take's identity, which names its sound.
    public var id: UUID
    /// Where it starts in the song, as a frame of its separated tracks.
    public var sourceStartStemFrame: Int
    /// The speed the song played at as it was recorded.
    public var speed: Double
    /// When it was recorded.
    public var recordedAt: Date
    /// Whether it plays along with the song.
    public var isHeard: Bool

    /// The take `id`, starting at `sourceStartStemFrame`, recorded at
    /// `speed` at `recordedAt`, heard unless `isHeard` says not.
    public init(
        id: UUID = UUID(), sourceStartStemFrame: Int, speed: Double, recordedAt: Date,
        isHeard: Bool = true
    ) {
        self.id = id
        self.sourceStartStemFrame = sourceStartStemFrame
        self.speed = speed
        self.recordedAt = recordedAt
        self.isHeard = isHeard
    }
}
