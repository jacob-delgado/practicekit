import Foundation
import PracticeVocabulary
import SwiftData

/// The practice journal: who practices here and what they did. Stored with
/// SwiftData in a folder of its own (``Storage``), apart from the songs it
/// talks about.
@MainActor
public final class Journal {
    /// Why the journal could not be used.
    public enum Failure: Error, Equatable {
        /// The last person cannot be removed: someone has to be practicing.
        case lastPerson
        /// The store refused the change as invalid. Nothing of it was kept,
        /// and the journal carries on.
        case notSaved
        /// A save failed, as on a full disk, and the journal closed: it
        /// writes nothing more, and only a journal opened afresh does.
        case closed
        /// A run from memory of a scale the person never started.
        case scaleNotStarted
        /// A row of someone being removed: nothing of theirs may be added
        /// or changed.
        case personBeingRemoved
        /// A song the journal has no record of, or one still importing:
        /// nothing is kept of a song it can't name.
        case songUnknown
        /// An import begun of a song the journal has a record of.
        case songKnown
        /// A song put back from the Trash that isn't in it.
        case songNotInTrash
        /// Chords found to keep over a song's chords a person changed,
        /// found or added: kept only once they say the draft may replace
        /// theirs.
        case chordsChanged
        /// A take added under the identity of one kept as another
        /// person's, or of another song: a take, whose identity names its
        /// sound, is one person's, over one song.
        case takeIdentityInUse
        /// A section the journal has no record of, or one of another song
        /// than the one it is named on: nothing is kept of a part it
        /// can't name.
        case sectionUnknown
        /// A tempo of another kind than what it is on plays: a song's share
        /// of full speed on a step or goal that plays no song, a
        /// metronome's tempo on one that plays a song, or a metronome's in
        /// a reviewer's suggestion, which proposes a tempo on a song alone.
        case wrongKindOfTempo
        /// A session already ended, ended again: it ends once, as it
        /// first did.
        case sessionEnded
        /// A quiz already ended, ended again: it ends once, as it first
        /// did.
        case quizEnded
        /// A write changed what a person's day summaries are folded from
        /// without folding them afresh: the journal's own mistake, which
        /// only a Debug build checks for. It names the day.
        case derivedFactsNotKept(String)
        /// A read of what is derived of a person's practice, while it is
        /// rebuilt for folds that changed since it was built
        /// (``Journal/rebuildDerivedFacts(for:sessionsASlice:between:progress:)``):
        /// it is read once the rebuild has written them afresh.
        case derivedFactsUpdating
    }

    /// The container, which a read of its own opens a context on.
    let container: ModelContainer
    /// The one context every write and read goes through: never the
    /// container's main context, and saved only by ``write(_:)``.
    let context: ModelContext
    private let beforeSaving: @MainActor () throws -> Void
    private var isClosed = false
    private var isWriting = false
    /// Whether ``continueRemoval()`` is running.
    var isContinuingRemoval = false
    /// The long reads in flight, each of one person's rows, which their
    /// removal cancels and waits out.
    var longReads: [LongRead] = []
    /// Those of them that write, which leaving waits for
    /// (``longWritesEnded()``).
    var longWrites: [LongRead] = []

    /// Called once the journal has closed, on the main actor's next turn,
    /// after the write that failed is over. Set by whoever holds the
    /// journal, to open it afresh.
    public var onClose: (@MainActor () -> Void)?

    /// Called after each saved write that changed a song's status,
    /// whatever changed it: a person setting it, or accepting a
    /// reviewer's suggestion. Set by whoever holds the journal, so every
    /// window shows the song where it now belongs, from this one place.
    /// Whoever hears it may read or write: a write of theirs comes after
    /// the one heard, and says only a status it changes itself.
    public var onSongStatusChange: (@MainActor () -> Void)?
    /// Whether the write under way changed a song's status.
    var changesAStatus = false
    /// Called after each saved write that listed songs again: put back
    /// from the Trash, or found in the library by a read, as a folder
    /// dragged back in Finder is. Set by whoever holds the journal; whoever
    /// hears it may write, as ``onSongStatusChange``'s hearer may.
    public var onSongsBack: (@MainActor (Set<SongID>) -> Void)?
    /// The songs the write under way listed again.
    var songsBack: Set<SongID> = []
    /// The songs a read found in the Trash on a disk that keeps no date
    /// of the move, noted there as found (``TrashedSong/Arrival/found``):
    /// kept only while the journal is open, as the store keeps no more of
    /// a song than its state and when it last changed.
    var songsFoundInTrash: Set<SongID> = []
    /// Called once each save is kept, when set: tests check after every
    /// save the rules that walk a history (``walkingInvariantViolations()``).
    @_spi(JournalInvariants) public var afterSaving: (@MainActor () -> Void)?

    /// The journal kept as `storage` says, as it stands `now`: its record
    /// of changes made over a week before is let go. `beforeSaving` runs
    /// before each save; a test passes one that throws, as a full disk
    /// would make the save throw, and the journal closes.
    public convenience init(
        storage: Storage, beforeSaving: @escaping @MainActor () throws -> Void = {},
        now: Date = .now
    ) throws(OpenFailure) {
        self.init(container: try Self.container(for: storage, at: now), beforeSaving: beforeSaving)
        if case .folder = storage { trimHistory(before: now - Self.historyKept) }
    }

    /// The journal in `container`.
    init(container: ModelContainer, beforeSaving: @escaping @MainActor () throws -> Void) {
        self.beforeSaving = beforeSaving
        self.container = container
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    /// How long SwiftData's record of changes is kept.
    private static let historyKept: TimeInterval = 7 * 86_400

    /// A context of its own for a read of many rows, so none of them
    /// stays in the writing context for every save after it to pay for:
    /// autosave off, and never saved, its whole conflict plan (the
    /// Journal guide, *Writes and reads*). Its reads return values.
    func readingContext() -> ModelContext {
        let reading = ModelContext(container)
        reading.autosaveEnabled = false
        return reading
    }

    /// Everyone, in the order they were added, but anyone being removed.
    public func people() throws -> [Person] {
        let removed = try idsOfPeopleRemoved()
        return try context.fetch(
            FetchDescriptor<Person>(
                predicate: #Predicate { !removed.contains($0.id) },
                sortBy: [SortDescriptor(\.createdAt)]))
    }

    /// Adds a person, giving them the next avatar color. Nothing of theirs
    /// is derived yet, so what is derived is current from the start.
    @discardableResult
    public func addPerson(named name: String, role: Person.Role) throws -> Person {
        return try write {
            let count = try context.fetchCount(FetchDescriptor<Person>())
            let person = Person(
                name: name, role: role, color: Person.colors[count % Person.colors.count])
            person.derivedFactsFingerprint = Self.derivedFactsFingerprint
            context.insert(person)
            return person
        }
    }

    /// The people, adding one called `name` first if there is nobody yet.
    public func peopleAddingFirst(named name: String) throws -> [Person] {
        let everyone = try people()
        guard everyone.isEmpty else { return everyone }
        return [try addPerson(named: name, role: .student)]
    }

    /// Changes `person`'s name and role.
    public func update(_ person: Person, name: String, role: Person.Role) throws {
        try write {
            person.name = name
            person.role = role
        }
    }

    /// Does `work` and saves what it changed, all of it or none. A throw
    /// from `work` undoes its changes and is rethrown; a save the store
    /// refuses as invalid is undone and throws ``Failure/notSaved``. Any
    /// other failed save closes the journal (``Failure/closed``): a context
    /// whose save failed on a full disk saves what it undid once there is
    /// room again, so it is never saved again. A write never calls another.
    func write<Result>(_ work: () throws -> Result) throws -> Result {
        guard !isClosed else { throw Failure.closed }
        assert(!isWriting, "A journal write called another")
        defer {
            changesAStatus = false
            songsBack = []
        }
        let result = try saving(work)
        // Once the write is over, its flags cleared first: a write whoever
        // hears it makes is then a write of its own, after this one.
        let changedAStatus = changesAStatus
        let back = songsBack
        changesAStatus = false
        songsBack = []
        if changedAStatus { onSongStatusChange?() }
        if !back.isEmpty { onSongsBack?(back) }
        return result
    }

    /// Does `work` and saves it, as ``write(_:)`` says.
    private func saving<Result>(_ work: () throws -> Result) throws -> Result {
        isWriting = true
        defer { isWriting = false }
        let result: Result
        do {
            result = try work()
            try refuseRowsOfPeopleRemoved()
            #if DEBUG
                try checkDerivedFactsKept()
            #endif
        } catch {
            try rollBack()
            throw error
        }
        try save()
        return result
    }

    private func save() throws {
        guard context.hasChanges else { return }
        do {
            try beforeSaving()
            try context.save()
        } catch {
            try rollBack()
            if Self.isRefusedAsInvalid(error) { throw Failure.notSaved }
            close()
            throw Failure.closed
        }
        afterSaving?()
    }

    /// Undoes the write under way, then fetches the parent of each row it
    /// inserted or deleted (``ChildRow``), and each row it changed that
    /// holds such rows: on macOS 27.0.x the rollback leaves an inserted
    /// row in its parent's list in hand, where the next save that changes
    /// the parent would store it, and the fetch takes it out. The one way
    /// the journal rolls back. A fetch that throws,
    /// or one that leaves such a row there, as a build whose fetch mended
    /// nothing would, closes the journal (``Failure/closed``) rather than
    /// let a later save keep what was undone.
    private func rollBack() throws {
        let parents = Self.heldParents(ofRowsChangedIn: context)
        context.rollback()
        let mended: Bool
        do {
            mended = try parents.allSatisfy { try $0.mend(context) }
        } catch {
            close()
            throw Failure.closed
        }
        guard mended else {
            close()
            throw Failure.closed
        }
    }

    /// Whether the store refused a save as invalid, after which the
    /// context saves only what changes next: SwiftData's validation
    /// failure, as for a delete that leaves another row's required link
    /// empty, or one of Core Data's validation errors (1550–1679, read as
    /// the error's domain and code alone), as for a required value or
    /// link found empty as the save checks each row (1570).
    private static func isRefusedAsInvalid(_ error: any Error) -> Bool {
        if SwiftDataError.modelValidationFailure ~= error { return true }
        let error = error as NSError
        return error.domain == NSCocoaErrorDomain && (1_550...1_679).contains(error.code)
    }

    private func close() {
        isClosed = true
        // A task of its own, so whoever holds the journal hears it closed
        // once the write that failed, and its caller, are over.
        Task { [onClose] in onClose?() }
    }

    /// The people whose journals `viewer` may read: a teacher reads every
    /// student's; a student reads only their own.
    public func readableJournals(for viewer: Person) throws -> [Person] {
        guard viewer.role == .teacher else { return [viewer] }
        return try people().filter { $0.role == .student || $0.id == viewer.id }
    }
}
