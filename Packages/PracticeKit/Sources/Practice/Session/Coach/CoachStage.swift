/// Where the coach of the session's step on now is, as a person sees it:
/// what its panel shows, and what Return and Delete do there
/// (``keys``). Worked out afresh from the run, never stored: the step's
/// ``RepCoach``, a review's ``RunThrough``, and whether the scale step
/// awaits a run from memory, which the app's scale model knows. Their
/// transitions stay theirs, in ``SessionRun``.
public enum CoachStage: Equatable, Sendable {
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
        /// The day's cold run, which counts toward nothing.
        case cold
        /// A first run after the day's cold run came earlier: warm, and
        /// the first of the count.
        case warm
    }

    /// What a step taking no more runs took.
    public enum Done: Equatable, Sendable {
        /// The day's cold run alone, played in this step or earlier.
        case coldRunAlone
        /// A review's run: clean through, or clean once more after the
        /// place it slipped held.
        case reviewed
    }

    /// The scale step's run from memory: one run, judged on its own,
    /// apart from the clean in a row.
    case scaleFromMemory
    /// A review's run through, waiting for its run or an answer about
    /// how it went.
    case runThrough(RunThroughWait)
    /// The step's first run, asked for alone.
    case firstRun(FirstRun)
    /// Counting clean runs in a row toward the step's pass.
    case counting
    /// A review's missed run through: where it slipped, `slippedIn` when
    /// said, looped to clean in a row.
    case loopingTheSlip(slippedIn: SongFocus.Part?)
    /// A review's slip held: the next run plays what the run through
    /// played, once more.
    case awaitingOnceMore(slippedIn: SongFocus.Part?)
    /// Taking no more runs.
    case done(Done)

    /// The stage of `run`'s step on now. `scaleAwaitsRunFromMemory` says
    /// whether the session's scale waits for a run from memory (a passed
    /// scale's check, or its review's first run), which only the scale
    /// step reads.
    public init(of run: SessionRun, scaleAwaitsRunFromMemory: Bool) {
        if run.step.kind == .scale, scaleAwaitsRunFromMemory {
            self = .scaleFromMemory
        } else if let runThrough = run.runThrough {
            self = Self.review(runThrough, coach: run.coach.phase)
        } else {
            self = Self.coach(at: run.coach.phase)
        }
    }

    /// A review's stage, by its run through and its coach at `phase`: the
    /// run and the questions about it first, then the runs after it.
    private static func review(
        _ runThrough: RunThrough, coach phase: RepCoach.Phase
    )
        -> CoachStage
    {
        switch (runThrough.phase, phase) {
        case (.awaitingRun, _): .runThrough(.run)
        case (.askingIfItKeptGoing, _): .runThrough(.ifItKeptGoing)
        case (.askingWhereItSlipped(_, let parts), _): .runThrough(.whereItSlipped(among: parts))
        case (.rated(_, let part), .counting): .loopingTheSlip(slippedIn: part)
        case (.rated(_, let part), .awaitingOnceMore): .awaitingOnceMore(slippedIn: part)
        case (.rated, .done): .done(.reviewed)
        case (.rated, .awaitingColdRun), (.rated, .awaitingFirstRun), (.rated, .awaitingRunThrough):
            coach(at: phase)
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
        case .done: .nothingLeft
        case .scaleFromMemory, .runThrough(.run), .firstRun, .counting, .loopingTheSlip,
            .awaitingOnceMore:
            .markARun
        }
    }

    /// Whether the coach offers its help: not once the step takes no
    /// more runs, as there is nothing left to help with, nor under a
    /// question, where help would read as its answers.
    public var offersHelp: Bool {
        switch self {
        case .done, .runThrough(.ifItKeptGoing), .runThrough(.whereItSlipped): false
        case .scaleFromMemory, .runThrough(.run), .firstRun, .counting, .loopingTheSlip,
            .awaitingOnceMore:
            true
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
    /// Neither does anything: the step takes no more runs.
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
