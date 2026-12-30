import AppKit
import AudioEngine
import Journal
import Library
import Pipeline
import Reports

/// What Quit does before the app goes (``AppDelegate``): it saves every
/// window's work that waits and asks before it loses anything, then ends
/// what quitting ends and asks again if that lost anything. A save that
/// fails is asked about rather than lost without a word, a take still
/// being saved is waited for or given up only when the person says, a
/// loop's runs being marked as a section's are waited for, and
/// Cancel at the first question leaves a session running and a take
/// recording. Choosing another library takes the same steps, asking the
/// same question, as the other library's notice starts afresh
/// (``StorageModel/choose(_:)``). Observed only for its windows' exports
/// (``anExportWorks``).
@MainActor
@Observable
final class QuitSaves {
    /// The app's one, which every window joins.
    static let shared = QuitSaves()

    @ObservationIgnored private var windows: [Weak<WindowModels>] = []
    @ObservationIgnored private var reviews = ReviewsAtQuit()
    @ObservationIgnored private var imports: [Weak<ImportModel>] = []
    private var exports: [Weak<ExportModel>] = []
    /// The takes quitting ended, each saved off the main actor, then its
    /// failure said on it: awaited once every take is saved.
    @ObservationIgnored private var takesEnded: [Task<Void, Never>] = []
    /// Where take rows wait while the journal is closed, which quitting
    /// loses: the journal host's.
    @ObservationIgnored private weak var takeRows: TakeRows?
    /// Opens the journal, if it isn't, as the journal screen's Try Again
    /// does: the journal host's.
    @ObservationIgnored private var openJournal: (@MainActor () -> Void)?
    /// The preferences of whoever practices, whose slider still moving is
    /// saved first: the journal host's.
    @ObservationIgnored private weak var preferences: PreferencesModel?
    /// Waits for the open journal's long writes to end, as a loop's runs
    /// marked as a section's are, a span of days a write: the journal
    /// host's.
    @ObservationIgnored private var longWritesEnded: (@MainActor () async -> Void)?

    private struct Weak<Part: AnyObject> {
        weak var part: Part?
    }

    private init() {}

    /// The rows of takes waiting in `takeRows` for the journal are asked
    /// about at Quit, and written by Try Again once `openJournal` opens
    /// it.
    func join(_ takeRows: TakeRows, openJournal: @escaping @MainActor () -> Void) {
        self.takeRows = takeRows
        self.openJournal = openJournal
    }

    /// A change to `preferences` still moving is saved at Quit, for the
    /// person who made it.
    func join(_ preferences: PreferencesModel) {
        self.preferences = preferences
    }

    /// Leaving waits for `ended`, the open journal's long writes ending
    /// (``Journal/longWritesEnded()``), so it never leaves a loop's runs
    /// marked as a section's part-way, some days' the section's and the
    /// rest the loop's. The wait has no limit of its own, as it needs
    /// none: each write is a span of days sized to about 50 ms on the
    /// main actor, between which the marking only yields, and it ends
    /// its long write whether it finishes, fails or is cancelled, so the
    /// wait is the marking's own length, a few hundred milliseconds on a
    /// decade of a song; a drive that hangs holds the main actor anyway.
    func join(longWritesEnded ended: @escaping @MainActor () async -> Void) {
        longWritesEnded = ended
    }

    /// `window` takes part in Quit while it is open.
    func join(_ window: WindowModels) {
        windows.removeAll { $0.part == nil }
        windows.append(Weak(part: window))
    }

    /// A window's `imports` and `exports` take part in leaving while it
    /// is open: songs still importing are asked about, and an export
    /// making mixes, which choosing another library would stop. Quit
    /// never meets one, as the export's sheet refuses Quit while it
    /// works.
    func join(imports: ImportModel, exports: ExportModel) {
        self.imports.removeAll { $0.part == nil || $0.part === imports }
        self.imports.append(Weak(part: imports))
        self.exports.removeAll { $0.part == nil || $0.part === exports }
        self.exports.append(Weak(part: exports))
    }

    /// Whether any window's export, or a copy of its mixes, works, for
    /// every export sheet to refuse Quit by (``PresentsExport``). A Quit
    /// one sheet refuses still closes every sheet that doesn't, and the
    /// app is never asked, so ``mayQuit(library:)`` never brings back an
    /// export's end it closed.
    var anExportWorks: Bool {
        exports.contains { $0.part?.run.isWorking == true }
    }

    /// `review`, a review window's reply, takes part in Quit while its
    /// window is open (``ReviewsAtQuit/join(_:)``).
    func join(_ review: ReviewModel) { reviews.join(review) }

    /// `review`'s window closed: held for Quit to ask about again while
    /// its reply couldn't be kept (``ReviewsAtQuit/closed(_:)``).
    func closed(_ review: ReviewModel) { reviews.closed(review) }

    /// The file the review window showing `report` opened, if a window
    /// shows it (``ReviewsAtQuit/review(showing:)``).
    func reviewedFile(of report: UUID) -> URL? { reviews.review(showing: report)?.url }

    /// Saves everything, asking before quitting loses anything, failed
    /// saves in `library`'s problems among it; returns whether to quit.
    /// Quit cancelled brings back the export sheets SwiftUI closed as it
    /// began, as they were.
    func mayQuit(library: OpenLibrary) async -> Bool {
        let mayQuit = await mayLeave(.quitting, library: library)
        if !mayQuit {
            for export in exports.compactMap(\.part) { export.bringBack() }
        }
        return mayQuit
    }

    /// Saves everything, asking before `leaving` loses anything, failed
    /// saves in `library`'s problems among it: first as things are, then,
    /// once it has ended what it ends, again, about any more that lost
    /// (``LeavingQuestion/Phase``). Returns whether to leave.
    func mayLeave(_ leaving: LibraryProblems.Leaving, library: OpenLibrary) async -> Bool {
        saveWhatWaits()
        let first = await ask(leaving, in: .beforeEnding, library)
        guard case .leave(let accepted) = first else { return false }
        endWhatQuittingEnds()
        return await ask(leaving, in: .afterEnding(accepted: accepted), library) != .stay
    }

    /// What leaving the library would end in every window, each once: a
    /// session under way, a take being recorded (``WindowModels/goingOn``).
    var goingOn: [String] {
        windows.compactMap(\.part).flatMap(\.goingOn).reduce(into: []) { going, name in
            if !going.contains(name) { going.append(name) }
        }
    }

    /// Saves what waits to be saved, changing nothing the person sees, as
    /// Quit may yet be cancelled: a change waiting its half second.
    func saveWhatWaits() {
        preferences?.saveNow()
        for window in windows.compactMap(\.part) { window.saveForQuit() }
        for review in reviews.showing { review.keepWhatWaits() }
    }

    /// Ends what quitting ends, saving it: a take being recorded, the
    /// playing, a session, a quiz left part-way. Takes are saved off the
    /// main actor (``takesStillSaving()``).
    func endWhatQuittingEnds() {
        takesEnded += windows.compactMap(\.part).compactMap { $0.endForQuit() }
    }

    /// Waits a while for every take being saved, then for each take
    /// quitting ended to say its failure; returns those still being
    /// saved, by their saves' IDs, which one that then fails keeps: none
    /// when all were.
    func takesStillSaving() async -> Set<UUID> {
        let saving = await TakeSaves.stillSaving()
        guard saving.isEmpty else { return saving }
        for take in takesEnded { await take.value }
        takesEnded = []
        return []
    }

    /// The answer to what leaving would lose.
    private enum Answer: Equatable {
        /// Leave, losing what `accepting` names, if anything.
        case leave(accepting: LeavingQuestion)
        case stay
    }

    /// Tries again what failed, then asks about what `leaving` in `phase`
    /// would still lose, until nothing needs asking or the person answers.
    private func ask(
        _ leaving: LibraryProblems.Leaving, in phase: LeavingQuestion.Phase,
        _ library: OpenLibrary
    ) async -> Answer {
        while true {
            let question = await tryAgain(leaving, in: phase, library)
            guard question.needsAsking else { return .leave(accepting: question) }
            switch question.ask() {
            case .tryAgain: continue
            case .leave: return .leave(accepting: question)
            case .stay: return .stay
            }
        }
    }

    /// Waits for the journal's long writes, and a while for takes being
    /// saved, then tries every failed save again, every reply sent but
    /// not kept, and the rows of takes waiting, once the library's drive
    /// answers: a save tried on a drive that hangs would hang the app,
    /// and a row let go looks there for its take's sound. A long write
    /// begun again is waited for too.
    /// The saves run here, on the main actor, where the models they save
    /// live; only the drive's answer is waited for off it. Returns what
    /// `leaving` in `phase` would still lose, the work going on among it,
    /// and what it would end.
    private func tryAgain(
        _ leaving: LibraryProblems.Leaving, in phase: LeavingQuestion.Phase,
        _ library: OpenLibrary
    ) async -> LeavingQuestion {
        await longWritesEnded?()
        let takesSaving = await takesStillSaving()
        let problems = library.problems
        let open = reviews.all
        let notKept = open.filter(\.isNotKept)
        let drive = library.location.folder
        let takesWait = !(takeRows?.waiting.isEmpty ?? true)
        let isRetried = problems.wouldLoseSaves || !notKept.isEmpty || takesWait
        let looksInTheTrash = !(takeRows?.waitingForSongs.isEmpty ?? true)
        let driveAnswers =
            isRetried || looksInTheTrash ? await LibraryDrive.answers(at: drive) : true
        if isRetried, driveAnswers {
            _ = problems.saveBeforeLeaving()
            for review in notKept { review.retry() }
            listTakesWaiting(problems)
            // A long write begun again (a loop's runs marked) starts its
            // write as it is next run, after this turn.
            await Task.yield()
            await longWritesEnded?()
        }
        let songs = songsToImport()
        let takesInTheTrash = await takesWaitingForSongsInTheTrash(lookingIfAnswers: driveAnswers)
        return LeavingQuestion(
            leaving,
            notSaved: problems.lost(by: leaving),
            takesSaving: takesSaving,
            takesWaiting: Self.songs(of: takeRows?.waiting ?? []),
            takesWaitingForSongs: Self.songs(of: takesInTheTrash),
            replies: open.compactMap(\.lostAtQuitByReply),
            songsImporting: songs.importing,
            songsWaiting: songs.waiting,
            // One running is said over one stopping, as it loses more.
            export: exports.compactMap(\.part).compactMap(\.run.makingMixes).max(),
            goingOn: goingOn,
            // A drive that doesn't answer may not have kept what was
            // written to it.
            everythingElseIsSaved: driveAnswers,
            phase: phase)
    }

    /// The takes waiting for songs the Trash still holds, which Put Back
    /// can still list, as the library's drive answers: on one that
    /// doesn't (`answers` false), every take waiting for its song, as
    /// looking in its Trash would hang, and nothing says the songs are
    /// gone.
    private func takesWaitingForSongsInTheTrash(
        lookingIfAnswers answers: Bool
    ) async
        -> [SavedTake]
    {
        guard let takeRows else { return [] }
        guard answers else { return takeRows.waitingForSongs }
        do {
            return try await takeRows.waitingForSongsStillInTheTrash()
        } catch {
            // The journal couldn't say where their songs went: asked
            // about, as nothing says the songs are gone.
            return takeRows.waitingForSongs
        }
    }

    /// The title of the song each of `takes` was recorded along with, by
    /// take ID.
    private static func songs(of takes: [SavedTake]) -> [UUID: String] {
        Dictionary(
            takes.map { ($0.facts.id, $0.songName) }, uniquingKeysWith: { first, _ in first })
    }

    /// Opens the journal, if it isn't, and writes the rows of takes
    /// waiting for it, saying in the notice any it let go, as the window
    /// does once it shows the journal.
    private func listTakesWaiting(_ problems: LibraryProblems) {
        guard let takeRows, !takeRows.waiting.isEmpty else { return }
        openJournal?()
        if let unlisted = takeRows.writeWaiting() {
            problems.tell(unlisted.sentence, showing: unlisted.sounds)
        }
    }

    /// The songs still to import, by name: those importing or saving
    /// their artwork, or waiting their turn, and those waiting for a
    /// separator that isn't coming.
    /// One stopping was stopped already, and a window closed imports
    /// nothing more, though its model may stay.
    private func songsToImport() -> (importing: [String], waiting: [String]) {
        var importing: [String] = []
        var waiting: [String] = []
        for imports in imports.compactMap(\.part) where !imports.isClosed {
            let separatorComes = imports.separation.state.isComing
            for item in imports.queue.items {
                // Named as the import list names it.
                let name = item.file.deletingPathExtension().lastPathComponent
                switch item.status {
                // Saving its artwork may wait its turn behind another
                // window's save of the song, which Quit would drop.
                case .importing, .savingArtwork: importing.append(name)
                case .waiting:
                    if separatorComes { importing.append(name) } else { waiting.append(name) }
                case .stopping, .imported, .partlyImported, .alreadyInLibrary, .stopped, .failed:
                    break
                }
            }
        }
        return (importing, waiting)
    }
}

extension ReviewModel {
    /// What quitting now would lose of the reply, known by the reply it
    /// is, to its report by its reviewer, whatever of it is lost: another
    /// reviewer's reply to the report is another; nil with nothing to
    /// lose.
    fileprivate var lostAtQuitByReply: LeavingQuestion.Lost? {
        guard let lost = lostAtQuit, let reply = replyID else { return nil }
        return LeavingQuestion.Lost(lost, ids: [reply.uuid])
    }

    /// Whether a reply sent, or the reply as written, couldn't be kept on
    /// this Mac, which trying again may keep.
    fileprivate var isNotKept: Bool {
        if case .notKept = sentProblem { return true }
        return writtenKeeping == .notKept
    }
}
