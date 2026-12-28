import PracticeVocabulary

/// Where the coach of the session's step on now is, as a person sees it:
/// what its panel shows, and what Return and Delete do there
/// (``keys``). Worked out afresh from the run, never stored: the step's
/// ``RepCoach``, a review's ``RunThrough``, and what the scale step
/// awaits (``ScaleAwaits``), which the app's scale model knows. Their
/// transitions stay theirs, in ``SessionRun``.
public enum CoachStage: Equatable, Sendable {
    /// What the session's scale awaits, as the app's scale model knows
    /// it; only the scale step reads it.
    public enum ScaleAwaits: Equatable, Sendable {
        /// Its run from memory: a passed scale's check, or the first run
        /// of its review's minute or of a long day's recall.
        case runFromMemory
        /// No run, played freely after its run from memory: the rest of
        /// the review's minute, or a recall's phrases.
        case freePlay
        /// Runs, counted in a row: its gate's, or any other work on it.
        case runsInARow
    }

    /// What a review's run through waits for.
    public enum RunThroughWait: Equatable, Sendable {
        /// The run itself, still to be played.
        case run
        /// Whether the missed run kept going to the end.
        case ifItKeptGoing
        /// Where, among its song's `parts`, the missed run slipped.
        case whereItSlipped(among: [SongFocus.Part])
    }

    /// Which first run a step asks for alone.
    public enum FirstRun: Equatable, Sendable {
        /// The day's cold run: not one of the clean in a row, but a day
        /// toward playing the song alone once it holds full speed.
        case cold
        /// A first run after the day's cold run came earlier: warm, and
        /// the first of the count.
        case warm
    }

    /// What a review's loop over where its run slipped comes after.
    public enum SlipLoop: Equatable, Sendable {
        /// The run through, rated: the first loop.
        case runThrough
        /// The run once more, missed: looping it again.
        case onceMoreMissed
    }

    /// How a review's clean run went.
    public enum Reviewed: Equatable, Sendable {
        /// Clean through, the first time.
        case cleanThrough
        /// Clean once more, after the place it slipped held.
        case cleanOnceMore
    }

    /// What a step taking no more runs took.
    public enum Done: Equatable, Sendable {
        /// The day's cold run alone, played in this step or earlier.
        case coldRunAlone
        /// A review's run, clean through or clean once more.
        case reviewed(Reviewed)
    }

    /// The scale step's run from memory: one run, judged on its own,
    /// apart from the clean in a row.
    case scaleFromMemory
    /// The scale step played freely after its run from memory: the rest
    /// of its review's minute, or a long day's phrases. Nothing counted,
    /// so no run is marked.
    case freePlay
    /// A review's run through, waiting for its run or an answer about
    /// how it went.
    case runThrough(RunThroughWait)
    /// The step's first run, asked for alone.
    case firstRun(FirstRun)
    /// Counting clean runs in a row toward the step's pass.
    case counting
    /// A review's missed run: where it slipped, `slippedIn` when said,
    /// looped to clean in a row, after the run through or a missed run
    /// once more.
    case loopingTheSlip(slippedIn: SongFocus.Part?, after: SlipLoop)
    /// A review's slip held: the next run plays what the run through
    /// played, once more.
    case awaitingOnceMore(slippedIn: SongFocus.Part?)
    /// Taking no more runs.
    case done(Done)

    /// The stage of `run`'s step on now, the session's scale awaiting
    /// what `scale` says, which only the scale step reads.
    public init(of run: SessionRun, scale: ScaleAwaits) {
        switch (run.step.kind, scale) {
        case (.scale, .runFromMemory): self = .scaleFromMemory
        case (.scale, .freePlay): self = .freePlay
        default:
            self =
                run.runThrough.map { Self.review($0, coach: run.coach) }
                ?? Self.coach(at: run.coach.phase)
        }
    }

    /// A review's stage, by its run through and its `coach`: the run and
    /// the questions about it first, then the runs after it, which the
    /// run once more, when played, tells apart.
    private static func review(_ runThrough: RunThrough, coach: RepCoach) -> CoachStage {
        switch (runThrough.phase, coach.phase) {
        case (.awaitingRun, _): .runThrough(.run)
        case (.askingIfItKeptGoing, _): .runThrough(.ifItKeptGoing)
        case (.askingWhereItSlipped(_, let parts), _): .runThrough(.whereItSlipped(among: parts))
        case (.rated(_, let part), .counting):
            .loopingTheSlip(
                slippedIn: part, after: coach.onceMore == .miss ? .onceMoreMissed : .runThrough)
        case (.rated(_, let part), .awaitingOnceMore): .awaitingOnceMore(slippedIn: part)
        case (.rated, .done):
            .done(.reviewed(coach.onceMore == .clean ? .cleanOnceMore : .cleanThrough))
        case (.rated, .awaitingColdRun), (.rated, .awaitingFirstRun), (.rated, .awaitingRunThrough):
            Self.coach(at: coach.phase)
        }
    }

    /// The stage of a step with no run through, its coach at `phase`.
    private static func coach(at phase: RepCoach.Phase) -> CoachStage {
        switch phase {
        case .awaitingColdRun: .firstRun(.cold)
        case .awaitingFirstRun: .firstRun(.warm)
        // Only a review's coach awaits a run through, or once more.
        case .awaitingRunThrough: .runThrough(.run)
        case .awaitingOnceMore: .awaitingOnceMore(slippedIn: nil)
        case .counting: .counting
        case .done: .done(.coldRunAlone)
        }
    }

    /// What Return and Delete do in it.
    public var keys: MarkKeys {
        switch self {
        case .runThrough(.ifItKeptGoing): .answerKeptGoing
        case .runThrough(.whereItSlipped): .skipSayingWhere
        case .done, .freePlay: .nothingLeft
        case .scaleFromMemory, .runThrough(.run), .firstRun, .counting, .loopingTheSlip,
            .awaitingOnceMore:
            .markARun
        }
    }

    /// Whether the coach offers its help: not once the step takes no
    /// more runs and nothing is left to play, as there is nothing to help
    /// with, nor under a question, where help would read as its answers.
    /// From memory and played freely, the person still plays, and a
    /// tense hand or pain still has its help (``offersHelp(for:)``).
    public var offersHelp: Bool {
        switch self {
        case .done, .runThrough(.ifItKeptGoing), .runThrough(.whereItSlipped): false
        case .scaleFromMemory, .freePlay, .runThrough(.run), .firstRun, .counting,
            .loopingTheSlip, .awaitingOnceMore:
            true
        }
    }

    /// Whether the coach offers its help for `reason` here: where it
    /// offers help at all (``offersHelp``), and in a scale's run from
    /// memory and the free play after it, only for feeling tense: the
    /// run from memory is one run, judged on its own, whose help for a
    /// next try would give the shape away, and free play has no run to
    /// fix.
    public func offersHelp(for reason: HelpReason) -> Bool {
        guard offersHelp else { return false }
        switch self {
        case .scaleFromMemory, .freePlay: return reason == .tense
        case .runThrough, .firstRun, .counting, .loopingTheSlip, .awaitingOnceMore, .done:
            return true
        }
    }

    /// Whether a run marked here goes toward the step's clean in a row,
    /// so the count is shown: from a warm first run on, and over a
    /// review's loop. Not the day's cold run, a scale's run from memory,
    /// a review's run through or its run once more, each judged on its
    /// own, nor a scale played freely or a step that takes no more.
    public var countsCleanInARow: Bool {
        switch self {
        case .firstRun(.warm), .counting, .loopingTheSlip: true
        case .firstRun(.cold), .scaleFromMemory, .freePlay, .runThrough, .awaitingOnceMore,
            .done:
            false
        }
    }

    /// What counts as a clean run of `step` here, said right above the
    /// marks it decides: the step's own while its runs are marked, any
    /// run's in a review's loop over where it slipped, as a listener
    /// hears it once more. Nil where no run is marked: under a question,
    /// played freely, once the step takes no more, and on a scale's run
    /// from memory, whose own the scale's page says.
    public func cleanMeans(of step: PracticeStep) -> String? {
        switch self {
        case .firstRun, .counting, .runThrough(.run), .awaitingOnceMore: step.cleanMeans
        case .loopingTheSlip: PracticeStep.cleanMeansOfAnyRun
        case .scaleFromMemory, .freePlay, .runThrough(.ifItKeptGoing),
            .runThrough(.whereItSlipped), .done:
            nil
        }
    }
}

extension CoachStage {
    /// What says the clean in a row as a run is marked, as the coach shows
    /// them after it (``RepCoach/count(after:)``).
    public enum CountSaid: Equatable, Sendable {
        /// None: the run is judged on its own, not one of them.
        case notCounted
        /// `clean` in a row of the target, as the dots read them.
        case inARow(_ clean: Int, of: Int)
        /// The mark passed the step, at `target` clean in a row.
        case passed(_ target: Int)
        /// The step passed before the mark, which leaves the clean in a
        /// row short of `target`: the pass stands, as the coach shows it
        /// above the dots, never a count to go, which reads as the pass
        /// lost.
        case passStands(_ target: Int)
        /// The line the coach shows in the count's place: how a review's
        /// run once more went, back to the loop or on; a review's slip
        /// held, its run once more asked; or the number reached over a
        /// loop or another section, which doesn't pass the step.
        case inTheLineShown
    }

    /// What VoiceOver hears first as `rep` is marked here, in the stage
    /// the run was marked in, before the mark moves the coach on: the
    /// mark, by the run it was where that run is judged on its own ("Cold
    /// run: clean."), and where it goes toward the clean in a row, the
    /// mark alone or with its `count` ("Clean: 3 clean in a row, 2 to
    /// go.", "Clean. Passed: 5 clean in a row.", "Miss. Passed: 5 clean in
    /// a row."), as the coach shows them after it. Nil where no run is
    /// marked: under a question, played freely, and once the step takes
    /// no more.
    public func markSaid(_ rep: Rep, count: CountSaid) -> String? {
        // The button's word: a run not clean is a miss.
        let mark = rep == .clean ? "clean" : "miss"
        let markWord = rep == .clean ? "Clean" : "Miss"
        return switch self {
        case .scaleFromMemory: "From memory: \(mark)."
        case .firstRun(.cold): "Cold run: \(mark)."
        case .firstRun(.warm):
            ["First run: \(mark).", count.said.map { "\($0)." }].compactMap(\.self)
                .joined(separator: " ")
        case .runThrough(.run): "Run through: \(mark)."
        case .awaitingOnceMore: "Once more: \(mark)."
        case .counting, .loopingTheSlip:
            // The pass is a sentence of its own, after the mark.
            switch count {
            case .passed, .passStands: "\(markWord). \(count.said ?? "")."
            case .notCounted, .inARow, .inTheLineShown:
                markWord + (count.said.map { ": \($0)." } ?? ".")
            }
        case .freePlay, .runThrough(.ifItKeptGoing), .runThrough(.whereItSlipped), .done: nil
        }
    }
}

extension CoachStage.CountSaid {
    /// The count, said after the mark: "3 clean in a row, 2 to go",
    /// "Passed: 5 clean in a row"; nil where no count is said.
    fileprivate var said: String? {
        switch self {
        case .inARow(let clean, let target): GateCoach.count(clean: clean, of: target)
        case .passed(let target), .passStands(let target): "Passed: \(target) clean in a row"
        case .notCounted, .inTheLineShown: nil
        }
    }
}

/// What Clean and Miss, on Return and Delete, do in a coach's stage: all
/// a page-turner pedal sends, so a question about a run is answered on
/// the same two keys.
public enum MarkKeys: Equatable, Sendable {
    /// Each marks a run, clean or missed.
    case markARun
    /// They answer whether a missed run kept going to the end: Return
    /// kept going, Delete stopped.
    case answerKeptGoing
    /// Delete skips saying where a missed run slipped; Return does
    /// nothing, as a part is chosen by its name.
    case skipSayingWhere
    /// Neither does anything: the step takes no more runs, as once its
    /// one run is played, or a scale played freely after its run from
    /// memory.
    case nothingLeft

    /// Whether they answer a question about a run, rather than mark one.
    public var answerAQuestion: Bool {
        switch self {
        case .answerKeptGoing, .skipSayingWhere: true
        case .markARun, .nothingLeft: false
        }
    }

    /// Whether `rep`'s key does anything, a question taking answers.
    public func takes(_ rep: Rep) -> Bool {
        switch self {
        case .markARun, .answerKeptGoing: true
        case .skipSayingWhere: rep == .miss
        case .nothingLeft: false
        }
    }

    /// What `rep`'s key is called on its button and in the Session menu:
    /// a question names its answers.
    public func title(of rep: Rep) -> String {
        switch self {
        case .answerKeptGoing: rep == .clean ? "Kept Going" : "Stopped"
        case .skipSayingWhere: rep == .clean ? "Clean" : "Skip"
        case .markARun, .nothingLeft: rep == .clean ? "Clean" : "Miss"
        }
    }
}
