import PracticeVocabulary
import Theory

/// Ear training: chord qualities and scale degrees.
extension QuizBank {
    /// A chord quality as the ear question names it, why it sounds so, and
    /// the qualities it is most often mistaken for, nearest first.
    private struct HeardQuality {
        let name: String
        let quality: ChordQuality
        let rank: QuizRank
        let sound: String
        let confusedWith: [String]
    }

    private static let heardQualities = [
        HeardQuality(
            name: "Major", quality: .major, rank: .intermediate,
            sound: "Its major third, \(halfStepsAndFrets(4)) above the root, sounds bright.",
            confusedWith: ["Minor", "Dominant 7", "Major 7"]),
        HeardQuality(
            name: "Minor", quality: .minor, rank: .intermediate,
            sound: "Its minor third, \(halfStepsAndFrets(3)) above the root, sounds darker.",
            confusedWith: ["Major", "Minor 7", "Diminished"]),
        HeardQuality(
            name: "Dominant 7", quality: .dominant7, rank: .intermediate,
            sound: "A major chord with a minor seventh on top sounds bluesy and wants to resolve.",
            confusedWith: ["Major 7", "Major", "Minor 7"]),
        HeardQuality(
            name: "Major 7", quality: .major7, rank: .advanced,
            sound: "A major chord with a major seventh, a fret below the octave, sounds dreamy.",
            confusedWith: ["Dominant 7", "Major", "Minor 7"]),
        HeardQuality(
            name: "Minor 7", quality: .minor7, rank: .advanced,
            sound: "A minor chord with a minor seventh sounds soft and mellow.",
            confusedWith: ["Minor", "Dominant 7", "Major 7"]),
        HeardQuality(
            name: "Diminished", quality: .diminished, rank: .advanced,
            sound: "Two minor thirds stacked sound tense and unstable.",
            confusedWith: ["Minor", "Sus4", "Minor 7"]),
        HeardQuality(
            name: "Sus4", quality: .sus4, rank: .advanced,
            sound:
                "A fourth in place of the third is neither major nor minor; it waits to resolve.",
            confusedWith: ["Major", "Minor", "Dominant 7"]),
        HeardQuality(
            name: "Half-diminished (m7♭5)", quality: .minor7Flat5, rank: .expert,
            sound:
                "A diminished triad with a minor seventh sounds dark, but softer than diminished.",
            confusedWith: ["Diminished", "Minor 7", "Minor"]),
        HeardQuality(
            name: "Major 6", quality: .sixth, rank: .expert,
            sound: "A major chord with a sixth added sounds sweet and old-fashioned.",
            confusedWith: ["Major 7", "Major", "Dominant 7"]),
    ]

    static var chordQualities: [QuizQuestion] {
        heardQualities.map { heard in
            let notes = Chord(root: PitchClass(0), quality: heard.quality).intervalsFromRoot
            return QuizQuestion(
                id: "ear.quality.\(heard.quality.rawValue.ifEmpty("major"))", topic: .earTraining,
                rank: heard.rank, prompt: "Which kind of chord do you hear?",
                presentation: .sound(.strum(notes)), answer: heard.name, others: heard.confusedWith,
                explanation: "It was a \(heard.name.lowercased()) chord. \(heard.sound)")
        }
    }

    private static let majorDegrees = [0, 2, 4, 5, 7, 9, 11]
    private static let minorDegrees = [0, 2, 3, 5, 7, 8, 10]

    /// What a degree feels like after the cadence.
    private static func feel(_ degree: Int, minor: Bool) -> String {
        if minor && degree == 6 {
            return "the minor key's own seventh, a whole step below home: relaxed, it tends to fall"
        }
        return [
            "it sounds finished", "a step above home, it wants to fall back",
            "the third: it makes the key sound major or minor",
            "the fourth: it leans down to the third",
            "the fifth: stable, but it wants to go home", "the sixth: it leans down to the fifth",
            "the seventh, a half step below home: it pulls hard up to home",
        ][degree]
    }

    static var degrees: [QuizQuestion] {
        let major = (0..<7).map { degree in
            degreeQuestion(
                degree, minor: false, rank: [0, 2, 4].contains(degree) ? .intermediate : .advanced)
        }
        let minor = (0..<7).map { degreeQuestion($0, minor: true, rank: .expert) }
        return major + minor
    }

    private static func degreeQuestion(_ degree: Int, minor: Bool, rank: QuizRank) -> QuizQuestion {
        let semitones = (minor ? minorDegrees : majorDegrees)[degree]
        let answer = "\(degree + 1)"
        let pool = (rank == .intermediate ? [0, 2, 4, 3, 1] : Array(0..<7))
            .sorted { abs($0 - degree) < abs($1 - degree) }
            .map { "\($0 + 1)" }
        let key = minor ? "minor" : "major"
        let note =
            minor && degree == 6
            ? " The cadence's V chord used the raised seventh, a half step higher; this is the scale's own."
            : ""
        return QuizQuestion(
            id: "ear.degree.\(key).\(degree + 1)", topic: .earTraining, rank: rank,
            prompt: "The chords set a \(key) key. Which scale degree is the last note?",
            presentation: .sound(.cadenceThenNote(minor: minor, note: semitones)),
            answer: answer, others: others(answer, from: pool),
            explanation: (degree == 0
                ? "It was degree 1, the key's home note: \(feel(degree, minor: minor))."
                : "It was degree \(degree + 1), \(halfStepsAndFrets(semitones)) above the key's home note: \(feel(degree, minor: minor)).")
                + note)
    }
}

extension String {
    /// `fallback` when the string is empty.
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
