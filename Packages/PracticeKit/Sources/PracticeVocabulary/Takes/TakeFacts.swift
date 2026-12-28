import Foundation

/// A take as the journal keeps it: where it starts in the song, the
/// speed and pitch it was recorded at, when, and whether it plays along.
/// Its sound is a file beside the song, named for its identity.
public struct TakeFacts: Equatable, Sendable, Identifiable {
    /// The take's identity, which names its sound.
    public var id: UUID
    /// Where it starts in the song, as a frame of its separated tracks,
    /// which are at 44.1 kHz.
    public var sourceStartStemFrame: Int
    /// The speed the song played at as it was recorded.
    public var speed: Double
    /// The pitch the song played at as it was recorded: its Key, and
    /// Match Your Tuner's pull.
    public var pitch: PlayedPitch
    /// When it was recorded.
    public var recordedAt: Date
    /// Whether it plays along with the song.
    public var isHeard: Bool

    /// The take `id`, starting at `sourceStartStemFrame`, recorded at
    /// `speed` and `pitch` at `recordedAt`, heard unless `isHeard` says
    /// not.
    public init(
        id: UUID = UUID(), sourceStartStemFrame: Int, speed: Double,
        pitch: PlayedPitch = .asRecorded, recordedAt: Date, isHeard: Bool = true
    ) {
        self.id = id
        self.sourceStartStemFrame = sourceStartStemFrame
        self.speed = speed
        self.pitch = pitch
        self.recordedAt = recordedAt
        self.isHeard = isHeard
    }
}
