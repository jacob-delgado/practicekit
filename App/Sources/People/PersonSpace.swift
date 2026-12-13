import Journal
import Library
import Observation

/// All a window keeps for the person practicing: every screen's model and
/// the setlist being played through. Built for one person and thrown away
/// as someone else is chosen, so nothing read or begun for the person
/// before can show or save for the one chosen (``WindowSpace``).
@MainActor
@Observable
final class PersonSpace: Identifiable {
    /// Who it's for, nil while nobody practices.
    let person: Person?
    let today: TodayModel
    let journal: JournalModel
    let progress: ProgressModel
    let learn: LearnModel
    let quiz: QuizModel
    let setlists: SetlistsModel
    let songStatus: SongStatusModel
    let reportSharing: ReportSharing
    /// The setlist being played through, if any.
    var setlistRun: SetlistRun?

    /// The models for `person`, on `library`'s journal, silent when
    /// `offline`; nothing is read until ``read()``.
    init(for person: Person?, on library: OpenLibrary, offline: Bool) {
        let journal = library.journal
        // What fails for them stays theirs once someone else practices.
        let problems = library.problems.owned(by: person.map(LibraryProblems.Owner.init))
        self.person = person
        today = TodayModel(journal: journal, problems: problems)
        self.journal = JournalModel(journal: journal, problems: problems)
        progress = ProgressModel(journal: journal, problems: problems)
        learn = LearnModel(journal: journal, problems: problems, silent: offline)
        quiz = QuizModel(journal: journal, problems: problems, silent: offline)
        setlists = SetlistsModel(journal: journal, problems: problems)
        songStatus = SongStatusModel(journal: journal, problems: problems)
        reportSharing = ReportSharing(for: person)
    }

    /// Reads what the window shows of the person beside its screens, which
    /// read their own as they open: the songs' groups in the sidebar and
    /// the setlists the File menu adds to.
    func read() {
        songStatus.refresh(for: person)
        setlists.refresh(for: person)
    }
}

extension LibraryProblems.Owner {
    /// `person`, whose work it is.
    init(_ person: Person) {
        self.init(id: person.id, name: person.name)
    }
}
