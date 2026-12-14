import Foundation
import SwiftData

/// Everything in a journal as plain values, for a backup file: people and
/// all they did. Versioned, so a later app can read an older backup.
public struct JournalArchive: Codable, Equatable, Sendable {
    /// This format's version, raised when an older app would drop or
    /// misread something in it (`Backup/CLAUDE.md`), so that app refuses
    /// it instead. In version 2 a seven-note scale's numbered position is
    /// a rebuilt shape, so a version 1 backup's progress on one is on
    /// another. In version 3 a review step's first rep is its run through,
    /// with how a missed one ended beside it, which an older app would
    /// drop. Version 4 carries the reviewers' replies taken in, with when
    /// each was sent, which an older app would drop too.
    public static let currentVersion = 4

    /// An empty archive of the current version.
    public init() {}

    // A property left out of the keys is never written, without a word:
    // JournalArchiveTests' aFullJournalsArchiveWritesEveryField finds one.
    private enum CodingKeys: String, CodingKey {
        case version, people, sessions, goals, songProgress, playTimes, scales, drills, lessons
        case help, songRatings, stepTimes, cards
        case savedHelpShown = "helpShown"
        case savedQuizDays = "quizDays"
        case savedQuizAnswers = "quizAnswers"
        case savedSetlists = "setlists"
        case savedOnlineLookups = "onlineLookups"
        case savedSessionEndings = "sessionEndings"
        case savedStepDetails = "stepDetails"
        case savedTheoryLessonsDone = "theoryLessonsDone"
        case savedCardAnswers = "cardAnswers"
        case savedGatePartPasses = "gatePartPasses"
        case savedGuitarOffReps = "guitarOffReps"
        case savedCoveredReps = "coveredReps"
        case savedScaleColdRuns = "scaleColdRuns"
        case savedLoopedReps = "loopedReps"
        case savedKeyShiftedReps = "keyShiftedReps"
        case savedRunThroughs = "runThroughs"
        case savedCanPlayEntries = "canPlayEntries"
        case savedReportComments = "reportComments"
        case savedReportSuggestions = "reportSuggestions"
        case savedRepliesTakenBack = "repliesTakenBack"
    }

    /// The format's version.
    public var version = currentVersion
    /// The people.
    public var people: [PersonRecord] = []
    /// Their sessions.
    public var sessions: [SessionRecord] = []
    /// Their goals.
    public var goals: [GoalRecord] = []
    /// Where each is with each song.
    public var songProgress: [SongProgressRecord] = []
    /// Their time just playing.
    public var playTimes: [PlayTimeRecord] = []
    /// Their scale progress.
    public var scales: [ScaleRecord] = []
    /// Their chord change minutes.
    public var drills: [DrillRecord] = []
    /// Their lesson days.
    public var lessons: [LessonRecord] = []
    /// The coach suggestions they took.
    public var help: [HelpRecord] = []
    /// Why help appeared. Empty in a backup made before it was kept.
    public var helpShown: [HelpShownRecord] {
        get { savedHelpShown ?? [] }
        set { savedHelpShown = newValue }
    }
    private var savedHelpShown: [HelpShownRecord]?
    /// How songs felt in sessions.
    public var songRatings: [SongRatingRecord] = []
    /// Steps' planned and actual times.
    public var stepTimes: [StepTimeRecord] = []
    /// Their flash cards.
    public var cards: [CardRecord] = []
    /// Their Daily Quiz days. Empty in a backup made before the quiz.
    public var quizDays: [QuizDayRecord] {
        get { savedQuizDays ?? [] }
        set { savedQuizDays = newValue }
    }
    private var savedQuizDays: [QuizDayRecord]?
    /// Their Daily Quiz answers. Empty in a backup made before the quiz.
    public var quizAnswers: [QuizAnswerRecord] {
        get { savedQuizAnswers ?? [] }
        set { savedQuizAnswers = newValue }
    }
    private var savedQuizAnswers: [QuizAnswerRecord]?
    /// Their setlists. Empty in a backup made before setlists.
    public var setlists: [SetlistRecord] {
        get { savedSetlists ?? [] }
        set { savedSetlists = newValue }
    }
    private var savedSetlists: [SetlistRecord]?
    /// What each lets PracticeKit look up online. Empty in a backup made
    /// before it was asked.
    public var onlineLookups: [OnlineLookupsRecord] {
        get { savedOnlineLookups ?? [] }
        set { savedOnlineLookups = newValue }
    }
    private var savedOnlineLookups: [OnlineLookupsRecord]?
    /// How sessions ended. Empty in a backup made before it was kept.
    public var sessionEndings: [SessionEndingRecord] {
        get { savedSessionEndings ?? [] }
        set { savedSessionEndings = newValue }
    }
    private var savedSessionEndings: [SessionEndingRecord]?
    /// What steps were, in words. Empty in a backup made before it was kept.
    public var stepDetails: [StepDetailRecord] {
        get { savedStepDetails ?? [] }
        set { savedStepDetails = newValue }
    }
    private var savedStepDetails: [StepDetailRecord]?
    /// The Theory lessons marked done. Empty in a backup made before they
    /// were kept.
    public var theoryLessonsDone: [TheoryLessonDoneRecord] {
        get { savedTheoryLessonsDone ?? [] }
        set { savedTheoryLessonsDone = newValue }
    }
    private var savedTheoryLessonsDone: [TheoryLessonDoneRecord]?
    /// Every flash card answer. Empty in a backup made before they were
    /// kept.
    public var cardAnswers: [CardAnswerRecord] {
        get { savedCardAnswers ?? [] }
        set { savedCardAnswers = newValue }
    }
    private var savedCardAnswers: [CardAnswerRecord]?
    /// When each gate part was first passed. Empty in a backup made before
    /// they were kept.
    public var gatePartPasses: [GatePartPassRecord] {
        get { savedGatePartPasses ?? [] }
        set { savedGatePartPasses = newValue }
    }
    private var savedGatePartPasses: [GatePartPassRecord]?
    /// The reps played with the guitar off. Empty in a backup made before
    /// they were kept.
    public var guitarOffReps: [GuitarOffRepRecord] {
        get { savedGuitarOffReps ?? [] }
        set { savedGuitarOffReps = newValue }
    }
    private var savedGuitarOffReps: [GuitarOffRepRecord]?
    /// What each rep covered. Empty in a backup made before it was kept.
    public var coveredReps: [CoveredRepRecord] {
        get { savedCoveredReps ?? [] }
        set { savedCoveredReps = newValue }
    }
    private var savedCoveredReps: [CoveredRepRecord]?
    /// The loops reps were played over. Empty in a backup made before
    /// they were kept.
    public var loopedReps: [LoopedRepRecord] {
        get { savedLoopedReps ?? [] }
        set { savedLoopedReps = newValue }
    }
    private var savedLoopedReps: [LoopedRepRecord]?
    /// How far Key moved the song for each rep played with it moved. Empty
    /// in a backup made before it was kept.
    public var keyShiftedReps: [KeyShiftedRepRecord] {
        get { savedKeyShiftedReps ?? [] }
        set { savedKeyShiftedReps = newValue }
    }
    private var savedKeyShiftedReps: [KeyShiftedRepRecord]?
    /// Each review's run through its song. Empty in a backup made before
    /// they were kept.
    public var runThroughs: [RunThroughRecord] {
        get { savedRunThroughs ?? [] }
        set { savedRunThroughs = newValue }
    }
    private var savedRunThroughs: [RunThroughRecord]?
    /// When each song last came into Can play. Empty in a backup made
    /// before it was kept.
    public var canPlayEntries: [CanPlayEntryRecord] {
        get { savedCanPlayEntries ?? [] }
        set { savedCanPlayEntries = newValue }
    }
    private var savedCanPlayEntries: [CanPlayEntryRecord]?
    /// The runs of passed scales from memory. Empty in a backup made
    /// before they were kept.
    public var scaleColdRuns: [ScaleColdRunRecord] {
        get { savedScaleColdRuns ?? [] }
        set { savedScaleColdRuns = newValue }
    }
    private var savedScaleColdRuns: [ScaleColdRunRecord]?
    /// The reviewers' comments taken in from replies. Empty in a backup
    /// made before they were carried.
    public var reportComments: [ReportCommentRecord] {
        get { savedReportComments ?? [] }
        set { savedReportComments = newValue }
    }
    private var savedReportComments: [ReportCommentRecord]?
    /// The reviewers' suggestions taken in from replies, with the person's
    /// answers. Empty in a backup made before they were carried.
    public var reportSuggestions: [ReportSuggestionRecord] {
        get { savedReportSuggestions ?? [] }
        set { savedReportSuggestions = newValue }
    }
    private var savedReportSuggestions: [ReportSuggestionRecord]?
    /// When a later reply took a comment or suggestion back, for the
    /// items no longer kept. Empty in a backup made before replies were
    /// carried.
    public var repliesTakenBack: [ReplySentRecord] {
        get { savedRepliesTakenBack ?? [] }
        set { savedRepliesTakenBack = newValue }
    }
    private var savedRepliesTakenBack: [ReplySentRecord]?

    /// How many records of each kind, for a summary.
    public var recordCount: Int {
        people.count + sessions.count + goals.count + songProgress.count + playTimes.count
            + scales.count + drills.count + lessons.count + help.count + helpShown.count
            + songRatings.count
            + stepTimes.count + cards.count + quizDays.count + quizAnswers.count
            + setlists.count + onlineLookups.count + sessionEndings.count + stepDetails.count
            + theoryLessonsDone.count + cardAnswers.count + gatePartPasses.count
            + guitarOffReps.count + coveredReps.count + loopedReps.count + scaleColdRuns.count
            + keyShiftedReps.count + runThroughs.count + canPlayEntries.count
            + reportComments.count + reportSuggestions.count + repliesTakenBack.count
    }
}

/// The records, one kind of the journal's each.
extension JournalArchive {
    /// A person.
    public struct PersonRecord: Codable, Equatable, Sendable {
        let id: UUID, name: String, role: String, color: String, createdAt: Date
    }

    /// One rep.
    public struct RepRecordValue: Codable, Equatable, Sendable {
        let id: UUID, isClean: Bool, isColdRun: Bool, tempoBPM: Int?, playedAt: Date
    }

    /// One step of a session, with its reps.
    public struct StepRecord: Codable, Equatable, Sendable {
        let id: UUID, order: Int, kind: String, plannedMinutes: Int, startedAt: Date?,
            endedAt: Date?
        let reps: [RepRecordValue]
    }

    /// A session, with its steps.
    public struct SessionRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID?, plannedMinutes: Int, songPath: String?, startedAt: Date
        let endedAt: Date?, pausedSeconds: Double, feeling: String?, note: String
        let steps: [StepRecord]
    }

    /// A goal.
    public struct GoalRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID?, day: Date, kind: String, text: String, source: String
        let isDone: Bool, createdAt: Date
        /// The goal's number, if it has one; absent in older backups.
        var target: Int?
        /// The key of the item it is for, if it names one; absent in older
        /// backups.
        var item: String?
        /// The start of the last day a teacher's goal runs; absent for a
        /// goal of one day, and in older backups.
        var dueBy: Date?
    }

    /// Where a person is with a song.
    public struct SongProgressRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID?, songPath: String, status: String, canPlaySince: Date?
        let changedAt: Date
    }

    /// Time just playing a song.
    public struct PlayTimeRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID?, songPath: String, startedAt: Date, seconds: Double
        let countsAsPractice: Bool
    }

    /// Progress on a scale.
    public struct ScaleRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, scaleID: String, partsPassed: [String], passedAt: Date?
        let reviewedAt: Date?
    }

    /// A minute of chord changes.
    public struct DrillRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, songPath: String, change: String, count: Int, at: Date
    }

    /// A lesson day.
    public struct LessonRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, day: Date, feeling: String?, note: String
    }

    /// A coach suggestion taken.
    public struct HelpRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, sessionID: UUID, suggestion: String, at: Date
    }

    /// A time help appeared, and why.
    public struct HelpShownRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, sessionID: UUID, reason: String, at: Date
    }

    /// How a song felt in a session.
    public struct SongRatingRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, sessionID: UUID, songPath: String, feeling: String
    }

    /// A step's planned and actual time.
    public struct StepTimeRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, sessionID: UUID, order: Int, kind: String
        let plannedSeconds: Double, actualSeconds: Double
    }

    /// A flash card's box and last review.
    public struct CardRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, cardID: String, box: Int, reviewedAt: Date, wasRight: Bool
        let reviews: Int
    }

    /// A day's Daily Quiz.
    public struct QuizDayRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, day: Date, startedAt: Date, endedAt: Date?, endedEarly: Bool
    }

    /// One question of a Daily Quiz.
    public struct QuizAnswerRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, day: Date, order: Int, questionID: String, topic: String
        let rank: Int, outcome: String, choice: String, seconds: Double
    }

    /// A setlist: its songs in order.
    public struct SetlistRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, name: String, songPaths: [String], createdAt: Date
    }

    /// How a session ended.
    public struct SessionEndingRecord: Codable, Equatable, Sendable {
        let id: UUID, sessionID: UUID, personID: UUID, reason: String, at: Date
    }

    /// What a step of a session was, in words.
    public struct StepDetailRecord: Codable, Equatable, Sendable {
        let id: UUID, sessionID: UUID, personID: UUID, order: Int, title: String, item: String?
    }

    /// A Theory lesson marked done.
    public struct TheoryLessonDoneRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, lessonID: String, doneAt: Date
    }

    /// One answer to a flash card.
    public struct CardAnswerRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, cardID: String, answeredAt: Date, wasRight: Bool
    }

    /// When a part of a scale's gate was first passed.
    public struct GatePartPassRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, scaleID: String, part: String, passedAt: Date
    }

    /// A rep played with the guitar off.
    public struct GuitarOffRepRecord: Codable, Equatable, Sendable {
        let id: UUID, repID: UUID, personID: UUID
    }

    /// What a rep covered: the whole song, a section or a plain loop.
    public struct CoveredRepRecord: Codable, Equatable, Sendable {
        let id: UUID, repID: UUID, personID: UUID, kind: String
        let sectionID: String?, sectionName: String?
    }

    /// The loop a rep was played over.
    public struct LoopedRepRecord: Codable, Equatable, Sendable {
        let id: UUID, repID: UUID, personID: UUID
        let startSeconds: Double, endSeconds: Double, leewaySeconds: Double
    }

    /// How far Key moved the song for a rep.
    public struct KeyShiftedRepRecord: Codable, Equatable, Sendable {
        let id: UUID, repID: UUID, personID: UUID, semitones: Int
    }

    /// A review's run through its song: what it played and how it went.
    public struct RunThroughRecord: Codable, Equatable, Sendable {
        let id: UUID, repID: UUID, personID: UUID, item: String, playedAt: Date
        let rating: ReviewRun.Rating, onceMoreRepIDs: [UUID]
    }

    /// When a song last came into Can play.
    public struct CanPlayEntryRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, songPath: String, enteredAt: Date
    }

    /// A run of a passed scale from memory.
    public struct ScaleColdRunRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, scaleID: String, playedAt: Date, isClean: Bool
        let relearnedPart: String?
    }

    /// What a person lets PracticeKit look up online.
    public struct OnlineLookupsRecord: Codable, Equatable, Sendable {
        let id: UUID, personID: UUID, coverArt: Bool, lyrics: Bool, chosenAt: Date
    }
}

extension Journal {
    /// Everything in the journal, as plain values.
    public func archive() throws -> JournalArchive {
        func all<T: PersistentModel>(_ type: T.Type) throws -> [T] {
            try context.fetch(FetchDescriptor<T>())
        }
        var archive = JournalArchive()
        archive.people = try all(Person.self).map {
            .init(
                id: $0.id, name: $0.name, role: $0.roleValue, color: $0.color,
                createdAt: $0.createdAt)
        }
        archive.sessions = try all(PracticeSession.self).map { session in
            .init(
                id: session.id, personID: session.person?.id,
                plannedMinutes: session.plannedMinutes,
                songPath: session.songPath, startedAt: session.startedAt, endedAt: session.endedAt,
                pausedSeconds: session.pausedSeconds, feeling: session.feelingValue,
                note: session.note,
                steps: session.orderedSteps.map { step in
                    .init(
                        id: step.id, order: step.order, kind: step.kind,
                        plannedMinutes: step.plannedMinutes,
                        startedAt: step.startedAt, endedAt: step.endedAt,
                        reps: step.orderedReps.map {
                            .init(
                                id: $0.id, isClean: $0.isClean, isColdRun: $0.isColdRun,
                                tempoBPM: $0.tempoBPM,
                                playedAt: $0.playedAt)
                        })
                })
        }
        try archiveRest(into: &archive)
        return archive
    }

    /// Goals, songs and the records that name their person by ID.
    private func archiveRest(into archive: inout JournalArchive) throws {
        func all<T: PersistentModel>(_ type: T.Type) throws -> [T] {
            try context.fetch(FetchDescriptor<T>())
        }
        let targets = try all(GoalTarget.self).reduce(into: [UUID: Int]()) {
            $0[$1.goalID] = $1.value
        }
        let items = try all(GoalItem.self).reduce(into: [UUID: String]()) {
            $0[$1.goalID] = $1.key
        }
        let dueDays = try all(GoalDueDay.self).reduce(into: [UUID: Date]()) {
            $0[$1.goalID] = $1.day
        }
        archive.goals = try all(Goal.self).map {
            .init(
                id: $0.id, personID: $0.person?.id, day: $0.day, kind: $0.kindValue, text: $0.text,
                source: $0.sourceValue, isDone: $0.isDone, createdAt: $0.createdAt,
                target: targets[$0.id], item: items[$0.id], dueBy: dueDays[$0.id])
        }
        archive.songProgress = try all(SongProgress.self).map {
            .init(
                id: $0.id, personID: $0.person?.id, songPath: $0.songPath, status: $0.statusValue,
                canPlaySince: $0.canPlaySince, changedAt: $0.changedAt)
        }
        archive.playTimes = try all(PlayTime.self).map {
            .init(
                id: $0.id, personID: $0.person?.id, songPath: $0.songPath, startedAt: $0.startedAt,
                seconds: $0.seconds, countsAsPractice: $0.countsAsPractice)
        }
        try archiveSkills(into: &archive)
    }

    /// The records that name their person by ID.
    private func archiveSkills(into archive: inout JournalArchive) throws {
        func all<T: PersistentModel>(_ type: T.Type) throws -> [T] {
            try context.fetch(FetchDescriptor<T>())
        }
        archive.scales = try all(ScaleProgress.self).map {
            .init(
                id: $0.id, personID: $0.personID, scaleID: $0.scaleID, partsPassed: $0.partsPassed,
                passedAt: $0.passedAt, reviewedAt: $0.reviewedAt)
        }
        archive.drills = try all(ChangeDrill.self).map {
            .init(
                id: $0.id, personID: $0.personID, songPath: $0.songPath, change: $0.change,
                count: $0.count, at: $0.at)
        }
        archive.lessons = try all(LessonDay.self).map {
            .init(
                id: $0.id, personID: $0.personID, day: $0.day, feeling: $0.feelingValue,
                note: $0.note)
        }
        archive.help = try all(HelpTaken.self).map {
            .init(
                id: $0.id, personID: $0.personID, sessionID: $0.sessionID,
                suggestion: $0.suggestion, at: $0.at)
        }
        archive.helpShown = try all(HelpShown.self).map {
            .init(
                id: $0.id, personID: $0.personID, sessionID: $0.sessionID, reason: $0.reason,
                at: $0.at)
        }
        archive.songRatings = try all(SongRating.self).map {
            .init(
                id: $0.id, personID: $0.personID, sessionID: $0.sessionID, songPath: $0.songPath,
                feeling: $0.feelingValue)
        }
        archive.stepTimes = try all(StepTime.self).map {
            .init(
                id: $0.id, personID: $0.personID, sessionID: $0.sessionID, order: $0.order,
                kind: $0.kind,
                plannedSeconds: $0.plannedSeconds, actualSeconds: $0.actualSeconds)
        }
        archive.cards = try all(CardReview.self).map {
            .init(
                id: $0.id, personID: $0.personID, cardID: $0.cardID, box: $0.box,
                reviewedAt: $0.reviewedAt,
                wasRight: $0.wasRight, reviews: $0.reviews)
        }
        try archiveQuizzes(into: &archive)
    }

    /// The Daily Quiz's days and answers, and setlists.
    private func archiveQuizzes(into archive: inout JournalArchive) throws {
        func all<T: PersistentModel>(_ type: T.Type) throws -> [T] {
            try context.fetch(FetchDescriptor<T>())
        }
        archive.quizDays = try all(QuizDay.self).map {
            .init(
                id: $0.id, personID: $0.personID, day: $0.day, startedAt: $0.startedAt,
                endedAt: $0.endedAt, endedEarly: $0.endedEarly)
        }
        archive.quizAnswers = try all(QuizAnswer.self).map {
            .init(
                id: $0.id, personID: $0.personID, day: $0.day, order: $0.order,
                questionID: $0.questionID, topic: $0.topic, rank: $0.rank, outcome: $0.outcome,
                choice: $0.choice, seconds: $0.seconds)
        }
        archive.setlists = try all(Setlist.self).map {
            .init(
                id: $0.id, personID: $0.personID, name: $0.name, songPaths: $0.songPaths,
                createdAt: $0.createdAt)
        }
        archive.sessionEndings = try all(SessionEnding.self).map {
            .init(
                id: $0.id, sessionID: $0.sessionID, personID: $0.personID, reason: $0.reasonValue,
                at: $0.at)
        }
        archive.stepDetails = try all(StepDetail.self).map {
            .init(
                id: $0.id, sessionID: $0.sessionID, personID: $0.personID, order: $0.order,
                title: $0.title, item: $0.item)
        }
        archive.onlineLookups = try all(OnlineLookups.self).map {
            .init(
                id: $0.id, personID: $0.personID, coverArt: $0.coverArt, lyrics: $0.lyrics,
                chosenAt: $0.chosenAt)
        }
        archive.theoryLessonsDone = try all(TheoryLessonDone.self).map {
            .init(id: $0.id, personID: $0.personID, lessonID: $0.lessonID, doneAt: $0.doneAt)
        }
        archive.cardAnswers = try all(CardAnswer.self).map {
            .init(
                id: $0.id, personID: $0.personID, cardID: $0.cardID, answeredAt: $0.answeredAt,
                wasRight: $0.wasRight)
        }
        try archiveScaleMarks(into: &archive)
        try archiveRepMarks(into: &archive)
        try archiveReplies(into: &archive)
    }

    /// What is kept beside a scale's progress: when each part of its gate
    /// first passed, and its runs from memory.
    private func archiveScaleMarks(into archive: inout JournalArchive) throws {
        archive.gatePartPasses = try context.fetch(FetchDescriptor<GatePartPass>()).map {
            .init(
                id: $0.id, personID: $0.personID, scaleID: $0.scaleID, part: $0.part,
                passedAt: $0.passedAt)
        }
        archive.scaleColdRuns = try context.fetch(FetchDescriptor<ScaleColdRun>()).map {
            .init(
                id: $0.id, personID: $0.personID, scaleID: $0.scaleID, playedAt: $0.playedAt,
                isClean: $0.isClean, relearnedPart: $0.relearnedPart)
        }
    }

    /// What is kept beside a rep: the guitar off, what it covered, the
    /// loop, Key, and how a review's run ended.
    private func archiveRepMarks(into archive: inout JournalArchive) throws {
        archive.guitarOffReps = try context.fetch(FetchDescriptor<GuitarOffRep>()).map {
            .init(id: $0.id, repID: $0.repID, personID: $0.personID)
        }
        archive.coveredReps = try context.fetch(FetchDescriptor<CoveredRep>()).map {
            .init(
                id: $0.id, repID: $0.repID, personID: $0.personID, kind: $0.kind,
                sectionID: $0.sectionID, sectionName: $0.sectionName)
        }
        archive.loopedReps = try context.fetch(FetchDescriptor<LoopedRep>()).map {
            .init(
                id: $0.id, repID: $0.repID, personID: $0.personID, startSeconds: $0.startSeconds,
                endSeconds: $0.endSeconds, leewaySeconds: $0.leewaySeconds)
        }
        archive.keyShiftedReps = try context.fetch(FetchDescriptor<KeyShiftedRep>()).map {
            .init(id: $0.id, repID: $0.repID, personID: $0.personID, semitones: $0.semitones)
        }
        archive.runThroughs = try context.fetch(FetchDescriptor<KeptRunThrough>()).map {
            .init(
                id: $0.id, repID: $0.repID, personID: $0.personID, item: $0.item,
                playedAt: $0.playedAt, rating: $0.rating, onceMoreRepIDs: $0.onceMoreRepIDs)
        }
        archive.canPlayEntries = try context.fetch(FetchDescriptor<CanPlayEntry>()).map {
            .init(id: $0.id, personID: $0.personID, songPath: $0.songPath, enteredAt: $0.enteredAt)
        }
    }
}
