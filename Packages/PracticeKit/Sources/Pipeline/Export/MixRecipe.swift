import Audio
import Library
import PracticeVocabulary

/// One practice mix: which stems it holds, how loud, and on which side.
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
    /// What it is in plain words, for saying what an export makes: "no
    /// guitar", "guitar left with the band right".
    public let said: String
    /// What the part of its name that isn't plain words means, as a
    /// sentence without its period, or nil when all of it is.
    public let nameMeans: String?
    /// The stems it holds; any stem not listed is left out.
    public let parts: [Part]
    /// Whether it also gets slowed-down versions.
    public let isSlowed: Bool
    /// Whether it also gets a transposed version (pitch does not matter for
    /// drums alone).
    public let isTransposed: Bool

    /// Whether its stems are split between the speakers, each side a mix
    /// of its own for the balance control to fade between: every part on
    /// a side, as a centered part would sit in both.
    var isSplit: Bool { parts.allSatisfy { $0.side != nil } }

    init(
        _ name: String, said: String, nameMeans: String? = nil, _ parts: [Part],
        slowed: Bool = false, transposed: Bool = true
    ) {
        self.name = name
        self.said = said
        self.nameMeans = nameMeans
        self.parts = parts
        isSlowed = slowed
        isTransposed = transposed
    }

    /// Every mix, in the order the export makes them. The guitar is in
    /// `other`.
    public static let all: [MixRecipe] = [
        MixRecipe("drums+bass", said: "drums and bass", [Part(.drums), Part(.bass)]),
        MixRecipe(
            "drums+bass+vocals (no guitar)", said: "no guitar",
            [Part(.drums), Part(.bass), Part(.vocals)], slowed: true),
        // The guitar quiet but audible, as a guide to play over.
        MixRecipe(
            "guitar quiet (-12dB)", said: "guitar quiet",
            nameMeans: "“-12dB” means the guitar turned well down, still there to play over",
            [Part(.drums), Part(.bass), Part(.vocals), Part(.other, -12)], slowed: true),
        // The guitar in the left ear and the band in the right: the balance
        // control fades the guitar anywhere from full to gone.
        MixRecipe(
            "split - guitar L, band R", said: "guitar left with the band right",
            nameMeans: "“split - guitar L, band R” means the guitar in the left ear or speaker "
                + "and the band in the right, so the balance control fades the guitar in and out",
            [
                Part(.other, side: .left), Part(.drums, side: .right), Part(.bass, side: .right),
                Part(.vocals, side: .right),
            ], slowed: true),
        MixRecipe("guitar only", said: "guitar only", [Part(.other)], slowed: true),
        MixRecipe("guitar+drums", said: "guitar and drums", [Part(.other), Part(.drums)]),
        // A musical metronome for strumming patterns.
        MixRecipe("drums only", said: "drums only", [Part(.drums)], transposed: false),
        // Campfire style: the singer alone.
        MixRecipe("vocals only", said: "vocals only", [Part(.vocals)]),
    ]
}
