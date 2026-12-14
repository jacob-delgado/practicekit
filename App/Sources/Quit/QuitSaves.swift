import AppKit
import Library
import Pipeline
import Reports

/// What Quit does before the app goes (``AppDelegate``): it saves every
/// window's work that waits and asks before it loses anything, then ends
/// what quitting ends and asks again if that failed. A save that fails is
/// asked about rather than lost without a word, and Cancel at the first
/// question leaves a session running and a take recording.
@MainActor
final class QuitSaves {
    /// The app's one, which every window joins.
    static let shared = QuitSaves()

    private var windows: [Weak<WindowModels>] = []
    private var reviews: [Weak<ReviewModel>] = []
    private var imports: [Weak<ImportModel>] = []
    private var exports: [Weak<ExportModel>] = []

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

    /// Saves everything, asking before losing anything, failed saves in
    /// `problems` among it; returns whether to quit.
    func mayQuit(library problems: LibraryProblems) async -> Bool {
        await saveWhatWaits()
        guard case .quit(let accepted) = ask(problems, accepting: nil) else { return false }
        await endWhatQuittingEnds()
        return ask(problems, accepting: accepted) != .stay
    }

    /// Saves what waits to be saved, changing nothing the person sees, as
    /// Quit may yet be cancelled: a change waiting its half second, and
    /// takes still being saved off the main actor, for at most a while.
    func saveWhatWaits() async {
        for window in windows.compactMap(\.part) { window.saveForQuit() }
        _ = await TakeSaves.allSaved()
    }

    /// Ends what quitting ends, saving it: a take being recorded, the
    /// playing, a session, a quiz left part-way. Takes are saved off the
    /// main actor, waited for a while at most; one that fails is said in
    /// the window's notice, to be asked about.
    func endWhatQuittingEnds() async {
        let takes = windows.compactMap(\.part).compactMap { $0.endForQuit() }
        // Only once saved: each take then has just its failure left to
        // say, on the main actor.
        guard await TakeSaves.allSaved() else { return }
        for take in takes { await take.value }
    }

    /// Quit's answer to what it would lose.
    private enum Answer: Equatable {
        /// Quit, losing what `accepting` names, if anything.
        case quit(accepting: QuitQuestion)
        case stay
    }

    /// Tries again what failed, then asks about what would still be lost,
    /// unless it is what the person `accepting` losing already.
    private func ask(_ problems: LibraryProblems, accepting accepted: QuitQuestion?) -> Answer {
        while true {
            var question = tryAgain(problems)
            if let accepted {
                // The work going on was asked about already, and accepted.
                question.songsImporting = accepted.songsImporting
                question.isExporting = accepted.isExporting
            }
            guard !question.isEmpty, question != accepted else { return .quit(accepting: question) }
            switch question.ask() {
            case .tryAgain: continue
            case .quitAnyway: return .quit(accepting: question)
            case .stay: return .stay
            }
        }
    }

    /// Tries every failed save again, and every reply sent but not kept;
    /// returns what would still be lost, the work going on among it.
    private func tryAgain(_ problems: LibraryProblems) -> QuitQuestion {
        if problems.wouldLoseSaves { _ = problems.saveBeforeLeaving() }
        let open = reviews.compactMap(\.part)
        for review in open {
            if case .notKept = review.draftProblem { review.retry() }
        }
        return QuitQuestion(
            notSaved: problems.lost(by: .quitting),
            replies: open.compactMap(\.lostAtQuit),
            repliesNotKept: open.contains { review in
                if case .notKept = review.draftProblem { true } else { false }
            },
            songsImporting: imports.compactMap(\.part).reduce(0) {
                $0 + Self.stillToImport(in: $1)
            },
            isExporting: exports.compactMap(\.part).contains { exports in
                if case .exporting = exports.run.mode { true } else { false }
            })
    }

    /// The songs `imports` has still to import: importing, or waiting to.
    /// One stopping was stopped already.
    private static func stillToImport(in imports: ImportModel) -> Int {
        imports.queue.items.count { item in
            switch item.status {
            case .waiting, .importing: true
            case .stopping, .imported, .partlyImported, .alreadyInLibrary, .stopped, .failed:
                false
            }
        }
    }
}
