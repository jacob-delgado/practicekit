import Theory

/// The five things the Daily Quiz asks about; each has its own rank.
public enum QuizTopic: String, CaseIterable, Sendable, Codable, Comparable {
    case fretboard
    case keysAndScales
    case circleOfFifths
    case chords
    case earTraining

    /// How the topic reads on screen.
    public var title: String {
        switch self {
        case .fretboard: "Fretboard"
        case .keysAndScales: "Keys & Scales"
        case .circleOfFifths: "Circle of Fifths"
        case .chords: "Chords"
        case .earTraining: "Ear Training"
        }
    }

    /// In the order the quiz lists topics.
    public static func < (lhs: Self, rhs: Self) -> Bool {
        allCases.firstIndex(of: lhs) ?? 0 < allCases.firstIndex(of: rhs) ?? 0
    }
}

/// How hard a question is, and how far a student has come in a topic.
public enum QuizRank: Int, CaseIterable, Sendable, Codable, Comparable {
    case beginner = 1
    case developing
    case intermediate
    case advanced
    case expert

    /// How the rank reads on screen.
    public var title: String {
        switch self {
        case .beginner: "Beginner"
        case .developing: "Developing"
        case .intermediate: "Intermediate"
        case .advanced: "Advanced"
        case .expert: "Expert"
        }
    }

    /// The rank above, or nil at Expert.
    public var next: QuizRank? { QuizRank(rawValue: rawValue + 1) }

    /// Easier ranks first.
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// What an ear-training question plays. Notes are semitones above a root
/// the app picks afresh each time, so knowing absolute pitch never helps.
public enum QuizSound: Hashable, Sendable {
    /// Notes one after another.
    case melody([Int])
    /// Notes at the same moment.
    case together([Int])
    /// A chord, strummed.
    case strum([Int])
    /// The key's I, IV, V, I (major) or i, iv, V, i (minor), then one note.
    case cadenceThenNote(minor: Bool, note: Int)
    /// Chords strummed one after another.
    case chords([[Int]])
}

/// One question of the Daily Quiz, with its right answer and why.
public struct QuizQuestion: Hashable, Sendable, Identifiable {
    /// How the question is answered.
    public enum Format: Hashable, Sendable {
        /// True or False.
        case trueFalse
        /// One of two answers the prompt names, always in this order:
        /// "Higher" or "Lower".
        case either(String, String)
        /// One of several choices.
        case choice
    }

    /// What is shown or played with the prompt.
    public enum Presentation: Hashable, Sendable {
        /// The prompt alone.
        case text
        /// A chord box.
        case chordDiagram(ChordVoicing)
        /// A chord's shape as dots on the neck, the strings it leaves
        /// unplayed crossed.
        case chordOnNeck(ChordVoicing)
        /// Dots on the neck.
        case fretboard([FretNote])
        /// Something to hear.
        case sound(QuizSound)
    }

    /// Stable as long as the question is: its history is kept under it.
    public let id: String
    /// What it is about.
    public let topic: QuizTopic
    /// How hard it is.
    public let rank: QuizRank
    /// True/False, one of two, or multiple choice.
    public let format: Format
    /// The question.
    public let prompt: String
    /// What goes with the prompt.
    public let presentation: Presentation
    /// The right answer first, then every plausible wrong one (three or
    /// more); the quiz draws three of them and shuffles.
    public let choices: [String]
    /// Why the right answer is right, shown after answering.
    public let explanation: String
    /// The flash card that asks the same thing, if any.
    public let cardID: String?
    /// What to hear once it is missed, if anything: the answer beside
    /// what it was taken for.
    public internal(set) var contrast: Contrast?

    /// Something to hear after a miss that sets the answer beside what it
    /// was taken for, as a teacher plays both: the same chord major, then
    /// minor.
    public struct Contrast: Hashable, Sendable {
        /// Its button: "Hear Major, Then Minor".
        public let title: String
        /// What it plays, on the question's root.
        public let sound: QuizSound
    }

    /// The right answer.
    public var answer: String { choices[0] }

    /// The choices in the order they always show, for a question with two
    /// answers; nil for multiple choice, which draws and shuffles them.
    public var fixedChoices: [String]? {
        switch format {
        case .trueFalse: ["True", "False"]
        case .either(let first, let second): [first, second]
        case .choice: nil
        }
    }

    /// A multiple-choice question: `answer` and at least three wrong
    /// `others`.
    public init(
        id: String, topic: QuizTopic, rank: QuizRank, prompt: String,
        presentation: Presentation = .text, answer: String, others: [String],
        explanation: String, cardID: String? = nil
    ) {
        self.id = id
        self.topic = topic
        self.rank = rank
        format = .choice
        self.prompt = prompt
        self.presentation = presentation
        choices = [answer] + others
        self.explanation = explanation
        self.cardID = cardID
    }

    /// A True/False question: `statement` is `isTrue`.
    public init(
        id: String, topic: QuizTopic, rank: QuizRank, statement: String,
        presentation: Presentation = .text, isTrue: Bool, explanation: String,
        cardID: String? = nil
    ) {
        self.id = id
        self.topic = topic
        self.rank = rank
        format = .trueFalse
        prompt = statement
        self.presentation = presentation
        choices = isTrue ? ["True", "False"] : ["False", "True"]
        self.explanation = explanation
        self.cardID = cardID
    }

    /// A question answered with one of two words the prompt names, shown
    /// in the order it names them ("Is it higher or lower?"): `answer` is
    /// `first` or `second`.
    public init(
        id: String, topic: QuizTopic, rank: QuizRank, prompt: String,
        presentation: Presentation = .text, answer: String, either first: String,
        or second: String, explanation: String, cardID: String? = nil
    ) {
        self.id = id
        self.topic = topic
        self.rank = rank
        format = .either(first, second)
        self.prompt = prompt
        self.presentation = presentation
        choices = [answer, answer == first ? second : first]
        self.explanation = explanation
        self.cardID = cardID
    }
}
