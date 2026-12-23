import PracticeVocabulary
import Theory

/// Every Daily Quiz question, generated from music theory and the chord
/// database, never copied from anywhere. `docs/quiz-bank.md` lists them for
/// review; a test keeps the two in step.
public enum QuizBank {
    /// Every question, topic by topic, easiest first within each.
    public static let all: [QuizQuestion] =
        fretboardQuestions + keyQuestions + circleQuestions + chordQuestions + earQuestions

    /// The questions of `topic` at `rank`.
    public static func questions(of topic: QuizTopic, at rank: QuizRank) -> [QuizQuestion] {
        all.filter { $0.topic == topic && $0.rank == rank }
    }

    /// The strings by number, 1 (high E) to 6 (low E).
    static let stringNames = ["high E", "B", "G", "D", "A", "low E"]

    /// "the low E string".
    static func stringPhrase(_ number: Int) -> String { "the \(stringNames[number - 1]) string" }

    /// A note's name off the neck, where there is no key to choose a
    /// spelling: "G", or both spellings, "F♯/G♭".
    static func noteName(_ pitch: PitchClass) -> String {
        let sharp = pitch.name(flats: false)
        let flat = pitch.name(flats: true)
        return sharp == flat ? sharp : "\(sharp)/\(flat)"
    }

    /// "4 half steps", as a guitarist counts them: "semitone" is jargon to a
    /// beginner.
    static func halfSteps(_ count: Int) -> String {
        count == 1 ? "1 half step" : "\(count) half steps"
    }

    /// "4 half steps (4 frets)": a count along one string, where each half
    /// step is a fret.
    static func halfStepsAndFrets(_ count: Int) -> String {
        "\(halfSteps(count)) (\(count) fret\(count == 1 ? "" : "s"))"
    }

    /// The interval of `semitones` (0 to 14): "Perfect fifth".
    static func intervalName(_ semitones: Int) -> String {
        let names = [
            "Unison", "Minor second", "Major second", "Minor third", "Major third",
            "Perfect fourth", "Tritone", "Perfect fifth", "Minor sixth", "Major sixth",
            "Minor seventh", "Major seventh", "Octave", "Minor ninth", "Major ninth",
        ]
        return names.indices.contains(semitones) ? names[semitones] : halfSteps(semitones)
    }

    /// Up to `count` entries of `pool` that differ from `answer` and each
    /// other, in the pool's order: the wrong choices.
    static func others(_ answer: String, from pool: [String], count: Int = 3) -> [String] {
        var picked: [String] = []
        for candidate in pool where candidate != answer && !picked.contains(candidate) {
            picked.append(candidate)
            if picked.count == count { break }
        }
        return picked
    }

    /// `items` rotated by `offset`, so neighboring questions don't all
    /// draw the same wrong choices first.
    static func rotated<T>(_ items: [T], by offset: Int) -> [T] {
        guard !items.isEmpty else { return items }
        let start = ((offset % items.count) + items.count) % items.count
        return Array(items[start...] + items[..<start])
    }
}
