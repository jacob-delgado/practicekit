import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// Debug builds' check of a write before it saves: each derived fact
    /// the write changed an input of, by a row it inserted, changed or
    /// deleted, is folded afresh from its rows and compared with what is
    /// kept. One that differs fails the write
    /// (``Failure/derivedFactsNotKept``): a write into an ended session
    /// that skipped its recompute. It never writes, and leaves out anyone
    /// being removed, and anyone whose rows were built with other folds: a
    /// rebuild leaves their later quiz days on the earlier folds until its
    /// slice reaches them.
    func checkDerivedFactsKept() throws {
        let touched =
            context.insertedModelsArray + context.changedModelsArray + context.deletedModelsArray
        let days = Self.summaryDays(touchedBy: touched)
        let songs = try reviewedSongs(touchedBy: touched)
        let quizDays = Self.quizDays(touchedBy: touched)
        // A model deleted stays in the relationships that list it until
        // the context processes its changes, as a save does first: the
        // folds below read the rows as the save will keep them.
        context.processPendingChanges()
        try checkDaySummariesKept(on: days)
        try checkReviewFactsKept(of: songs)
        try checkQuizStandingsKept(from: quizDays)
    }

    /// Deletes `model` in a write of its own and recomputes nothing, as a
    /// write that forgot its recompute would, for a Debug build to refuse
    /// (``Failure/derivedFactsNotKept``) when `model` is an input of a
    /// derived row.
    @_spi(DerivedFactsTesting)
    public func deleteForgettingTheRecompute(_ model: some PersistentModel) throws {
        try write { context.delete(model) }
    }

    /// Each person's first ended quiz day `models` change an input of (an
    /// answer, the day's own row, a standing, or a question's latest
    /// answer), by the person's id.
    private static func quizDays(
        touchedBy models: [any PersistentModel]
    ) -> [PersistentIdentifier: (person: Person, from: DayNumber)] {
        var touched: [PersistentIdentifier: (person: Person, from: DayNumber)] = [:]
        for model in models {
            guard let (person, day) = quizDay(touchedBy: model) else { continue }
            let earlier = touched[person.persistentModelID]?.from ?? day
            touched[person.persistentModelID] = (person, min(earlier, day))
        }
        return touched
    }

    /// Each person's quiz days from the first `touched` names through
    /// their newest, folded afresh on the end kept before it and compared
    /// with what each keeps, and with the latest answers to their
    /// questions: a late answer moves every day after its own.
    private func checkQuizStandingsKept(
        from touched: [PersistentIdentifier: (person: Person, from: DayNumber)]
    ) throws {
        guard !touched.isEmpty else { return }
        let removed = Set(try idsOfPeopleRemoved())
        for (personID, (person, day)) in touched
        where !removed.contains(person.id) && derivedFactsAreCurrent(for: person) {
            switch try Self.quizFactsNotKept(of: personID, from: day, in: context) {
            case nil: continue
            case .standings(on: let day):
                throw Failure.derivedFactsNotKept(
                    "the quiz standings of person \(person.id) on day \(day.rawValue)")
            case .latestAnswers(from: let day):
                throw Failure.derivedFactsNotKept(
                    "the latest quiz answers of person \(person.id) from day \(day.rawValue)")
            }
        }
    }

    /// The person and ended quiz day whose standings, or questions' latest
    /// answers, `model` is an input of, or one of; nil for a row of a day
    /// under way.
    private static func quizDay(touchedBy model: any PersistentModel) -> (Person, DayNumber)? {
        if let row = model as? QuizQuestionSummary { return (row.person, row.latest.day) }
        let quizDay: QuizDay? =
            switch model {
            case let answer as QuizAnswer: answer.quizDay
            case let quizDay as QuizDay: quizDay
            case let row as QuizDayStanding: row.quizDay
            default: nil
            }
        guard let quizDay, quizDay.endedAt != nil else { return nil }
        return (quizDay.person, quizDay.day)
    }

    /// Each person's days `models` change an input of (a rep, a run
    /// through, a step or an ended session's own row, or a summary
    /// itself), by the person's id.
    private static func summaryDays(
        touchedBy models: [any PersistentModel]
    ) -> [PersistentIdentifier: (person: Person, days: Set<DayNumber>)] {
        var touched: [PersistentIdentifier: (person: Person, days: Set<DayNumber>)] = [:]
        for model in models {
            guard let (person, day) = summaryDay(touchedBy: model) else { continue }
            touched[person.persistentModelID, default: (person, [])].days.insert(day)
        }
        return touched
    }

    /// Each person's days `touched` names, folded afresh and compared with
    /// their summaries, speeds to a billionth.
    private func checkDaySummariesKept(
        on touched: [PersistentIdentifier: (person: Person, days: Set<DayNumber>)]
    ) throws {
        guard !touched.isEmpty else { return }
        let removed = Set(try idsOfPeopleRemoved())
        for (personID, (person, days)) in touched
        where !removed.contains(person.id) && derivedFactsAreCurrent(for: person) {
            let span = SummaryDays.days(days.map(\.rawValue))
            let folded = Self.daySummaries(
                of: try context.fetch(Self.endedSessions(of: personID, on: span)))
            let kept = try Self.keptDaySummaries(of: personID, on: span, in: context)
            if let day = folded.differing(from: kept).firstDay {
                throw Failure.derivedFactsNotKept(
                    "the day summaries of person \(person.id) on day \(day.rawValue)")
            }
        }
    }

    /// The person and day whose summaries `model` is an input of, or one
    /// of; nil for a row of no ended session's.
    private static func summaryDay(
        touchedBy model: any PersistentModel
    ) -> (Person, DayNumber)? {
        switch model {
        case let rep as RepRecord: endedDay(of: rep.step.session)
        case let run as RunThroughRecord: endedDay(of: run.rep.step.session)
        case let step as SessionStep: endedDay(of: step.session)
        case let session as PracticeSession: endedDay(of: session)
        case let row as SongDaySummary: (row.person, row.day)
        case let row as SectionDaySummary: (row.person, row.day)
        default: nil
        }
    }

    private static func endedDay(of session: PracticeSession) -> (Person, DayNumber)? {
        session.endedAt == nil ? nil : (session.person, session.day)
    }

    /// Each person's song whose whole reviews `models` change an input
    /// of: a run through, or a review step, of an ended session, the song
    /// a step reviewed before this write too; an ended session, for every
    /// song it kept a run through of; and a song's progress itself.
    private func reviewedSongs(touchedBy models: [any PersistentModel]) throws -> Set<ReviewedSong>
    {
        var touched: Set<ReviewedSong> = []
        for model in models { touched.formUnion(try reviewedSongs(touchedBy: model)) }
        return touched
    }

    /// Each song's progress `touched` names, folded afresh and compared
    /// with what it keeps.
    private func checkReviewFactsKept(of touched: Set<ReviewedSong>) throws {
        guard !touched.isEmpty else { return }
        let removed = Set(try idsOfPeopleRemoved())
        for key in touched where !removed.contains(key.personUUID) && key.isCurrent {
            for progress in try progressRows(ofSong: key.song, for: key.person) {
                guard try reviewFactsFromScratch(of: progress) != progress.reviewFacts else {
                    continue
                }
                throw Failure.derivedFactsNotKept(
                    "the review facts of person \(key.personUUID) on song \(progress.songID.uuid)")
            }
        }
    }

    /// The people's songs whose review facts `model` is an input of.
    private func reviewedSongs(touchedBy model: any PersistentModel) throws -> [ReviewedSong] {
        switch model {
        case let run as RunThroughRecord:
            return ReviewedSong.reviewed(in: [run.rep.step])
        case let step as SessionStep where step.kind == .review:
            return ReviewedSong.reviewed(in: [step]) + (try reviewedBeforeThisWrite(step))
        case let session as PracticeSession:
            return ReviewedSong.reviewed(in: session.orderedSteps.filter { $0.runThrough != nil })
        case let progress as SongProgress:
            return [ReviewedSong(person: progress.person, song: progress.song.persistentModelID)]
        default:
            return []
        }
    }

    /// The song `step`, of an ended session, reviewed as last saved, read
    /// apart from this write: none for a step it inserted.
    private func reviewedBeforeThisWrite(_ step: SessionStep) throws -> [ReviewedSong] {
        guard step.session.endedAt != nil else { return [] }
        let stepID = step.persistentModelID
        var saved = FetchDescriptor<SessionStep>(
            predicate: #Predicate { $0.persistentModelID == stepID })
        saved.fetchLimit = 1
        guard let song = try readingContext().fetch(saved).first?.reviewedSong else { return [] }
        return [ReviewedSong(person: step.session.person, song: song.persistentModelID)]
    }
}

/// A person's song whose review facts a write touched: the person,
/// whether their rows were built with this build's folds, and the song's
/// record.
private struct ReviewedSong: Hashable {
    let person: PersistentIdentifier
    let personUUID: UUID
    let isCurrent: Bool
    let song: PersistentIdentifier

    @MainActor
    init(person: Person, song: PersistentIdentifier) {
        self.person = person.persistentModelID
        personUUID = person.id
        isCurrent = person.derivedFactsFingerprint == Journal.derivedFactsFingerprint
        self.song = song
    }

    /// The songs `steps`, of ended sessions, reviewed.
    @MainActor
    static func reviewed(in steps: [SessionStep]) -> [ReviewedSong] {
        steps.compactMap { step in
            guard step.session.endedAt != nil, let song = step.reviewedSong else { return nil }
            return ReviewedSong(person: step.session.person, song: song.persistentModelID)
        }
    }
}

/// The keys two sets of day summaries hold otherwise: each one has and
/// the other hasn't, and each whose facts differ, speeds compared to a
/// billionth.
struct DifferingDays {
    /// The songs' days.
    var songs: Set<SongDayKey> = []
    /// The sections' days.
    var sections: Set<SectionDayKey> = []

    /// The first of their days; nil when they agree.
    var firstDay: DayNumber? {
        (songs.map(\.day) + sections.map(\.day)).min()
    }
}

extension DaySummaries {
    /// The keys `other` keeps otherwise.
    func differing(from other: DaySummaries) -> DifferingDays {
        DifferingDays(
            songs: Set(songs.keys).union(other.songs.keys).filter {
                songs[$0]?.compared != other.songs[$0]?.compared
            },
            sections: Set(sections.keys).union(other.sections.keys).filter {
                sections[$0]?.compared != other.sections[$0]?.compared
            })
    }
}

extension SongDayFacts {
    /// Its facts as derived facts compare them, each speed to a
    /// billionth.
    fileprivate var compared: [Int64?] {
        [
            practiced ? 1 : 0, ranThrough ? 1 : 0, heldSpeed?.quantized,
            fastestSpeed?.quantized, bestSpeed?.quantized, coldRun?.speed.quantized,
            coldRun.map { $0.isClean ? 1 : 0 }, coldRun.map { $0.isGuitarOff ? 1 : 0 },
            coldRun.map { $0.isKeyShifted ? 1 : 0 }, coldRanOverAPart ? 1 : 0, passed ? 1 : 0,
            lastSpeed?.quantized,
        ]
    }
}

extension SectionDayFacts {
    /// Its speeds as derived facts compare them, each to a billionth.
    fileprivate var compared: [Int64?] {
        [heldSpeed?.quantized, fastestSpeed?.quantized, bestSpeed?.quantized]
    }
}

extension Double {
    /// Rounded to a billionth, as derived facts compare it, so a change
    /// in its last bits (a library's rounding) compares the same; one too
    /// large to round so, by its bits.
    var quantized: Int64 {
        Int64(exactly: (self * 1e9).rounded()) ?? Int64(bitPattern: bitPattern)
    }
}
