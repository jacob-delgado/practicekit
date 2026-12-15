import AppKit
import AudioEngine
import Library
import Pipeline
import Reports

/// What Quit does before the app goes (``AppDelegate``): it saves every
/// window's work that waits and asks before it loses anything, then ends
/// what quitting ends and asks again if that lost anything. A save that
/// fails is asked about rather than lost without a word, a take still
/// being saved is waited for or given up only when the person says, and
/// Cancel at the first question leaves a session running and a take
/// recording. Choosing another library takes the same steps, as the
/// other library's notice starts afresh (``StorageModel/choose(_:)``).
@MainActor
final class QuitSaves {
    /// The app's one, which every window joins.
    static let shared = QuitSaves()

    private var windows: [Weak<WindowModels>] = []
    private var reviews: [Weak<ReviewModel>] = []
    /// The review windows closed with a reply that couldn't be kept,
    /// held so Quit asks about it again.
    private var closedReviews: [ReviewModel] = []
    private var imports: [Weak<ImportModel>] = []
    private var exports: [Weak<ExportModel>] = []
    /// The takes quitting ended, each saved off the main actor, then its
    /// failure said on it: awaited once every take is saved.
    private var takesEnded: [Task<Void, Never>] = []

    private struct Weak<Part: AnyObject> {
        weak var part: Part?
    }

    private init() {}

    /// `window` takes part in Quit while it is open.
    func join(_ window: WindowModels) {
        windows.removeAll { $0.part == nil }
        windows.append(Weak(part: window))
    }

    /// A window's `imports` and `exports` take part in Quit while it is
    /// open: songs still importing, and an export making mixes, are asked
    /// about.
    func join(imports: ImportModel, exports: ExportModel) {
        self.imports.removeAll { $0.part == nil || $0.part === imports }
        self.imports.append(Weak(part: imports))
        self.exports.removeAll { $0.part == nil || $0.part === exports }
        self.exports.append(Weak(part: exports))
    }

    /// `review`, a review window's reply, takes part in Quit while its
    /// window is open.
    func join(_ review: ReviewModel) {
        reviews.removeAll { $0.part == nil || $0.part === review }
        reviews.append(Weak(part: review))
    }

    /// `review`'s window closed: held for Quit to ask about again while
    /// its reply couldn't be kept, as the window's own question was
    /// answered Close Anyway, or the keeping failed as it closed.
    func closed(_ review: ReviewModel) {
        guard review.lostAtQuit != nil, !closedReviews.contains(where: { $0 === review }) else {
            return
        }
        closedReviews.append(review)
    }

    /// Saves everything, asking before losing anything, failed saves in
    /// `library`'s problems among it; returns whether to quit.
    func mayQuit(library: OpenLibrary) async -> Bool {
        saveWhatWaits()
        guard case .quit(let accepted) = await ask(library, accepting: nil) else { return false }
        endWhatQuittingEnds()
        return await ask(library, accepting: accepted) != .stay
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
        for window in windows.compactMap(\.part) { window.saveForQuit() }
        for review in reviews.compactMap(\.part) { review.keepWhatWaits() }
    }

    /// Ends what quitting ends, saving it: a take being recorded, the
    /// playing, a session, a quiz left part-way. Takes are saved off the
    /// main actor (``takesSaved()``).
    func endWhatQuittingEnds() {
        takesEnded += windows.compactMap(\.part).compactMap { $0.endForQuit() }
    }

    /// Waits a while for every take being saved, then for each take
    /// quitting ended to say its failure; returns whether all were saved.
    func takesSaved() async -> Bool {
        guard await TakeSaves.allSaved() else { return false }
        for take in takesEnded { await take.value }
        takesEnded = []
        return true
    }

    /// Quit's answer to what it would lose.
    private enum Answer: Equatable {
        /// Quit, losing what `accepting` names, if anything.
        case quit(accepting: QuitQuestion)
        case stay
    }

    /// Tries again what failed, then asks about what would still be lost,
    /// unless it is what the person `accepting` losing already, which
    /// they did before quitting ended what it ends.
    private func ask(_ library: OpenLibrary, accepting accepted: QuitQuestion?) async -> Answer {
        while true {
            var question = await tryAgain(library)
            if var accepted {
                // The work going on was asked about already, and accepted.
                question.songsImporting = accepted.songsImporting
                question.songsWaiting = accepted.songsWaiting
                question.isExporting = accepted.isExporting
                question.hasEndedWhatQuittingEnds = true
                accepted.hasEndedWhatQuittingEnds = true
                if question == accepted { return .quit(accepting: question) }
            }
            guard !question.isEmpty else { return .quit(accepting: question) }
            switch question.ask() {
            case .tryAgain: continue
            case .quitAnyway: return .quit(accepting: question)
            case .stay: return .stay
            }
        }
    }

    /// Waits a while for takes being saved, then tries every failed save
    /// again, and every reply sent but not kept, once the library's drive
    /// answers: a save tried on a drive that hangs would hang the app.
    /// The saves run here, on the main actor, where the models they save
    /// live; only the drive's answer is waited for off it. Returns what
    /// would still be lost, the work going on among it.
    private func tryAgain(_ library: OpenLibrary) async -> QuitQuestion {
        let takesSaved = await takesSaved()
        let problems = library.problems
        let open =
            reviews.compactMap(\.part)
            + closedReviews.filter { closed in !reviews.contains { $0.part === closed } }
        let notKept = open.filter(\.isNotKept)
        let drive = library.location.folder
        let isRetried = problems.wouldLoseSaves || !notKept.isEmpty
        let driveAnswers = isRetried ? await LibraryDrive.answers(at: drive) : true
        if isRetried, driveAnswers {
            _ = problems.saveBeforeLeaving()
            for review in notKept { review.retry() }
        }
        let songs = songsToImport()
        return QuitQuestion(
            notSaved: problems.lost(by: .quitting),
            keptUntilLeft: problems.keptUntilLeft(by: .quitting),
            isSavingATake: !takesSaved,
            replies: open.compactMap(\.lostAtQuit),
            songsImporting: songs.importing,
            songsWaiting: songs.waiting,
            isExporting: exports.compactMap(\.part).contains { exports in
                if case .exporting = exports.run.mode { true } else { false }
            },
            // A drive that doesn't answer may not have kept what was
            // written to it.
            everythingElseIsSaved: driveAnswers)
    }

    /// The songs still to import, by name: those importing, or waiting
    /// their turn, and those waiting for a separator that isn't coming.
    /// One stopping was stopped already, and a window closed imports
    /// nothing more, though its model may stay.
    private func songsToImport() -> (importing: [String], waiting: [String]) {
        var importing: [String] = []
        var waiting: [String] = []
        for imports in imports.compactMap(\.part) where !imports.isClosed {
            let separatorComes = Self.comes(imports.separation.state)
            for item in imports.queue.items {
                // Named as the import list names it.
                let name = item.file.deletingPathExtension().lastPathComponent
                switch item.status {
                case .importing: importing.append(name)
                case .waiting:
                    if separatorComes { importing.append(name) } else { waiting.append(name) }
                case .stopping, .imported, .partlyImported, .alreadyInLibrary, .stopped, .failed:
                    break
                }
            }
        }
        return (importing, waiting)
    }

    /// Whether the separator comes for songs waiting for it: there, or on
    /// its way. Its download put off, paused or failed, they only wait.
    private static func comes(_ separator: SeparationModel.State) -> Bool {
        switch separator {
        case .checking, .downloading, .ready, .verifying: true
        case .missing, .paused, .wontStart, .downloadFailed, .noFolder: false
        }
    }
}

extension ReviewModel {
    /// Whether a reply sent, or the reply as written, couldn't be kept on
    /// this Mac, which trying again may keep.
    fileprivate var isNotKept: Bool {
        if case .notKept = draftProblem { return true }
        return writtenCopy == .notKept
    }
}
