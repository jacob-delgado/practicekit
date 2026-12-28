import Accessibility
import AudioEngine
import Foundation
import Journal
import Library
import Observation
import Practice
import PracticeVocabulary

/// Who is practicing on this Mac, and who is practicing now: one for the
/// app, so every window and Settings practice as the same person. A switch
/// to someone else is one step over every window and app-wide part that
/// joined (``PersonSwitcher``), as logging out and in would be.
@MainActor
@Observable
final class PeopleModel {
    static let currentKey = "currentPersonID"

    /// Everyone who practices here. A change of who is posted as
    /// ``peopleChanged``: a player open for someone says whether anyone
    /// else practices here, and one added in Settings, or removed, changes
    /// that.
    private(set) var people: [Person] = [] {
        didSet {
            guard people.map(\.id) != oldValue.map(\.id) else { return }
            NotificationCenter.default.post(name: Self.peopleChanged, object: nil)
        }
    }
    /// The one writer of who's practicing.
    private let switcher = PersonSwitcher(practicing: nil)
    private let journal: Journal
    /// The takes of the people removed, deleted from every song with them,
    /// as the journal keeps them on record.
    private let removedTakes: RemovedPeoplesTakes
    private let problems: LibraryProblems
    /// Where the person practicing is remembered across launches.
    private let defaults: UserDefaults
    /// The problems' part in the switch, kept as the switch holds it
    /// weakly. Not the people model itself: its ``hold`` is every
    /// window's, and a part's is its own session's.
    private let problemsPart: ProblemsPart

    /// The people of `journal`, whose reads and saves that fail `problems`
    /// says, remembering who is practicing in `defaults`: the app's
    /// settings, a UI test's or a preview's own (``AppSettings/store``).
    /// The takes of those removed go with them, from `removedTakes`'
    /// library, and any of theirs left are deleted as it opens.
    init(
        journal: Journal, removedTakes: RemovedPeoplesTakes, problems: LibraryProblems,
        defaults: UserDefaults = AppSettings.store
    ) {
        self.journal = journal
        self.removedTakes = removedTakes
        self.problems = problems
        self.defaults = defaults
        problemsPart = ProblemsPart(problems: problems)
        // First, so whose failures are said changes before any part builds.
        switcher.join(problemsPart)
        load()
    }

    /// Who's practicing, nil while nobody is: the people couldn't be read.
    var current: Person? { switcher.person }

    /// `part` takes part in every switch from now on, until it leaves or
    /// goes, built for whoever practices now as it joins.
    func join(_ part: some PersonSwitchParticipant) {
        switcher.join(part)
    }

    /// `part` takes no more part in a switch.
    func leave(_ part: some PersonSwitchParticipant) {
        switcher.leave(part)
    }

    /// What the person practicing lets PracticeKit look up online: nothing
    /// until they're asked.
    var currentLookups: OnlineLookups {
        current?.onlineLookups ?? OnlineLookups()
    }

    /// Switches to `person`, remembered across launches, and says so to
    /// VoiceOver, as every window's screens change at once; not while a
    /// session holds who's practicing, when nothing waits to switch later,
    /// as the person menu says.
    func choose(_ person: Person) {
        guard switchTo(person) else { return }
        // Said as the switch ends, before the problems banner says again
        // what failed for anyone else, once it redraws.
        AccessibilityNotification.Announcement("\(person.name) is practicing now.").post()
    }

    /// Switches to `person`, remembered across launches; whether it did.
    private func switchTo(_ person: Person) -> Bool {
        do {
            try switcher.choose(person)
            remember(person)
            return true
        } catch .alreadyPracticing {
            // Choosing whoever practices changes nothing, as it should.
        } catch .heldBySession {
            // A session began as the person menu was open: it says so now,
            // and who's practicing stays.
        } catch {
            // Not their name: the log is public, and the refusal says enough.
            Mistake.report("Choosing someone to practice was refused: \(error)")
        }
        return false
    }

    private func remember(_ person: Person) {
        defaults.set(person.id.uuidString, forKey: Self.currentKey)
    }

    /// How a session open in any window, its summary included, holds
    /// who's practicing: switching waits until it closes.
    var hold: SessionHold? { switcher.hold }

    /// What's left to do before someone else can be chosen, as a sentence;
    /// nil when nothing holds who's practicing.
    var whyHeld: String? {
        let whose = current.map { "\($0.name)'s session" } ?? "The session"
        switch hold {
        case .running:
            return "\(whose) is on. Stop it and close its summary, then choose someone else."
        case .summaryShowing:
            return "\(whose) is over. Click Done on its summary, then choose someone else."
        case nil:
            return nil
        }
    }

    /// Brings forward the window whose session holds who's practicing.
    func showSession() {
        switcher.showSession()
    }

    /// Adds a person and switches to them. While a session is open they
    /// are only added, for the person menu once it's over, as
    /// ``addingNote(for:)`` says where they're added.
    func add(name: String, role: Person.Role) {
        let name = name.trimmingCharacters(in: .whitespaces)
        problems.attempt(.couldNot("add \(name)")) { [self] in
            let person = try journal.addPerson(named: name, role: role)
            load()
            if hold == nil { choose(person) }
        }
    }

    /// What adding `name` does while a session is open, said where they're
    /// added: nil when no session is.
    func addingNote(for name: String) -> String? {
        guard hold != nil, let current else { return nil }
        let name = name.trimmingCharacters(in: .whitespaces)
        let added = name.isEmpty ? "the person you add" : name
        return "\(current.name)'s session is on, so \(added) won't be chosen yet. "
            + "Choose them from the person menu once it's over."
    }

    /// Changes `person`'s name and role.
    func update(_ person: Person, name: String, role: Person.Role) {
        let name = name.trimmingCharacters(in: .whitespaces)
        let theirs = problems.owned(by: LibraryProblems.Owner(person))
        theirs.attempt(.notSaved("the change to your name and role", of: person.id)) { [self] in
            try journal.update(person, name: name, role: role)
            problems.personRenamed(LibraryProblems.Owner(person))
        }
    }

    /// Keeps the choice of the person practicing, if anyone is.
    func setCurrentLookups(_ choice: OnlineLookups) {
        if let current { setLookups(choice, for: current) }
    }

    /// Keeps `person`'s choice of what to look up online; nothing for
    /// someone removed, whose choices went with them.
    func setLookups(_ choice: OnlineLookups, for person: Person) {
        guard people.contains(where: { $0.id == person.id }) else { return }
        let date = Date.now
        let what = "your choice of what to look up online"
        let theirs = problems.owned(by: LibraryProblems.Owner(person))
        theirs.attempt(.notSaved(what, of: person.id)) { [self] in
            try journal.setOnlineLookups(choice, for: person, at: date)
        }
    }

    /// Removes `person` and everything that is theirs, their takes of
    /// every song too: they're gone from the people at once, and what is
    /// theirs is deleted in the background. The last person stays; removing the one practicing
    /// switches to the first left first: their sessions end, so there is
    /// no one to wait for, and everything of theirs stops, saves and
    /// closes before they go. Try Again does the same, so it never removes
    /// someone chosen again since.
    func remove(_ person: Person) {
        guard people.count > 1 else { return }
        let id = person.id
        problems.attempt(.couldNot("remove \(person.name)")) { [self] in
            let next = people.first { $0.id != id }
            try switcher.remove(person, handingOverTo: next, choosing: choose) {
                try beginRemoving(person)
            }
        }
    }

    /// Begins removing `person`, once nothing of theirs runs, as of now,
    /// once a take of theirs being recorded has stopped: in the journal,
    /// which keeps them on record from that write on, so no removal leaves
    /// takes no record names, and gone from the list; what is theirs is
    /// deleted in the background.
    private func beginRemoving(_ person: Person) throws {
        let id = person.id
        try journal.beginRemoving(person)
        problems.personRemoved(id)
        forgetSettings(of: id)
        // Gone from the list as soon as the removal is saved, so a read
        // of the people that fails next can't list or choose them.
        people.removeAll { $0.id == id }
        load()
        for removed in try journal.removedPeople() where removed.id == id {
            deleteTakes(of: removed)
        }
        continueRemovals()
    }

    /// Deletes, in the background, what is left of everyone being removed,
    /// and then them: as a removal begins, and as each journal opens, for
    /// a removal the last one left unfinished. Try Again carries on.
    func continueRemovals() {
        Task { [weak self] in await self?.continueRemovalsNow() }
    }

    private func continueRemovalsNow() async {
        let carryOn: @MainActor () -> Void = { [weak self] in self?.continueRemovals() }
        let problem = LibraryProblems.Problem.notDeleted(
            fromJournal: "the practice of people who were removed")
        await problems.attempt(problem, beginAgain: carryOn) { [journal] in
            try await journal.continueRemoval()
        }
    }

    /// Deletes the takes of everyone removed, as the journal keeps them on
    /// record, as the people are first read: each time the library opens,
    /// so any of theirs left (a song dragged back from the Trash, a take
    /// saved after they went) go too.
    private func deleteRemovedPeoplesTakes() {
        let problem = LibraryProblems.Problem.notDeleted(
            "the recorded takes of people who were removed")
        problems.attempt(problem) { [self] in
            beginDeleting(try journal.removedPeople())
        }
    }

    /// Deletes the takes of `removed`, up to when the journal says they
    /// went. Try Again does the same.
    private func deleteTakes(of removed: RemovedPersonFacts) {
        problems.attempt(Self.takesNotDeleted(of: removed)) { [self] in
            beginDeleting(try journal.removedPeople().filter { $0.id == removed.id })
        }
    }

    /// Begins deleting the takes of everyone `removed` from every song,
    /// away from the main actor, reading the songs once for them all. What
    /// couldn't be deleted is said, each person's on its own, Try Again
    /// deleting it again as ``deleteTakes(of:)`` does, as the library's
    /// next opening does too; the name of each whose takes all went is
    /// forgotten.
    private func beginDeleting(_ removed: [RemovedPersonFacts]) {
        guard !removed.isEmpty else { return }
        let titles: [SongID: String]
        do {
            titles = try journal.songTitles()
        } catch {
            // The takes go all the same; a song whose takes couldn't be
            // deleted is said without its title.
            titles = [:]
        }
        Task { [weak self, removedTakes, problems] in
            let failures = await removedTakes.delete(removed, titles: titles)
            for person in removed {
                let deleteAgain: @MainActor () -> Void = { [weak self] in
                    self?.deleteTakes(of: person)
                }
                await problems.attempt(Self.takesNotDeleted(of: person), beginAgain: deleteAgain) {
                    if let failure = failures[person.id] { throw failure }
                }
            }
            self?.forgetNames(of: removed.filter { $0.name != nil && failures[$0.id] == nil })
        }
    }

    /// Forgets the names of `removed`, every take of theirs deleted: the
    /// journal keeps a name only to say whose takes couldn't be.
    private func forgetNames(of removed: [RemovedPersonFacts]) {
        guard !removed.isEmpty else { return }
        let problem = LibraryProblems.Problem.notDeleted(
            fromJournal: "the names of people who were removed")
        problems.attempt(problem) { [journal] in
            for person in removed { try journal.forgetName(ofRemoved: person.id) }
        }
    }

    /// `removed`'s takes couldn't be deleted: their own problem, by their
    /// ID, apart from anyone else's of the same name.
    private static func takesNotDeleted(of removed: RemovedPersonFacts) -> LibraryProblems.Problem {
        let takes = removed.name.map { "\($0)'s recordings" }
        return .notDeleted(takes ?? "a removed person's recordings", of: removed.id)
    }

    /// The IDs of the people.
    var everyone: Set<UUID> { Set(people.map(\.id)) }

    /// How many takes `person` recorded, which go with them if they're
    /// removed: those the journal keeps, of every song; nil when it
    /// couldn't read them.
    func takesRecorded(by person: Person) -> Int? {
        do {
            return try journal.takeCount(recordedBy: person)
        } catch {
            // Said as takes uncounted, not as none.
            return nil
        }
    }

    /// Who's practicing and everyone among the people, whose the takes a
    /// song moved to the Trash takes with it are.
    var takeOwners: SongRemoval.People {
        SongRemoval.People(practicing: current?.id, everyone: everyone)
    }

    /// Forgets what the app's settings keep for the person `id`, removed:
    /// their rigs, pedals, a second sitting waiting and Keys or Modes.
    private func forgetSettings(of id: UUID) {
        RigStore(defaults: defaults).forget(id)
        PedalsModel.forget(id, in: defaults)
        SecondSittings(defaults: defaults).forget(id)
        TheoryViewChoices(defaults: defaults).forget(id)
    }

    /// Reads the people again after the journal changed without this
    /// model: a reply taken in.
    func reload() {
        load()
    }

    /// Reads the people, and what each lets PracticeKit look up online. A
    /// journal that didn't open has said so already. Once they are first
    /// read, as the library opens or by Try Again, the takes of those
    /// removed before are deleted, if any are left.
    private func load() {
        problems.attempt(.peopleNotRead) { [self] in
            let isFirstRead = people.isEmpty
            try load(from: journal)
            if isFirstRead { deleteRemovedPeoplesTakes() }
        }
    }

    private func load(from journal: Journal) throws {
        let everyone = try journal.peopleAddingFirst(named: Self.firstName())
        people = everyone
        problems.peopleRead(Set(everyone.map(\.id)))
        // Who's practicing stays while they're here; the one remembered
        // from the last launch only when nobody is yet.
        guard !everyone.contains(where: { $0.id == current?.id }) else { return }
        let saved = defaults.string(forKey: Self.currentKey)
        // Not said to VoiceOver: nobody chose them.
        if let next = everyone.first(where: { $0.id.uuidString == saved }) ?? everyone.first {
            _ = switchTo(next)
        }
    }

    /// Posted as the people read differ from those read before: someone
    /// added or removed.
    static let peopleChanged = Notification.Name("PracticeKitPeopleChanged")

    /// The Mac user's first name, for the first profile.
    static func firstName() -> String {
        NSFullUserName().split(separator: " ").first.map(String.init) ?? "Me"
    }
}

/// The library's problems' part in a switch: as everything is built for
/// the one chosen, what failed for anyone else is said with their name,
/// and a read that failed for them goes.
@MainActor
private final class ProblemsPart: PersonSwitchParticipant {
    private let problems: LibraryProblems

    init(problems: LibraryProblems) {
        self.problems = problems
    }

    func take(_ stage: PersonSwitch.Stage, toward person: Person?) {
        guard stage == .building else { return }
        problems.personSwitched(to: person.map(LibraryProblems.Owner.init))
    }
}

/// People as previews show them.
extension PeopleModel {
    /// The people of a journal kept in memory, `names` in order, each a
    /// `role`, the first practicing, held there by a session as `held`;
    /// those not added said in its problems. Who practices is kept in the
    /// previews' settings, apart from the app's.
    static func preview(
        _ names: [String] = ["Sam"], role: Person.Role = .student, held: SessionHold? = nil
    ) -> PeopleModel {
        let problems = LibraryProblems()
        let journal = PreviewLibrary.inMemoryJournal()
        problems.attempt(.notSaved("the preview's people")) {
            for name in names { _ = try journal.addPerson(named: name, role: role) }
        }
        let people = PeopleModel(
            journal: journal, removedTakes: PreviewLibrary.removedTakes, problems: problems,
            defaults: .previews)
        if let held { people.join(PreviewSession.holding(held)) }
        return people
    }
}

/// A session open in a window only previews have, holding who's practicing.
@MainActor
private final class PreviewSession: PersonSwitchParticipant {
    /// A session running and one whose summary shows, each kept for as
    /// long as the previews run: a part takes part only while something
    /// else keeps it.
    private static let running = PreviewSession(hold: .running)
    private static let summaryShowing = PreviewSession(hold: .summaryShowing)

    let hold: SessionHold?

    private init(hold: SessionHold) {
        self.hold = hold
    }

    /// The session holding who's practicing as `hold`.
    static func holding(_ hold: SessionHold) -> PreviewSession {
        hold == .running ? running : summaryShowing
    }

    func take(_ stage: PersonSwitch.Stage, toward person: Person?) {}
}
