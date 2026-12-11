/// Guessing a song's home and mode from its chords, and the key heard in
/// its sound.
extension ModalScale {
    /// The modes a song's key is guessed among: major and minor, and the
    /// two that rock and folk songs use most besides.
    private static let guessedModes: [Mode] = [.ionian, .aeolian, .mixolydian, .dorian]

    /// How much each clue counts. Chords that fit count most, so one chord
    /// out of four that doesn't fit costs about as much as a home chord
    /// played first; the heard key settles chords that fit two keys; and a
    /// plain major or minor wins an exact tie.
    private enum Weight {
        static let fit = 4.0
        static let homeFirst = 1.0
        static let homeLast = 0.75
        static let homeMostPlayed = 1.0
        static let heard = 1.5
        static let plain = 0.25
    }

    /// The name people use: "G major", "A minor", "G Mixolydian".
    public var everydayName: String { "\(notes[0]) \(mode.plainName ?? mode.name)" }

    /// Whether every note of `chord` is in the scale. Minor also holds its
    /// major V and V7, and the diminished chord on the raised 7th they
    /// lead from, as minor songs raise its 7th.
    public func holds(_ chord: Chord) -> Bool {
        let notes = Set(pitches)
        if chord.pitches.allSatisfy(notes.contains) { return true }
        guard mode == .aeolian else { return false }
        switch chord.quality {
        case .major, .dominant7: return chord.root == PitchClass(home.value + 7)
        case .diminished: return chord.root == PitchClass(home.value + 11)
        default: return false
        }
    }

    /// The likeliest home and mode, among major, minor, Mixolydian and
    /// Dorian, of a song whose chords are `progression`, in the order
    /// played. `heard` is the key heard in its sound, major or minor. With
    /// no chords, the heard key stands.
    public static func likely(for progression: [Chord], heard: ModalScale?) -> ModalScale? {
        guard !progression.isEmpty else { return heard }
        let candidates = (0..<12).flatMap { home in
            guessedModes.map { ModalScale(home: PitchClass(home), mode: $0) }
        }
        let mostPlayed = mostPlayed(in: progression)
        return candidates.max {
            $0.score(progression, mostPlayed: mostPlayed, heard: heard)
                < $1.score(progression, mostPlayed: mostPlayed, heard: heard)
        }
    }

    private func score(_ progression: [Chord], mostPlayed: Chord?, heard: ModalScale?) -> Double {
        let isHome = { (chord: Chord?) in chord.map { $0.root == home && holds($0) } ?? false }
        let fitting = Double(progression.filter(holds).count) / Double(progression.count)
        let heardHere = heard.map { $0.home == home && $0.mode.isMajor == mode.isMajor } ?? false
        return Weight.fit * fitting
            + (isHome(progression.first) ? Weight.homeFirst : 0)
            + (isHome(progression.last) ? Weight.homeLast : 0)
            + (isHome(mostPlayed) ? Weight.homeMostPlayed : 0)
            + (heardHere ? Weight.heard : 0)
            + (mode.isYardstick ? Weight.plain : 0)
    }

    /// The chord played most often, when one is played more than the rest.
    private static func mostPlayed(in progression: [Chord]) -> Chord? {
        let counts = Dictionary(progression.map { ($0, 1) }, uniquingKeysWith: +)
        guard let most = counts.values.max(), counts.values.filter({ $0 == most }).count == 1
        else { return nil }
        return counts.first { $0.value == most }?.key
    }
}
