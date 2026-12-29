import Foundation
import Journal
import Library
import Observation

/// What a window keeps for the person practicing alone: the models of
/// Today, the Journal, Progress, Learn, the quiz and Setlists, the songs'
/// status, the report being made, the setlist being played through and
/// the song played along with. Built for one person and thrown away as
/// someone else is chosen, so nothing read or begun for the person before
/// can show or save for the one chosen. Play, the looper, the play-along
/// and the session follow the person in ``WindowModels`` instead.
@MainActor
@Observable
final class PersonModels: Identifiable {
    /// Its own, never another's: the detail column is keyed by it, and an
    /// object's identifier can come again once the object is freed.
    let id = UUID()
    /// Who it's for, nil while nobody practices.
    let person: Person?
    /// Who it's for, by ID and name, as read when it was built: whose takes
    /// the window's songs record and list.
    let practicing: LibraryProblems.Owner?
    let today: TodayModel
    let journalScreen: JournalModel
    let progress: ProgressModel
    let learn: LearnModel
    let quiz: QuizModel
    let setlists: SetlistsModel
    let songStatus: SongStatusModel
    let reportSharing: ReportSharing
    /// The setlist being played through, if any.
    var setlistRun: SetlistRun?
    /// The song Play opened to play along with, guitar part off, for that
    /// visit only.
    var playingAlong: Song.ID?

    /// The models for `person`, on `journal`, whose failures `library`'s
    /// problems say, silent when `offline`; nothing is read until
    /// ``read()``.
    init(
        for person: Person?, on library: OpenLibrary, journal: Journal,
        preferences: PreferencesModel, offline: Bool
    ) {
        // What fails for them stays theirs once someone else practices.
        let practicing = person.map(LibraryProblems.Owner.init)
        let problems = library.problems.owned(by: practicing)
        self.person = person
        self.practicing = practicing
        today = TodayModel(
            for: person, journal: journal, problems: problems, preferences: preferences)
        journalScreen = JournalModel(
            for: person, journal: journal, problems: problems,
            between: Self.betweenMonthReadParts)
        progress = ProgressModel(for: person, journal: journal, problems: problems)
        learn = LearnModel(
            for: person, journal: journal, problems: problems, silent: offline,
            preferences: preferences)
        quiz = QuizModel(
            for: person, journal: journal, problems: problems, silent: offline,
            pitchOfA: { preferences.pitchOfA })
        setlists = SetlistsModel(for: person, journal: journal, problems: problems)
        songStatus = SongStatusModel(for: person, journal: journal, problems: problems)
        reportSharing = ReportSharing(for: person, problems: problems)
    }

    /// What the Journal's month read runs between its parts: anything
    /// else the main actor has to do, or what a UI test asks for.
    private static var betweenMonthReadParts: @MainActor () async -> Void {
        #if DEBUG
            UITestJournal.betweenMonthReadParts
        #else
            { await Task.yield() }
        #endif
    }

    /// Reads what the window shows of the person beside its screens, which
    /// read their own as they open: the songs' groups in the sidebar and
    /// the setlists the Song menu adds to.
    func read() {
        songStatus.refresh()
        setlists.refresh()
    }

    /// Stops what the person's screens sound: Learn's scales, cards and
    /// keys, and the quiz's questions.
    func stopSounds() {
        learn.stopSounds()
        quiz.stopSounds()
    }

    /// Reads everything again once Try Again got work done: what it saved
    /// may have been for the person's models made before this, which are
    /// gone, so these show it.
    func readAgain() {
        read()
        today.refresh()
        journalScreen.refresh()
        progress.refresh()
        learn.refresh()
        quiz.refresh()
    }
}

extension LibraryProblems.Owner {
    /// `person`, whose work it is.
    init(_ person: Person) {
        self.init(id: person.id, name: person.name)
    }
}
