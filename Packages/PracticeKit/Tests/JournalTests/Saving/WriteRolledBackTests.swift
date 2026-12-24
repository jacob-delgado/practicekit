import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing
import Theory

/// A write whose save was refused leaves nothing for a later write to
/// keep or read: a later change to the row it was under saves only that
/// change. On macOS 27.0.x a rollback left each row the write inserted in
/// the list of the row it was under, and the next save that changed that
/// row stored it, its values reset where each has a default, or was
/// refused (the Journal guide, *Writes and reads*).
@MainActor
struct WriteRolledBackTests {
    /// The song these tests practice.
    static let theSong = SongID()
    /// Another song a setlist holds.
    static let otherSong = SongID()

    static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A journal whose saves `store` makes, knowing the songs, with Sam.
    static func journal(on store: RefusingStore) throws -> (Journal, Person) {
        let journal = try store.journal()
        try journal.know(Self.theSong, Self.otherSong)
        return (journal, try journal.addPerson(named: "Sam", role: .student))
    }

    /// Sam's session on the song, its one step the song.
    static func session(of sam: Person, in journal: Journal) throws -> PracticeSession {
        try journal.startSession(
            for: sam, song: Self.theSong, steps: [(.song, 10)], at: noon, calendar: calendar)
    }

    /// A write that changes a session itself, and nothing under it.
    enum SessionChange: CaseIterable, Sendable {
        case paused, tuned, rated, ended

        @MainActor
        func make(on session: PracticeSession, in journal: Journal) throws {
            switch self {
            case .paused: try journal.savePaused(session, seconds: 30)
            case .tuned: try journal.saveTuning(session, seconds: 20)
            case .rated: try journal.rate(session, feeling: .aboutRight, note: "Smooth")
            case .ended:
                try journal.end(
                    session, as: .finished, at: noon + 600,
                    measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: [600]))
            }
        }

        /// Expects `session` changed as ``make(on:in:)`` changes it.
        @MainActor
        func expectMade(on session: PracticeSession) {
            switch self {
            case .paused: #expect(session.pausedSeconds == 30)
            case .tuned: #expect(session.tuningSeconds == 20)
            case .rated:
                #expect(session.feeling == .aboutRight)
                #expect(session.note == "Smooth")
            case .ended: #expect(session.state == .ended(.finished, at: noon + 600))
            }
        }
    }

    @Test(arguments: SessionChange.allCases)
    func helpRefusedIsKeptByNoChangeToItsSession(_ change: SessionChange) throws {
        // Arrange: help offered; then more offered, and a suggestion
        // taken, each refused
        let store = RefusingStore()
        let (journal, sam) = try Self.journal(on: store)
        let session = try Self.session(of: sam, in: journal)
        try journal.recordHelpShown(.missesInARow, in: session, at: Self.noon + 60)
        store.refusing { try journal.recordHelpShown(.tense, in: session, at: Self.noon + 120) }
        store.refusing {
            try journal.recordHelpTaken(.hearItFirst, in: session, at: Self.noon + 125)
        }

        // Act
        try change.make(on: session, in: journal)

        // Assert
        change.expectMade(on: session)
        let rows = try journal.rowCounts()
        #expect(rows["HelpShown"] == 1)
        #expect(rows["HelpTaken"] == 0)
        #expect(
            try journal.help(in: session) == [
                HelpEpisode(reason: "Three misses in a row", taken: [])
            ])
    }

    /// A write that changes a step itself, and nothing under it.
    enum StepChange: CaseIterable, Sendable {
        case entered, left

        @MainActor
        func make(on step: SessionStep, in journal: Journal) throws {
            switch self {
            case .entered: try journal.enter(step, at: noon + 180)
            case .left: try journal.leave(step, at: noon + 180)
            }
        }

        /// Expects `step` changed as ``make(on:in:)`` changes it.
        @MainActor
        func expectMade(on step: SessionStep) {
            switch self {
            case .entered: #expect(step.startedAt == noon + 180)
            case .left: #expect(step.endedAt == noon + 180)
            }
        }
    }

    @Test(arguments: StepChange.allCases)
    func aRepRefusedIsKeptByNoChangeToItsStep(_ change: StepChange) throws {
        // Arrange: a rep kept, then one refused
        let store = RefusingStore()
        let (journal, sam) = try Self.journal(on: store)
        let step = try #require(try Self.session(of: sam, in: journal).orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 80), in: step, at: Self.noon + 60)
        store.refusing {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: 90), in: step,
                at: Self.noon + 120)
        }

        // Act
        try change.make(on: step, in: journal)

        // Assert
        change.expectMade(on: step)
        #expect(try journal.rowCounts()["RepRecord"] == 1)
        #expect(step.orderedReps.map(\.playedAt) == [Self.noon + 60])
    }

    @Test func aStepWhoseOnlyRunWasRefusedTakesWhatItIsChangedTo() throws {
        // Arrange: a scale step on F major, its one run refused
        let store = RefusingStore()
        let (journal, sam) = try Self.journal(on: store)
        let session = try journal.startSession(
            for: sam, song: nil,
            steps: [
                .init(step: .tune, minutes: 1),
                .init(step: .scale, minutes: 4, item: .scale(id: "5-major-3")),
            ],
            at: Self.noon, calendar: Self.calendar)
        let step = try #require(session.orderedSteps.last)
        store.refusing {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .metronome(bpm: 80), in: step,
                at: Self.noon + 120)
        }

        // Act: changed in the step to D Dorian
        try journal.change(stepAt: 1, of: session, to: .scale(id: "2-dorian-1"))

        // Assert: no run played, so it works on D Dorian
        #expect(step.item == .scale(id: "2-dorian-1"))
        #expect(try journal.rowCounts()["RepRecord"] == 0)
    }

    /// Sam's setlist holding the song, and a write of the other song
    /// before it refused.
    private static func setlistWithSongsRefused(
        in journal: Journal, on store: RefusingStore, for sam: Person
    ) throws -> Setlist {
        let setlist = try journal.addSetlist(named: "Friday", for: sam, at: noon)
        try journal.setSongs([Self.theSong], of: setlist)
        store.refusing { try journal.setSongs([Self.otherSong, Self.theSong], of: setlist) }
        return setlist
    }

    @Test func anEntryRefusedIsKeptByNoRenameOfItsSetlist() throws {
        // Arrange
        let store = RefusingStore()
        let (journal, sam) = try Self.journal(on: store)
        let setlist = try Self.setlistWithSongsRefused(in: journal, on: store, for: sam)

        // Act
        try journal.rename(setlist, to: "Saturday")

        // Assert
        #expect(try journal.setlists(for: sam).map(\.name) == ["Saturday"])
        #expect(setlist.songIDs == [Self.theSong])
        #expect(try journal.rowCounts()["SetlistEntry"] == 1)
    }

    @Test func aSetlistRemovedAfterAWriteOfItsSongsWasRefusedLeavesNoEntry() throws {
        // Arrange
        let store = RefusingStore()
        let (journal, sam) = try Self.journal(on: store)
        let setlist = try Self.setlistWithSongsRefused(in: journal, on: store, for: sam)

        // Act
        try journal.remove(setlist)

        // Assert
        let rows = try journal.rowCounts()
        #expect(rows["Setlist"] == 0)
        #expect(rows["SetlistEntry"] == 0)
    }

    private static func answer(order: Int) -> QuizDay.Answer {
        QuizDay.Answer(
            order: order, questionID: "fretboard.note.6-\(order)", topic: "fretboard", rank: 1,
            outcome: .right, choice: "G", seconds: 7)
    }

    @Test func anAnswerRefusedAfterItsQuizEndedIsKeptByNoAnswerAfter() throws {
        // Arrange: the first answer kept and the quiz ended; the second,
        // kept after the end, refused
        let store = RefusingStore()
        let (journal, sam) = try Self.journal(on: store)
        let quiz = try #require(
            try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar))
        try journal.record(Self.answer(order: 0), in: quiz)
        try journal.endQuiz(quiz, early: true, at: Self.noon + 60)
        store.refusing { try journal.record(Self.answer(order: 1), in: quiz) }

        // Act: Try Again
        try journal.record(Self.answer(order: 1), in: quiz)

        // Assert
        let day = DateInterval(start: Self.calendar.startOfDay(for: Self.noon), duration: 86_400)
        let answers = try journal.quizAnswers(for: sam, in: day, calendar: Self.calendar)
        #expect(answers.map(\.answer.order) == [0, 1])
        #expect(quiz.rightAnswerCount == 2)
        #expect(try journal.rowCounts()["QuizAnswer"] == 2)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func aQuizEndRefusedLeavesNoStandingForItsEndTriedAgain() throws {
        // Arrange: an answer kept, then the quiz's end refused
        let store = RefusingStore()
        let (journal, sam) = try Self.journal(on: store)
        let quiz = try #require(
            try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar))
        try journal.record(Self.answer(order: 0), in: quiz)
        store.refusing { try journal.endQuiz(quiz, early: true, at: Self.noon + 60) }

        // Act: Try Again
        try journal.endQuiz(quiz, early: true, at: Self.noon + 60)

        // Assert: one standing a topic
        #expect(quiz.state == .ended(at: Self.noon + 60, early: true))
        #expect(try journal.rowCounts()["QuizDayStanding"] == QuizTopic.allCases.count)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func lyricsWhoseWriteWasRefusedAreNoLyrics() throws {
        // Arrange
        let store = RefusingStore()
        let (journal, _) = try Self.journal(on: store)

        // Act
        store.refusing {
            try journal.keepLyrics(
                SongLyrics(lines: [.init(time: 0, text: "First line")]), of: Self.theSong)
        }

        // Assert
        #expect(try journal.lyrics(of: Self.theSong) == nil)
    }

    @Test func aProgressionWhoseWriteWasRefusedIsNoProgression() throws {
        // Arrange
        let store = RefusingStore()
        let (journal, _) = try Self.journal(on: store)
        let chords = [
            try #require(Chord(symbol: "G")), try #require(Chord(symbol: "C")),
        ]

        // Act
        store.refusing { try journal.setProgression(chords, of: Self.theSong) }

        // Assert
        #expect(try journal.progression(of: Self.theSong) == [])
    }
}
