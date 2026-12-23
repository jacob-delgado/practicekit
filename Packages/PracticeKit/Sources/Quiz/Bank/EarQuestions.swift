import PracticeVocabulary
import Theory

/// Ear training, all by relative pitch: every sound starts on a root the
/// app picks afresh, so perfect pitch is never needed or helped.
///
/// - Beginner: up or down, same or different, major or minor chord.
/// - Developing: melodic seconds, thirds, fourths, fifths and octaves; major
///   or minor scale.
/// - Intermediate: every melodic interval up; major, minor or dominant 7
///   chord; degrees 1, 3 and 5 in a major key; four scale types.
/// - Advanced: intervals played together; seventh, diminished and sus
///   chords; every degree in a major key.
/// - Expert: intervals going down; half-diminished and sixth chords;
///   degrees in a minor key.
extension QuizBank {
    static var earQuestions: [QuizQuestion] {
        directions + sameOrDifferent + majorOrMinor + intervalsUp + scaleMoods + chordQualities
            + degrees + scaleTypes + intervalsTogether + intervalsDown
    }

    /// What each interval sounds like going up, to help hear it next time.
    static let risingCues = [
        "the same note", "the smallest step, tense",
        "a whole step, like the first two notes of a major scale",
        "the darker third of a minor chord", "the bright third of a major chord",
        "open and settled, like the open low E to the open A",
        "half an octave: restless, it wants to move", "the root and fifth of a power chord",
        "bittersweet, wide", "warm and wide", "the 7 in a dominant 7 chord, bluesy",
        "one fret short of the octave: it leans up", "the same note, higher",
    ]

    /// Going down.
    static let fallingCues = [
        "the same note", "the smallest step down, like a sigh", "a whole step down",
        "a gentle, dark drop", "a bright drop, like a major chord's third falling to its root",
        "settled, like a fifth turned upside down", "half an octave down: unsettled",
        "a strong drop to the note below, like a bass line going home", "a wide, sad drop",
        "a wide drop", "a big drop, nearly an octave", "nearly an octave down",
        "the same note, lower",
    ]

    /// Played together.
    static let togetherCues = [
        "the same note", "the two notes rub and buzz", "a soft rub", "sweet and dark",
        "sweet and bright",
        "hollow, a little unsettled", "harsh: the two notes clash",
        "hollow and strong, a power chord",
        "sweet but dark", "warm and sweet", "rich but unresolved, as in a 7 chord",
        "sharp, nearly clashing", "the two notes blend into one, an octave apart",
    ]

    private static func intervalExplanation(_ semitones: Int, _ how: String) -> String {
        let cues =
            how == "going down" ? fallingCues : how == "played together" ? togetherCues : risingCues
        return
            "\(intervalName(semitones)) \(how): \(halfStepsAndFrets(semitones)), \(cues[semitones])."
    }

    private static var directions: [QuizQuestion] {
        [2, 4, 5, 7].flatMap { size in
            [true, false].map { up in
                QuizQuestion(
                    id: "ear.direction.\(up ? "up" : "down").\(size)", topic: .earTraining,
                    rank: .beginner, prompt: "Is the second note higher or lower?",
                    presentation: .sound(.melody([0, up ? size : -size])),
                    answer: up ? "Higher" : "Lower", either: "Higher", or: "Lower",
                    explanation:
                        "The second note went \(up ? "up" : "down") \(halfStepsAndFrets(size)). Hum both notes: your voice goes \(up ? "up" : "down") with them."
                )
            }
        }
    }

    private static var sameOrDifferent: [QuizQuestion] {
        [0, 1, 2].map { size in
            QuizQuestion(
                id: "ear.same.\(size)", topic: .earTraining, rank: .beginner,
                prompt: "Are the two notes the same or different?",
                presentation: .sound(.melody([0, size])),
                answer: size == 0 ? "Same" : "Different", either: "Same", or: "Different",
                explanation: size == 0
                    ? "Both notes were the same pitch."
                    : "The second note was \(halfStepsAndFrets(size)) higher.")
        }
    }

    /// What a major-or-minor question tells apart.
    private enum Mood: String, CaseIterable {
        case major = "Major"
        case minor = "Minor"

        /// Its third, in half steps above the root.
        var third: Int { self == .major ? 4 : 3 }
    }

    /// How a chord is played to be heard.
    private enum ChordPlayed: CaseIterable {
        case strummed
        /// Its notes one after another.
        case broken
    }

    /// Which way a scale is played.
    private enum ScaleDirection: CaseIterable {
        case up
        case down
    }

    /// Each chord strummed, and broken.
    private static var majorOrMinor: [QuizQuestion] {
        ChordPlayed.allCases.flatMap { played in
            Mood.allCases.map { mood in majorOrMinorChord(mood, played: played) }
        }
    }

    private static func majorOrMinorChord(_ mood: Mood, played: ChordPlayed) -> QuizQuestion {
        let notes = [0, mood.third, 7]
        var question = QuizQuestion(
            id: "ear.majorMinor.\(mood.rawValue.lowercased())\(played == .broken ? ".broken" : "")",
            topic: .earTraining, rank: .beginner, prompt: "Is this chord major or minor?",
            presentation: .sound(played == .broken ? .melody(notes) : .strum(notes)),
            answer: mood.rawValue, either: Mood.major.rawValue, or: Mood.minor.rawValue,
            explanation: mood == .major
                ? "It was major: its third is \(halfStepsAndFrets(4)) above the root, which sounds bright."
                : "It was minor: its third is \(halfStepsAndFrets(3)) above the root, which sounds darker."
        )
        question.contrast = QuizQuestion.Contrast(
            title: "Hear Major, Then Minor",
            sound: .chords(Mood.allCases.map { [0, $0.third, 7] }))
        return question
    }

    /// How an interval question plays its two notes.
    private struct Playing {
        let kind: String
        let sound: QuizSound
        let how: String
    }

    private static func intervalQuestion(
        _ size: Int, rank: QuizRank, playing: Playing, pool: [Int]
    ) -> QuizQuestion {
        let (kind, sound, how) = (playing.kind, playing.sound, playing.how)
        let answer = intervalName(size)
        // Nearby intervals first; the quiz draws three of them.
        let near = pool.sorted { abs($0 - size) < abs($1 - size) }.map(intervalName)
        return QuizQuestion(
            id: "ear.\(kind).\(size)", topic: .earTraining, rank: rank,
            prompt: "Which interval do you hear?", presentation: .sound(sound), answer: answer,
            others: others(answer, from: near, count: 6),
            explanation: intervalExplanation(size, how),
            cardID: kind == "up" ? "intervalsByEar-\(size)-57" : nil)
    }

    private static var intervalsUp: [QuizQuestion] {
        let first = [2, 4, 5, 7, 12]
        return (1...12).map { size in
            intervalQuestion(
                size, rank: first.contains(size) ? .developing : .intermediate,
                playing: Playing(kind: "up", sound: .melody([0, size]), how: "going up"),
                pool: first.contains(size) ? first : Array(1...12))
        }
    }

    private static var intervalsTogether: [QuizQuestion] {
        (1...12).map { size in
            intervalQuestion(
                size, rank: .advanced,
                playing: Playing(
                    kind: "together", sound: .together([0, size]), how: "played together"),
                pool: Array(1...12))
        }
    }

    private static var intervalsDown: [QuizQuestion] {
        (1...12).map { size in
            intervalQuestion(
                size, rank: .expert,
                playing: Playing(kind: "down", sound: .melody([size, 0]), how: "going down"),
                pool: Array(1...12))
        }
    }

    private static let majorScale = [0, 2, 4, 5, 7, 9, 11, 12]
    private static let minorScale = [0, 2, 3, 5, 7, 8, 10, 12]

    /// Each scale going up, and coming down.
    private static var scaleMoods: [QuizQuestion] {
        ScaleDirection.allCases.flatMap { direction in
            Mood.allCases.map { mood in majorOrMinorScale(mood, going: direction) }
        }
    }

    private static func majorOrMinorScale(
        _ mood: Mood, going direction: ScaleDirection
    )
        -> QuizQuestion
    {
        let notes = mood == .major ? majorScale : minorScale
        return QuizQuestion(
            id: "ear.scaleMood.\(mood.rawValue.lowercased())\(direction == .down ? ".down" : "")",
            topic: .earTraining, rank: .developing, prompt: "Is this scale major or minor?",
            presentation: .sound(.melody(direction == .down ? notes.reversed() : notes)),
            answer: mood.rawValue, either: Mood.major.rawValue, or: Mood.minor.rawValue,
            // Counted up from home whichever way it was played: coming down,
            // the third note heard is the sixth.
            explanation: mood == .major
                ? "It was the major scale: the third note up from home is \(halfStepsAndFrets(4)) above it, bright like a major chord."
                : "It was the natural minor scale: the third note up from home is only \(halfStepsAndFrets(3)) above it, darker."
        )
    }

    /// A scale to name by ear, and what gives it away.
    private struct HeardScale {
        let name: String
        let notes: [Int]
        let sound: String
    }

    private static var scaleTypes: [QuizQuestion] {
        let scales = [
            HeardScale(
                name: "Major", notes: majorScale, sound: "seven notes, with a bright major third"),
            HeardScale(
                name: "Natural minor", notes: minorScale,
                sound: "seven notes, with a darker minor third"),
            HeardScale(
                name: "Major pentatonic", notes: [0, 2, 4, 7, 9, 12],
                sound: "five notes, no half steps: open and sunny"),
            HeardScale(
                name: "Minor pentatonic", notes: [0, 3, 5, 7, 10, 12],
                sound: "five notes with a minor third: the rock and blues box"),
        ]
        return scales.enumerated().map { index, scale in
            QuizQuestion(
                id: "ear.scaleType.\(index)", topic: .earTraining, rank: .intermediate,
                prompt: "Which scale do you hear?", presentation: .sound(.melody(scale.notes)),
                answer: scale.name, others: scales.map(\.name).filter { $0 != scale.name },
                explanation: "It was the \(scale.name.lowercased()) scale: \(scale.sound).")
        }
    }
}
