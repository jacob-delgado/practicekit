import Foundation
import PracticeVocabulary

/// A history written in the source, with fixed ids and moments, whose
/// folds' outputs make the derived facts' fingerprint
/// (``Journal/derivedFactsFingerprint``): a change to a fold or a rule
/// that moves any output moves it. It holds every step of the method;
/// every coverage, cold and warm, clean and not, the guitar on and off,
/// Key shifted and not; the stored values a fold decides about (a speed
/// of 0, below 0 and unmeasured, a rep that said nothing of what it
/// covered); a session across midnight, an open one, a Tune-only sitting
/// and one on no song; a loop saved as a section after its reps, and a
/// section renamed; reviews of the session's song and of another, both
/// kinds, whole and of a part, kept going and stopped; and quiz answers
/// over every topic and rank, some of names the quiz no longer has, two
/// at one place. Each case a rule decides has a day or a song of its
/// own besides, where nothing stronger decides the same output, so a
/// change to the rule moves the fingerprint.
@_spi(DerivedFactsTesting)
public enum GoldenHistory {
    /// The calendar its days are counted in.
    public static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()

    /// Its songs.
    public static let songs = [
        GoldenSong(
            id: songA,
            sections: [
                SongSection(id: verse, name: "Verse", start: 0, end: 10),
                SongSection(id: chorus, name: "Chorus", start: 10, end: 20),
            ],
            placed: GoldenPlacing(status: .ableToPlay, at: moment(day: 0, hour: 9))),
        GoldenSong(
            id: songB,
            sectionsSavedFromLoops: [SongSection(id: solo, name: "Solo", start: 30, end: 40)],
            placed: GoldenPlacing(status: .workingOn, at: moment(day: 0, hour: 9))),
        GoldenSong(
            id: songC, placed: GoldenPlacing(status: .fullyLearned, at: moment(day: 0, hour: 9))),
        GoldenSong(
            id: songD, sections: [SongSection(id: verseD, name: "Verse", start: 0, end: 10)],
            placed: GoldenPlacing(status: .workingOn, at: moment(day: 0, hour: 9))),
        GoldenSong(
            id: songE, sections: [SongSection(id: verseE, name: "Verse", start: 0, end: 10)],
            placed: GoldenPlacing(status: .ableToPlay, at: moment(day: 0, hour: 9))),
        GoldenSong(
            id: songF, placed: GoldenPlacing(status: .ableToPlay, at: moment(day: 0, hour: 9))),
        GoldenSong(
            id: songG, placed: GoldenPlacing(status: .ableToPlay, at: moment(day: 0, hour: 9))),
        GoldenSong(
            id: songH, placed: GoldenPlacing(status: .ableToPlay, at: moment(day: 8, hour: 9))),
        GoldenSong(
            id: songI,
            placed: GoldenPlacing(status: .ableToPlay, at: moment(day: 8, hour: songIPlacedHour))),
    ]

    /// Its ended quiz days and one under way, oldest first.
    public static let quizDays = [
        GoldenQuizDay(
            startedAt: moment(day: 0, hour: 8), answers: everyTopicAndRank,
            endedAt: moment(day: 0, hour: 8.25)),
        GoldenQuizDay(
            startedAt: moment(day: 1, hour: 8),
            answers: [
                answer(0, "golden-fretboard-1", .fretboard, rank: 1, .wrong),
                answer(1, "golden-chords-5", .chords, rank: 5, .right),
                answer(2, "golden-intervals", "intervals", rank: 2, .right),
                answer(3, "golden-ear-0", QuizTopic.earTraining.rawValue, rank: 0, .right),
                answer(4, "golden-ear-6", QuizTopic.earTraining.rawValue, rank: 6, .wrong),
                answer(5, "golden-keys-2", .keysAndScales, rank: 2, .unanswered),
                answer(5, "golden-keys-3", .keysAndScales, rank: 3, .right),
            ],
            endedAt: moment(day: 1, hour: 8.25)),
        GoldenQuizDay(
            startedAt: moment(day: 2, hour: 8),
            answers: [answer(0, "golden-chords-5", .chords, rank: 5, .wrong)], endedAt: nil),
    ]

    /// Every topic at every rank, each answered right, wrong or left in
    /// turn, in the order asked.
    private static var everyTopicAndRank: [AnswerFacts] {
        let outcomes: [QuizOutcome] = [.right, .wrong, .unanswered]
        let pairs = QuizTopic.allCases.flatMap { topic in
            QuizRank.allCases.map { (topic, $0) }
        }
        return pairs.enumerated().map { order, pair in
            answer(
                order, "golden-\(pair.0.rawValue)-\(pair.1.rawValue)", pair.0,
                rank: pair.1.rawValue, outcomes[order % outcomes.count])
        }
    }

    /// The moment `hour` hours into the day `day` days after March 1,
    /// 2027, UTC.
    public static func moment(day: Int, hour: Double) -> Date {
        Date(timeIntervalSince1970: 1_803_859_200 + Double(day) * 86_400 + hour * 3_600)
    }

    /// An identity of its own, ending in `last`.
    static func id(_ last: UInt8) -> UUID {
        UUID(uuid: (0x60, 0x1D, 0xE0, 0x15, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, last))
    }

    static let songA = SongID(id(0xA1))
    /// Working On, a review of it kept: one not in Can play counts none.
    public static let songB = SongID(id(0xB2))
    static let songC = SongID(id(0xC3))
    /// A day of its own for each case of a day's rule.
    public static let songD = SongID(id(0xD4))
    /// A whole review, then a play-through and a part's review.
    public static let songE = SongID(id(0xE5))
    /// A review that stopped, then one that kept going.
    public static let songF = SongID(id(0xF6))
    /// A clean review, then two that stopped.
    public static let songG = SongID(id(0x07))
    /// A review that stopped before the song came into Can play.
    public static let songH = SongID(id(0x08))
    /// A review at the moment the song came into Can play.
    public static let songI = SongID(id(0x09))
    static let verse = SectionID(id(0x51))
    static let chorus = SectionID(id(0x52))
    static let solo = SectionID(id(0x53))
    static let verseD = SectionID(id(0x54))
    static let verseE = SectionID(id(0x55))

    private static func answer(
        _ order: Int, _ question: String, _ topic: QuizTopic, rank: Int, _ outcome: QuizOutcome
    ) -> AnswerFacts {
        answer(order, question, topic.rawValue, rank: rank, outcome)
    }

    private static func answer(
        _ order: Int, _ question: String, _ topic: String, rank: Int, _ outcome: QuizOutcome
    ) -> AnswerFacts {
        AnswerFacts(
            order: order, questionID: question, topic: topic, rank: rank,
            outcome: outcome.rawValue)
    }
}

/// A song of the golden history.
@_spi(DerivedFactsTesting)
public struct GoldenSong: Sendable {
    /// Its identity.
    public let id: SongID
    /// Its sections from the start.
    public let sections: [SongSection]
    /// Sections saved from the loop reps were played over, after them:
    /// those reps were kept as a plain loop, and saving the section
    /// marked them as its.
    public let sectionsSavedFromLoops: [SongSection]
    /// Where the person placed it, before any session.
    public let placed: GoldenPlacing

    init(
        id: SongID, sections: [SongSection] = [], sectionsSavedFromLoops: [SongSection] = [],
        placed: GoldenPlacing
    ) {
        self.id = id
        self.sections = sections
        self.sectionsSavedFromLoops = sectionsSavedFromLoops
        self.placed = placed
    }
}

/// Where a person placed a song of the golden history, and when.
@_spi(DerivedFactsTesting)
public struct GoldenPlacing: Sendable {
    /// The status.
    public let status: SongProgress.Status
    /// When it was set.
    public let at: Date
}

/// A quiz day of the golden history.
@_spi(DerivedFactsTesting)
public struct GoldenQuizDay: Sendable {
    /// When it started.
    public let startedAt: Date
    /// Its answers, as kept.
    public let answers: [AnswerFacts]
    /// When it ended; nil for one under way.
    public let endedAt: Date?

    /// The day it counts for.
    public var day: DayNumber { DayNumber(startedAt, in: GoldenHistory.calendar) }
}
