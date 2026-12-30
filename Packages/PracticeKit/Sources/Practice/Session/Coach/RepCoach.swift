import PracticeVocabulary

/// One try at an item.
public enum Rep: Equatable, Sendable {
    /// Played cleanly.
    case clean
    /// Not clean.
    case miss

    /// "clean at 72 of 92 BPM", "not clean, at full speed (92 BPM)",
    /// "clean at 96 BPM, past full speed (92)": a tempo alone doesn't say
    /// how far from the song's own it is. Without a full speed, "clean at
    /// 72 BPM"; without a tempo, "clean" or "not clean". With "about"
    /// while the song's tempo is estimated, as `certainty` says
    /// (``tempo(_:fullSpeedBPM:certainty:)``).
    public func said(
        atBPM bpm: Int?, fullSpeedBPM fullSpeed: Int?, certainty: TempoCertainty
    ) -> String {
        let word = self == .clean ? "clean" : "not clean"
        guard let bpm else { return word }
        let tempo = Self.tempo(bpm, fullSpeedBPM: fullSpeed, certainty: certainty)
        return self == .clean ? "\(word) at \(tempo)" : "\(word), at \(tempo)"
    }

    /// `bpm` against the song's full speed: "72 of 92 BPM", "full speed
    /// (92 BPM)", "96 BPM, past full speed (92)", or "72 BPM" without one;
    /// said once, with "about" while the song's tempo is estimated, as
    /// `certainty` says: "about 72 of 92 BPM", "full speed (about 92 BPM)".
    public static func tempo(
        _ bpm: Int, fullSpeedBPM fullSpeed: Int?, certainty: TempoCertainty
    ) -> String {
        let about = certainty.about
        return switch fullSpeed {
        case nil: certainty.said(bpm)
        case let full? where bpm < full: "\(about)\(bpm) of \(full) BPM"
        case let full? where bpm == full: "full speed (\(certainty.said(full)))"
        case let full?: "\(about)\(bpm) BPM, past full speed (\(full))"
        }
    }
}

/// The coach for an item: a cold run first, then clean reps in a row until
/// it passes. A miss starts the count again, and so does a run over another
/// stretch of the song than the last; misses in a row bring help. A song
/// step passes only on runs over its own stretch: the whole song, or its
/// part or the whole song for a step on one part; clean runs in a row over
/// a loop or another section fill the dots, and say what comes next.
/// The cold run is the day's first play of the song; once it is played, a
/// later step on the song asks for its first run alone the same way, and
/// counts it as a rep. A step for the cold run alone takes that, and no run
/// after it.
public struct RepCoach: Equatable, Sendable {
    /// Where the coach is with the item.
    public enum Phase: Equatable, Sendable {
        /// The next try is the cold run.
        case awaitingColdRun
        /// The next try is a first run after the day's cold run: asked for
        /// alone, but warm, so it counts as a rep.
        case awaitingFirstRun
        /// Counting tries: clean in a row, and misses in a row.
        case counting(streak: Int, missesInARow: Int)
        /// The next try is a review's run through its song, rated on its
        /// own.
        case awaitingRunThrough
        /// The part a review's run slipped in held, clean in a row: the
        /// next try plays it as the run did, once more.
        case awaitingOnceMore
        /// Taking no more: a coach for the cold run alone, once the day's
        /// cold run is played, in its step or earlier, or a review's whose
        /// run through, or once more after it, was clean.
        case done
    }

    /// What the coach takes.
    enum Runs: Equatable, Sendable {
        /// Clean reps in a row until it passes: a warm-up, a scale.
        case reps
        /// The day's cold run first, then reps: a song.
        case coldRunThenReps
        /// The day's cold run, and no run after it.
        case coldRunAlone
        /// A review's run through its song, then, if it missed, reps of
        /// the part looped where it slipped.
        case runThroughThenReps
    }

    /// What one recorded try was.
    public struct Recorded: Equatable, Sendable {
        /// Which try it was.
        public enum Run: Equatable, Sendable {
            /// The day's cold run: not one of the clean in a row.
            case coldRun
            /// A later sitting's first run after it, asked for alone and
            /// counted as a rep.
            case firstRun
            /// A review's run through its song, rated on its own.
            case runThrough
            /// A review's run as the run through was, once more, after the
            /// part it slipped in held.
            case onceMore
            /// An ordinary rep.
            case rep
        }

        /// Which try it was.
        public let run: Run
        /// Whether it brought help.
        public let broughtHelp: Bool
        /// The clean in a row it left, as the dots read them as it was
        /// marked, before the coach moved on: none after a miss, or for a
        /// run judged on its own, which isn't one of them.
        public let cleanInARow: Int
        /// Whether it passed the item, which hadn't passed before it: the
        /// clean in a row over its own stretch reaching the number, or a
        /// review's slip holding.
        public let passed: Bool

        /// Whether it was the cold run.
        public var wasColdRun: Bool { run == .coldRun }
        /// Whether it was the first run: the cold run, a later sitting's
        /// first run after it, or a review's run through.
        public var wasFirstRun: Bool { [.coldRun, .firstRun, .runThrough].contains(run) }
    }

    /// Where the coach is.
    public private(set) var phase: Phase
    /// How the first, unwarmed try went, once played.
    public private(set) var coldRun: Rep?
    /// How an item that starts cold first went, once played: its cold run,
    /// or its first run after the day's cold run came earlier. Nil for an
    /// item that never starts cold, like a warm-up or a scale.
    public private(set) var firstRun: Rep?
    /// How a review's last run once more went, once played.
    public private(set) var onceMore: Rep?
    /// What of its song the last run was played over; nil before a run
    /// that says, and for an item that isn't a song.
    private var stretch: PlayedStretch?
    /// Runs back to back over `stretch`, the first run among them.
    private var runsOverStretch = 0
    /// The longest clean streak so far.
    public private(set) var bestStreak = 0
    /// The longest clean streak over the item's own stretch of its song.
    private var bestOwnStreak = 0
    /// Whether it passed on another stretch before it was refocused.
    private var passedEarlier = false
    /// What of its song the run that passed it was over: nil before it
    /// passes, and where the run didn't say. A pass made before it was
    /// refocused stands on its stretch.
    public private(set) var passedOver: PlayedStretch?
    /// What of its song a run is over for the item to pass on it.
    private(set) var own: OwnStretch
    /// Every rep after the cold run, in order.
    public private(set) var reps: [Rep] = []
    /// The help offered, if any.
    public private(set) var help = CoachHelp.hidden
    private let rules: PracticeRules
    let runs: Runs
    private let playsSong: Bool
    /// The full speed of the song the step plays, in BPM, when known: the
    /// help's slow down is a share of it.
    public var songFullSpeedBPM: Int?

    /// A coach following `rules`; an item that starts cold waits for its
    /// cold run. `playsSong` lets its help act on the song's player.
    public init(
        rules: PracticeRules = PracticeRules(), startsWithColdRun: Bool, playsSong: Bool = false
    ) {
        self.init(
            rules: rules, runs: startsWithColdRun ? .coldRunThenReps : .reps, playsSong: playsSong,
            own: .anything)
    }

    private init(rules: PracticeRules, runs: Runs, playsSong: Bool, own: OwnStretch) {
        self.rules = rules
        self.runs = runs
        self.playsSong = playsSong
        self.own = own
        phase =
            switch runs {
            case .reps: .counting(streak: 0, missesInARow: 0)
            case .coldRunThenReps, .coldRunAlone: .awaitingColdRun
            case .runThroughThenReps: .awaitingRunThrough
            }
    }

    /// A coach for a step of `kind`.
    public init(for kind: StepKind, rules: PracticeRules = PracticeRules()) {
        self.init(
            rules: rules, startsWithColdRun: kind.startsWithColdRun, playsSong: kind.playsSong)
    }

    /// A coach for `step`: one for a song's cold run alone takes that, and
    /// no run after it; a review's takes its run through first; one on a
    /// song passes on its own stretch of it.
    public init(for step: PracticeStep, rules: PracticeRules = PracticeRules()) {
        if step.isColdRun {
            self.init(rules: rules, runs: .coldRunAlone, playsSong: true, own: .anything)
        } else if step == .review {
            self.init(rules: rules, runs: .runThroughThenReps, playsSong: true, own: .anything)
        } else {
            self.init(
                rules: rules, runs: step.kind.startsWithColdRun ? .coldRunThenReps : .reps,
                playsSong: step.kind.playsSong, own: OwnStretch(of: step))
        }
    }

    /// Whether the next rep is the cold run.
    public var awaitsColdRun: Bool { phase == .awaitingColdRun }
    /// Whether the next rep is asked for alone, before warming up on the
    /// item: the cold run, or a first run after it.
    public var awaitsFirstRun: Bool {
        switch phase {
        case .awaitingColdRun, .awaitingFirstRun: true
        case .awaitingRunThrough, .counting, .awaitingOnceMore, .done: false
        }
    }
    /// Whether the next try is a review's run through its song.
    public var awaitsRunThrough: Bool { phase == .awaitingRunThrough }
    /// Whether the next try is a review's run once more, the part it
    /// slipped in having held.
    public var awaitsOnceMore: Bool { phase == .awaitingOnceMore }
    /// Whether it takes no more runs: one for the cold run alone, once the
    /// day's cold run is played.
    public var isDone: Bool { phase == .done }

    /// The day's cold run of the song came earlier: a coach still waiting
    /// for one waits for an ordinary first run instead, or, for the cold
    /// run alone, is done.
    public mutating func coldRunPlayedEarlier() {
        guard phase == .awaitingColdRun else { return }
        phase = runs == .coldRunAlone ? .done : .awaitingFirstRun
    }
    /// Passes from now on on runs over `step`'s own stretch of its song,
    /// a part chosen partway through the step: the cold run, the first
    /// run, the reps and a pass already made stay, and the count toward a
    /// pass starts again.
    mutating func refocus(on step: PracticeStep) {
        passedEarlier = hasPassed
        own = OwnStretch(of: step)
        bestOwnStreak = 0
        if case .counting = phase { phase = .counting(streak: 0, missesInARow: 0) }
    }

    /// Clean reps in a row now.
    public var streak: Int {
        if case .counting(let streak, _) = phase { streak } else { 0 }
    }
    /// Clean reps in a row now, for the dots, while the song plays over
    /// `played`: none while that is another stretch than the last run's,
    /// as the next run starts the count again.
    public func streak(over played: PlayedStretch?) -> Int {
        guard let played, let stretch, !played.continues(stretch) else { return streak }
        return 0
    }
    /// What says the clean in a row after `recorded`, the run just marked,
    /// as the coach shows them now: none for a run judged on its own; the
    /// pass, where it passed the item; the line shown in the count's place
    /// after a review's run once more, which says how it went, once a
    /// review's slip holds, which asks for its run once more, or once they
    /// reach the number over a loop or another section, which doesn't
    /// pass the item (``heldPassageLine(atBPM:among:)``); the pass standing,
    /// where the item passed before and the count is short of the number
    /// again; else the count it left.
    public func count(after recorded: Recorded) -> CoachStage.CountSaid {
        switch recorded.run {
        case .coldRun, .runThrough: return .notCounted
        case .onceMore: return .inTheLineShown
        case .firstRun, .rep: break
        }
        if awaitsOnceMore || (!hasPassed && heldPassage != nil) { return .inTheLineShown }
        if recorded.passed { return .passed(target) }
        if hasPassed, recorded.cleanInARow < target { return .passStands(target) }
        return .inARow(recorded.cleanInARow, of: target)
    }

    /// Misses in a row now.
    public var missesInARow: Int {
        if case .counting(_, let misses) = phase { misses } else { 0 }
    }
    /// Whether the item has passed: enough clean reps in a row over its
    /// own stretch of its song.
    public var hasPassed: Bool { passedEarlier || bestOwnStreak >= target }
    /// The stretch of the song, not the item's own, that the clean runs in
    /// a row now have reached the number to pass over: they don't pass
    /// it. Nil otherwise.
    var heldPassage: PlayedStretch? {
        guard streak >= target, let stretch, !own.includes(stretch) else { return nil }
        return stretch
    }
    /// Whether the coach should offer help.
    public var needsHelp: Bool { missesInARow >= rules.missesBeforeHelp }
    /// Clean reps needed in a row, for the dots: after a review's run
    /// through, of the part looped where it slipped.
    public var target: Int {
        runs == .runThroughThenReps ? rules.cleanToFixASlip : PracticeMethod.cleanInARow
    }

    /// Records one try, played over `played` of the song when it says;
    /// misses in a row reaching the method's number offer help. Nil, and
    /// nothing kept, once the coach is done.
    @discardableResult
    public mutating func record(_ rep: Rep, over played: PlayedStretch? = nil) -> Recorded? {
        guard !isDone else { return nil }
        let hadPassed = hasPassed
        if let played { follow(played) }
        guard let taken = take(rep) else { return nil }
        let passed = hasPassed && !hadPassed
        if passed { passedOver = stretch }
        return Recorded(
            run: taken.run, broughtHelp: taken.broughtHelp, cleanInARow: taken.cleanInARow,
            passed: passed)
    }

    /// What one try was, as ``take(_:)`` takes it.
    private struct Taken {
        let run: Recorded.Run
        let broughtHelp: Bool
        let cleanInARow: Int
    }

    /// Takes `rep` as the try the coach awaits; nil once it is done.
    private mutating func take(_ rep: Rep) -> Taken? {
        switch phase {
        case .awaitingColdRun:
            coldRun = rep
            firstRun = rep
            phase = runs == .coldRunAlone ? .done : .counting(streak: 0, missesInARow: 0)
            return Taken(run: .coldRun, broughtHelp: false, cleanInARow: 0)
        case .awaitingFirstRun:
            firstRun = rep
            let counted = count(rep, afterStreak: 0, misses: 0)
            return Taken(
                run: .firstRun, broughtHelp: counted.broughtHelp, cleanInARow: counted.cleanInARow)
        case .awaitingRunThrough:
            firstRun = rep
            phase = rep == .clean ? .done : .counting(streak: 0, missesInARow: 0)
            return Taken(run: .runThrough, broughtHelp: false, cleanInARow: 0)
        case .awaitingOnceMore:
            onceMore = rep
            reps.append(rep)
            // Missed, the part goes back to its loop, to hold again.
            if rep == .miss { bestOwnStreak = 0 }
            phase = rep == .clean ? .done : .counting(streak: 0, missesInARow: 1)
            return Taken(run: .onceMore, broughtHelp: false, cleanInARow: 0)
        case .counting(let streak, let misses):
            return count(rep, afterStreak: streak, misses: misses)
        case .done:
            return nil
        }
    }

    /// The song plays over `now`, where it played over `earlier`. When
    /// that is a plain loop saved as a section (the very same loop, now a
    /// section's) and the last runs were over its passage, they carry over
    /// to the section, their count going on as its, and a pass over them
    /// is over the section: returns how many, to mark them so. Otherwise
    /// nothing changes, and none.
    public mutating func carryRuns(from earlier: PlayedStretch, to now: PlayedStretch) -> Int {
        guard now.isSaved(from: earlier), let stretch, case .loop = stretch,
            earlier.continues(stretch)
        else { return 0 }
        if let passedOver, stretch.continues(passedOver) { self.passedOver = now }
        self.stretch = now
        return runsOverStretch
    }

    /// A run over `played`: runs in a row are back to back over the same
    /// stretch of the song, so one over another starts the count again,
    /// missing nothing.
    private mutating func follow(_ played: PlayedStretch) {
        if let stretch, played.continues(stretch) {
            runsOverStretch += 1
        } else {
            if stretch != nil, case .counting = phase {
                phase = .counting(streak: 0, missesInARow: 0)
            }
            runsOverStretch = 1
        }
        stretch = played
    }

    /// Counts a rep after `streak` clean and `misses` missed in a row.
    private mutating func count(_ rep: Rep, afterStreak streak: Int, misses: Int) -> Taken {
        reps.append(rep)
        switch rep {
        case .clean:
            phase = .counting(streak: streak + 1, missesInARow: 0)
            bestStreak = max(bestStreak, streak + 1)
            if stretch.map(own.includes) ?? true {
                bestOwnStreak = max(bestOwnStreak, streak + 1)
            }
            if runs == .runThroughThenReps, hasPassed { phase = .awaitingOnceMore }
            return Taken(run: .rep, broughtHelp: false, cleanInARow: streak + 1)
        case .miss:
            phase = .counting(streak: 0, missesInARow: misses + 1)
            // Misses bring their help whatever else is showing, unless it is
            // already theirs.
            guard misses + 1 >= rules.missesBeforeHelp, help.reason != .missesInARow else {
                return Taken(run: .rep, broughtHelp: false, cleanInARow: 0)
            }
            ask(.missesInARow)
            return Taken(run: .rep, broughtHelp: true, cleanInARow: 0)
        }
    }

    /// Offers help for `reason`.
    public mutating func ask(_ reason: HelpReason) {
        help = .offered(
            reason,
            CoachHelp.suggestions(
                for: reason, playsSong: playsSong, fullSpeedBPM: songFullSpeedBPM, rules: rules),
            taken: [])
    }

    /// The person is trying `suggestion`; it must be one offered, and is
    /// taken once.
    public mutating func take(_ suggestion: Suggestion) throws(HelpFailure) {
        guard case .offered(let reason, let suggestions, var taken) = help else {
            throw .noHelpOffered
        }
        guard suggestions.contains(suggestion) else { throw .notOffered }
        guard taken.insert(suggestion).inserted else { throw .alreadyTaken }
        help = .offered(reason, suggestions, taken: taken)
    }

    /// Puts the help away. Help for misses (or for being stuck, which
    /// includes it) clears the misses, so it isn't offered again straight
    /// away; other help leaves them counting.
    public mutating func dismissHelp() {
        let reason = help.reason
        help = .hidden
        if reason == .missesInARow || reason == .stuck,
            case .counting(let streak, _) = phase
        {
            phase = .counting(streak: streak, missesInARow: 0)
        }
    }

    /// Leaving the step: its help goes, and so does "in a row", clean or
    /// missed, which can't span steps. The cold run and the best streak stay.
    public mutating func leave() {
        help = .hidden
        if case .counting = phase { phase = .counting(streak: 0, missesInARow: 0) }
    }

    /// Why a suggestion couldn't be taken.
    public enum HelpFailure: Error, Equatable {
        case noHelpOffered, notOffered, alreadyTaken
    }
}

/// What of its song a run is played over, as a coach tells one stretch of
/// runs from the next: runs in a row are back to back over the same.
public enum PlayedStretch: Equatable, Sendable {
    /// The whole song, no loop.
    case wholeSong
    /// The section with identity `id`, called `name`, looped over `loop`,
    /// in seconds of the song.
    case section(id: SectionID, name: String, loop: ClosedRange<Double>)
    /// A loop over `passage` that isn't a section.
    case loop(LoopedPassage)

    /// Whether a run over this goes on from a run over `earlier`: the
    /// whole song again, the same section, renamed or not, or a loop over
    /// the same passage.
    public func continues(_ earlier: PlayedStretch) -> Bool {
        switch (self, earlier) {
        case (.wholeSong, .wholeSong): true
        case (.section(let id, _, _), .section(let earlierID, _, _)): id == earlierID
        case (.loop(let passage), .loop(let earlierPassage)): passage.isSame(as: earlierPassage)
        default: false
        }
    }

    /// Whether this is `earlier`, a plain loop, saved as a section: a
    /// section looped over the very same seconds.
    public func isSaved(from earlier: PlayedStretch) -> Bool {
        guard case .section(_, _, let loop) = self, case .loop(let passage) = earlier else {
            return false
        }
        return loop == passage.seconds
    }
}

/// A loop's passage of a song: its seconds, and how far an edge can move
/// with the loop still over the same passage.
public struct LoopedPassage: Equatable, Sendable {
    /// Where the loop starts and ends, in seconds of the song.
    public let seconds: ClosedRange<Double>
    /// Seconds an edge can move, less than which the passage is the same:
    /// a bar, so a loop nudged by a beat is, and one moved a bar along
    /// isn't.
    public let leeway: Double

    /// The loop over `seconds`, the same passage within `leeway`.
    public init(seconds: ClosedRange<Double>, leeway: Double) {
        self.seconds = seconds
        self.leeway = leeway
    }

    /// Whether `other` is the same passage: each edge moved less than the
    /// leeway.
    func isSame(as other: LoopedPassage) -> Bool {
        abs(seconds.lowerBound - other.seconds.lowerBound) < leeway
            && abs(seconds.upperBound - other.seconds.upperBound) < leeway
    }
}
