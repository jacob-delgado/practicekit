/// How the app teaches modes: the choices a teacher makes, kept apart from
/// the facts in ``ModalScale`` and checked against them by tests (each
/// backing fits only its own mode; each summary names the computed change).
public enum ModeGuide {
    /// One chord of a backing loop, held for `bars` bars over the home note.
    public struct BackingChord: Hashable, Sendable {
        /// The chord.
        public let chord: Chord
        /// "G", or "F/G" for a chord over the home bass.
        public let symbol: String
        /// Bars it is held, in 4/4.
        public let bars: Int
        /// Its root as a MIDI note, placed beside home's: a ♭VII a step
        /// below, a II a step above.
        public let rootMIDI: Int
        /// Its notes as MIDI, root first, rising.
        public let tonesMIDI: [Int]

        /// The symbol as a lesson says it, a slash chord explained: "F/G,
        /// an F chord over G in the bass".
        public var explained: String {
            slashExplained ?? symbol
        }

        /// A slash chord in words, which a beginner can't read: "F/G, an F
        /// chord over G in the bass"; nil for a chord with its root lowest.
        /// A root on a letter with no fret of its own says where it is
        /// played: "a C♭ chord (played as B)".
        public var slashExplained: String? {
            let parts = symbol.split(separator: "/")
            guard parts.count == 2, let letter = parts[0].first else { return nil }
            // A, E and F are said with a vowel first: "an F chord".
            let article = "AEF".contains(letter) ? "an" : "a"
            return
                "\(symbol), \(article) \(Self.played(chord: parts[0])) over \(ModeGuide.played(String(parts[1]))) in the bass"
        }

        /// A chord symbol as said, its root's fret named where the root is
        /// written on a letter with none of its own: "C♭ chord (played as
        /// B)", "C♭m chord (played as Bm)".
        private static func played(chord: Substring) -> String {
            let root = chord.prefix(1) + chord.dropFirst().prefix { "♯♭𝄪𝄫".contains($0) }
            let quality = chord.dropFirst(root.count)
            guard root.count > 1, let pitch = PitchClass(name: String(root)) else {
                return "\(chord) chord"
            }
            let plain = pitch.name(flats: false)
            return plain.count == 1
                ? "\(chord) chord (played as \(plain)\(quality))" : "\(chord) chord"
        }
    }

    /// The degrees a mode's backing loop uses and how long each is held:
    /// home first and longest, then the chord that holds the note that makes the mode.
    static func loop(of mode: Mode) -> [(degree: Int, bars: Int)] {
        switch mode {
        case .lydian, .phrygian, .locrian: [(0, 2), (1, 2)]
        case .ionian: [(0, 2), (3, 1), (4, 1)]
        case .mixolydian: [(0, 2), (6, 2)]
        case .dorian: [(0, 2), (3, 2)]
        case .aeolian: [(0, 2), (5, 1), (6, 1)]
        }
    }

    /// The backing loop for `scale`, over a home-note bass, its chords
    /// spelled as the scale is: G♭ – C♭/G♭ – D♭/G♭ for G♭ Ionian.
    public static func backing(of scale: ModalScale) -> [BackingChord] {
        let mode = scale.mode
        let chords = scale.chords()
        let homeMIDI = 48 + scale.home.value
        return loop(of: mode).map { degree, bars in
            let chord = chords[degree]
            var interval = mode.intervals[degree]
            if interval > 6 { interval -= 12 }
            let root = homeMIDI + interval
            let tones = chord.chord.intervalsFromRoot.map { root + $0 }
            let symbol = degree == 0 ? chord.name : chord.name + "/" + scale.notes[0]
            return BackingChord(
                chord: chord.chord, symbol: symbol, bars: bars, rootMIDI: root, tonesMIDI: tones)
        }
    }

    /// The chord that gives a mode away, which the mode panel marks with a
    /// diamond and its Which Mode card names, and the notes that make the
    /// mode it holds.
    public struct Giveaway: Hashable, Sendable {
        /// The chord, as the backing plays it.
        public let chord: BackingChord
        /// Its name without a slash chord's bass: "F", "Bdim".
        public let name: String
        /// The notes that make the mode that it holds.
        public let held: [ModalScale.Change]
        /// Whether it is home, as Locrian's diminished home chord is.
        public let isHome: Bool
    }

    /// What gives `scale` away: the chord the backing plays against home,
    /// or for Locrian its home chord, diminished, as Phrygian's backing
    /// plays the same ♭II beside home. Nil for major and minor, the
    /// yardsticks, which nothing gives away.
    public static func giveawayChord(of scale: ModalScale) -> Giveaway? {
        guard !scale.mode.isYardstick else { return nil }
        let backing = backing(of: scale)
        let isHome = scale.mode == .locrian
        guard let chord = isHome ? backing.first : backing.dropFirst().first else { return nil }
        let held = scale.changes.filter { change in
            chord.chord.pitches.contains { PitchClass(name: change.note) == $0 }
        }
        guard !held.isEmpty else { return nil }
        let name = chord.symbol.split(separator: "/").first.map(String.init) ?? chord.symbol
        return Giveaway(chord: chord, name: name, held: held, isHome: isHome)
    }

    /// The mode in plain words, naming the note that makes it.
    public static func summary(of mode: Mode) -> String {
        switch mode {
        case .lydian: "Major with a raised 4th (♯4): bright and floating."
        case .ionian: "Major itself: settled and bright."
        case .mixolydian:
            "Major with a flat 7th (♭7): no leading tone pulling up to home, so it sounds relaxed and bluesy."
        case .dorian: "Minor with a raised 6th (♮6, where minor has ♭6): minor, but warmer."
        case .aeolian: "Minor itself, the natural minor: sad and serious."
        case .phrygian: "Minor with a flat 2nd (♭2): dark and tense."
        case .locrian:
            "Minor with a flat 2nd and a flat 5th (♭2, ♭5): its home chord is diminished, so it rarely feels like home. You hear it over the second chord of a minor key, written m7♭5 in a chord chart."
        }
    }

    /// Two or three words for the mode's sound.
    public static func feel(of mode: Mode) -> String {
        switch mode {
        case .lydian: "bright, floating"
        case .ionian: "major"
        case .mixolydian: "bluesy major"
        case .dorian: "warmer minor"
        case .aeolian: "minor"
        case .phrygian: "dark, tense"
        case .locrian: "unstable"
        }
    }

    /// Music it is heard in, for the modes the scale step drills.
    public static func heardIn(_ mode: Mode) -> String? {
        switch mode {
        case .lydian: "film scores and dreamy rock"
        case .mixolydian: "rock, blues and folk"
        case .dorian: "funk, soul and rock grooves"
        case .phrygian: "metal and dark grooves"
        default: nil
        }
    }
}

extension Mode {
    /// Whether the scale step drills it. Major and minor are drilled as
    /// themselves; Locrian is explained, not drilled.
    public var isDrilled: Bool { [.lydian, .mixolydian, .dorian, .phrygian].contains(self) }

    /// The scale type the scale step drills it as.
    public var scaleType: ScaleType? {
        switch self {
        case .ionian: .major
        case .aeolian: .naturalMinor
        case .lydian: .lydian
        case .mixolydian: .mixolydian
        case .dorian: .dorian
        case .phrygian: .phrygian
        case .locrian: nil
        }
    }
}
