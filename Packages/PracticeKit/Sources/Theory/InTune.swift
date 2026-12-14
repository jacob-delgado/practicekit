/// What a tuner counts as in tune, for a string and a whole recording
/// alike.
public enum InTune {
    /// Within this many cents of its pitch a string, or a whole
    /// recording, counts as in tune, as a tuner counts it: past it, a
    /// fretted chord audibly beats.
    public static let cents = 3.0
}
