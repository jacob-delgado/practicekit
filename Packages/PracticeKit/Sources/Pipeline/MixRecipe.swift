import Audio
import Library

/// One practice mix: which stems it holds, how loud, and on which side.
/// The set and names are `make_practice_tracks.py`'s, so an exported library
/// matches what the script made.
public struct MixRecipe: Equatable, Sendable {
    /// The speaker a stem is folded into, mono, when it is not centered.
    public enum Side: Sendable {
        case left, right
    }

    /// One stem in the mix.
    public struct Part: Equatable, Sendable {
        /// The stem.
        public let stem: Stem
        /// Its gain relative to as separated.
        public let gain: Decibels
        /// The side it is folded into, or nil to keep it stereo.
        public let side: Side?

        init(_ stem: Stem, _ gain: Double = 0, side: Side? = nil) {
            self.stem = stem
            self.gain = Decibels(gain)
            self.side = side
        }
    }

    /// The name, which is also the file name's label.
    public let name: String
    /// The stems it holds; any stem not listed is left out.
    public let parts: [Part]
    /// Whether it also gets slowed-down versions.
    public let isSlowed: Bool
    /// Whether it also gets a transposed version (pitch does not matter for
    /// drums alone).
    public let isTransposed: Bool

    init(_ name: String, _ parts: [Part], slowed: Bool = false, transposed: Bool = true) {
        self.name = name
        self.parts = parts
        isSlowed = slowed
        isTransposed = transposed
    }

    /// Every mix, in the script's order. The guitar is in `other`.
    public static let all: [MixRecipe] = [
        MixRecipe("drums+bass", [Part(.drums), Part(.bass)]),
        MixRecipe(
            "drums+bass+vocals (no guitar)", [Part(.drums), Part(.bass), Part(.vocals)],
            slowed: true),
        // The guitar quiet but audible, as a guide to play over.
        MixRecipe(
            "guitar quiet (-12dB)", [Part(.drums), Part(.bass), Part(.vocals), Part(.other, -12)],
            slowed: true),
        // The guitar in the left ear and the band in the right: the balance
        // control fades the guitar anywhere from full to gone.
        MixRecipe(
            "split - guitar L, band R",
            [
                Part(.other, side: .left), Part(.drums, side: .right), Part(.bass, side: .right),
                Part(.vocals, side: .right),
            ], slowed: true),
        MixRecipe("guitar only", [Part(.other)], slowed: true),
        MixRecipe("guitar+drums", [Part(.other), Part(.drums)]),
        // A musical metronome for strumming patterns.
        MixRecipe("drums only", [Part(.drums)], transposed: false),
        // Campfire style: the singer alone.
        MixRecipe("vocals only", [Part(.vocals)]),
    ]
}
