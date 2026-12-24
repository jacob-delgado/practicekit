/// A press of Song Louder or Song Quieter: the Playback menu's, its
/// keys', or an arrow key in the song's volume as it opens from its
/// button.
public enum VolumeNudge: Sendable {
    /// Song Quieter, down a stop.
    case quieter
    /// Song Louder, up a stop.
    case louder

    /// The volume a press leaves `volume` at, from silence at 0 to full
    /// volume at 1: the next of the stops 5% apart, counted from silence,
    /// so a volume the slider left between stops moves to the nearest one
    /// that way, and a level said as a whole percent is one a press
    /// reaches. Never past silence or full volume.
    public func volume(from volume: Float) -> Float {
        // To a hundredth of a stop: what a float's sums of 5% leave over
        // isn't a place between stops.
        let stops = (volume / Self.stop * 100).rounded() / 100
        let next =
            switch self {
            case .quieter: stops.rounded(.up) - 1
            case .louder: stops.rounded(.down) + 1
            }
        return min(max(next * Self.stop, 0), 1)
    }

    /// A stop's share of full volume.
    private static let stop: Float = 0.05
}
