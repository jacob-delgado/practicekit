import Foundation
@_spi(DerivedFactsTesting) import Journal
import PracticeVocabulary
import Testing

/// Writes the golden history through the journal's own writes, each
/// value as the history keeps it, and folds the same values as the
/// journal's folds would.
@MainActor
enum GoldenWriter {
    /// Every day the golden history names, and a day each side.
    static var everyDay: ClosedRange<DayNumber> {
        let starts =
            GoldenHistory.sessions.map(\.startedAt) + GoldenHistory.quizDays.map(\.startedAt)
        let calendar = GoldenHistory.calendar
        let first = starts.min() ?? .distantPast
        let last = starts.max() ?? .distantPast
        return DayNumber(first - 86_400, in: calendar)...DayNumber(last + 86_400, in: calendar)
    }

    /// The day summaries of its written sessions that ended.
    static var daySummaries: DaySummaries {
        let ended = GoldenHistory.sessions.filter { $0.endedAt != nil }
        return DaySummaryFold.fold(
            ended.map { $0.facts(id: UUID()) }, runs: ended.flatMap(\.runs),
            inARow: PracticeMethod.cleanInARow)
    }

    /// Each song's whole reviews since it came into Can play, in its
    /// sessions that ended.
    static var reviewFacts: [SongID: ReviewFacts] {
        let runs = GoldenHistory.sessions.filter { $0.endedAt != nil }.flatMap(\.runs)
            .sorted { $0.playedAt < $1.playedAt }
        return Dictionary(
            uniqueKeysWithValues: GoldenHistory.songs.map { song in
                let since = song.placed.status.canPlay ? song.placed.at : nil
                return (
                    song.id,
                    ReviewFold.fromScratch(
                        newestFirst: runs.filter { $0.song == song.id }.reversed(), since: since)
                )
            })
    }

    /// Each ended quiz day's standings, folded in turn.
    static var quizStandings: [DayNumber: QuizDayFacts] {
        var previous = QuizStandingsFold.start
        var standings: [DayNumber: QuizDayFacts] = [:]
        for quizDay in GoldenHistory.quizDays where quizDay.endedAt != nil {
            previous = QuizStandingsFold.fold(previous, answers: quizDay.answers)
            standings[quizDay.day] = previous
        }
        return standings
    }

    /// Each question's latest answer, the day under way's on top.
    static var latestAnswers: [String: QuizLatestAnswer] {
        GoldenHistory.quizDays.reduce(into: [:]) { latest, quizDay in
            latest.merge(QuizStandingsFold.latest(of: quizDay.answers, on: quizDay.day)) { $1 }
        }
    }

    /// Writes the whole golden history for `person`: its songs and where
    /// they placed them, its sessions, its loops saved as sections and
    /// every section renamed, then its quiz days.
    static func writeAll(for person: Person, in journal: Journal) async throws {
        try know(GoldenHistory.songs, for: person, in: journal)
        for session in GoldenHistory.sessions { try write(session, for: person, in: journal) }
        try await saveLoopsAndRename(GoldenHistory.songs, for: person, in: journal)
        for quizDay in GoldenHistory.quizDays { try write(quizDay, for: person, in: journal) }
    }

    /// Imports `songs` with their sections, and places each for `person`.
    static func know(_ songs: [GoldenSong], for person: Person, in journal: Journal) throws {
        for song in songs {
            try journal.know(song.id)
            try journal.setSections(SongSections(song.sections), of: song.id)
            try journal.setStatus(song.placed.status, of: song.id, for: person, at: song.placed.at)
        }
    }

    /// Writes `golden` for `person`: its steps, their reps, its reviews'
    /// ratings, and its end.
    static func write(_ golden: GoldenSession, for person: Person, in journal: Journal) throws {
        let session = try journal.startSession(
            for: person, song: golden.song, steps: golden.steps.map(plan), at: golden.startedAt,
            calendar: GoldenHistory.calendar)
        for (step, written) in zip(session.orderedSteps, golden.steps) {
            for rep in written.reps {
                try journal.recordRep(
                    clean: rep.isClean, coldRun: rep.isColdRun, tempo: tempo(of: rep),
                    guitar: rep.isGuitarOff ? .silent : .heard,
                    keyShiftSemitones: rep.keyShiftSemitones, covering: try coverage(of: rep),
                    over: rep.loop, in: step, at: rep.playedAt)
            }
            if let rating = written.rating, let run = written.reps.first {
                try journal.keepRunThrough(rating, ofRunAt: run.playedAt, in: step)
            }
        }
        if let ended = golden.endedAt { try journal.finish(session, at: ended, pausedSeconds: 0) }
    }

    /// Saves each section saved from a loop, marking the reps played over
    /// it, then renames every section.
    static func saveLoopsAndRename(
        _ songs: [GoldenSong], for person: Person, in journal: Journal
    ) async throws {
        for song in songs {
            for section in song.sectionsSavedFromLoops {
                try journal.section(section, of: song.id)
                try await journal.markLoopRuns(
                    over: section.range, ofSong: song.id, for: person, asSection: section.id)
            }
            let renamed = try journal.sections(of: song.id).all.map {
                SongSection(id: $0.id, name: "\($0.name), renamed", start: $0.start, end: $0.end)
            }
            try journal.setSections(SongSections(renamed), of: song.id)
        }
    }

    /// Writes `golden` for `person`: its answers, and its end.
    static func write(_ golden: GoldenQuizDay, for person: Person, in journal: Journal) throws {
        let quiz = try #require(
            try journal.startQuiz(
                for: person, at: golden.startedAt, calendar: GoldenHistory.calendar))
        for answer in golden.answers {
            try journal.record(
                QuizDay.Answer(
                    order: answer.order, questionID: answer.questionID, topic: answer.topic,
                    rank: answer.rank, outcome: try #require(QuizOutcome(rawValue: answer.outcome)),
                    choice: "", seconds: 1),
                in: quiz)
        }
        if let ended = golden.endedAt { try journal.endQuiz(quiz, early: false, at: ended) }
    }

    /// `step`'s plan: its part, or the song it reviews.
    private static func plan(_ step: GoldenStep) -> SessionStep.Plan {
        SessionStep.Plan(
            step: step.step, minutes: 5,
            item: step.part.map { .section(id: $0) } ?? step.reviewed.map { .song($0) })
    }

    /// `rep`'s tempo, as kept.
    private static func tempo(of rep: RepFacts) -> RepTempo {
        if let speed = rep.songSpeed { return .song(speed: speed) }
        return rep.metronomeBPM.map { .metronome(bpm: $0) } ?? .unmeasured
    }

    /// What `rep` covered, as a write says it: a section saved from a
    /// loop only later, a plain loop; the whole song for a rep a step
    /// that doesn't play its session's song keeps none.
    private static func coverage(of rep: RepFacts) throws -> RepCoverage {
        switch rep.coverage {
        case .song, nil: return .wholeSong
        case .section:
            let section = try #require(rep.coveredSection)
            let savedLater = GoldenHistory.songs.flatMap(\.sectionsSavedFromLoops).map(\.id)
            return savedLater.contains(section) ? .loop : .section(id: section, name: "")
        case .loop: return .loop
        case .click: return .clickAlone
        }
    }
}
