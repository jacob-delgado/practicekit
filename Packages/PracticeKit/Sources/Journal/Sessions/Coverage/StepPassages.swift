import Foundation

extension StepTally {
    /// The slowest and fastest tempo of `reps`' clean ones; nil when none
    /// had a tempo.
    static func cleanTempos(of reps: [RepRecord]) -> ClosedRange<Int>? {
        let tempos = reps.filter(\.isClean).compactMap(\.tempoBPM)
        return tempos.min().flatMap { slowest in tempos.max().map { slowest...$0 } }
    }
}

extension Journal {
    /// What each warm rep of `step` over something besides the step's own
    /// stretch of the song was over, by the rep's identity; a rep over the
    /// step's own, a cold run, or any rep of a step that isn't on its
    /// session's song, has none.
    public func passageOfEachRep(in step: SessionStep) throws -> [UUID: StepTally.Over] {
        let passages = try split(step, coverages: try songCoverages(of: step)).passages
        return passages.reduce(into: [:]) { each, passage in
            for rep in passage.reps { each[rep.id] = passage.over }
        }
    }

    /// What the runs of `step`'s session covered, when it plays the
    /// session's song; nil for any other step, which has no need.
    func songCoverages(of step: SessionStep) throws -> Coverages? {
        guard step.playsTheSessionsSong else { return nil }
        let session = step.session
        return try coverages(in: [session])
    }

    /// `step`'s warm reps over its own stretch of the song (the whole
    /// song; for a step on a part, the part or the whole song, as its
    /// coach passes it), and those over anything else as passages, in
    /// the order first played, from what `coverages` read of its
    /// session's runs. In a step that isn't on its session's song, every
    /// rep is its own.
    func ownReps(
        of step: SessionStep, coverages: Coverages?
    ) throws -> (
        own: [RepRecord], passages: [StepTally.Passage]
    ) {
        let (own, passages) = try split(step, coverages: coverages)
        return (own, passages.map(\.passage))
    }

    /// `step`'s own warm reps, and its passages' with their time.
    private func split(
        _ step: SessionStep, coverages: Coverages?
    ) throws -> (
        own: [RepRecord], passages: [PassageReps]
    ) {
        // The cold run, and a review's run through and its runs once more,
        // are said on their own.
        let kept = try keptRunThrough(of: step)
        let apart = Set((kept.map { [$0.repID] } ?? []) + (kept?.onceMoreRepIDs ?? []))
        let isWarm = { (rep: RepRecord) in !rep.isColdRun && !apart.contains(rep.id) }
        guard step.playsTheSessionsSong, let coverages else {
            return (step.orderedReps.filter(isWarm), [])
        }
        let own = coverages.own(of: step)
        var ownReps: [RepRecord] = []
        var passages: [PassageReps] = []
        var before = step.startedAt
        for stretch in coverages.stretches(of: step) {
            defer { before = stretch.reps.last?.playedAt ?? before }
            let warm = stretch.reps.filter(isWarm)
            guard stretch.coverage != own, stretch.coverage != .wholeSong else {
                ownReps += warm
                continue
            }
            let seconds = Self.seconds(of: stretch.reps, after: before)
            if let index = passages.firstIndex(where: { $0.goesOn(stretch) }) {
                passages[index].reps += warm
                passages[index].seconds += seconds
            } else {
                passages.append(PassageReps(stretch: stretch, reps: warm, seconds: seconds))
            }
        }
        return (ownReps, passages.filter { !$0.reps.isEmpty })
    }

    /// The longest gap before a run that counts toward a passage's time:
    /// longer, and the rest was a pause or time away from the step, which
    /// the journal doesn't keep by the moment.
    private static let longestGapSeconds = 5.0 * 60

    /// Seconds from `before`, or the first of `reps`, to the last, each
    /// gap before a run counting at most ``longestGapSeconds``.
    private static func seconds(of reps: [RepRecord], after before: Date?) -> Double {
        var previous = before ?? reps.first?.playedAt
        return reps.reduce(0) { total, rep in
            defer { previous = rep.playedAt }
            let gap = previous.map { rep.playedAt.timeIntervalSince($0) } ?? 0
            return total + min(max(gap, 0), longestGapSeconds)
        }
    }

    /// The reps of a passage so far, and the seconds spent on them.
    private struct PassageReps {
        let coverage: RepCoverage
        let loop: RepLoop?
        var reps: [RepRecord]
        var seconds: Double

        init(stretch: Coverages.Stretch, reps: [RepRecord], seconds: Double) {
            coverage = stretch.coverage
            loop = stretch.loop
            self.reps = reps
            self.seconds = seconds
        }

        /// Whether `stretch` is over the same: a section by its identity,
        /// a loop by its passage.
        func goesOn(_ stretch: Coverages.Stretch) -> Bool {
            guard coverage == stretch.coverage else { return false }
            guard coverage == .loop, let loop, let other = stretch.loop else { return true }
            return loop.isSame(as: other.seconds)
        }

        /// What its reps were over.
        var over: StepTally.Over {
            switch coverage {
            case .wholeSong: .wholeSong
            case .section(_, let name): .section(name)
            case .loop: .loop(loop?.seconds)
            case .clickAlone: .clickAlone
            }
        }

        var passage: StepTally.Passage {
            StepTally.Passage(
                over: over, clean: reps.filter(\.isClean).count,
                missed: reps.filter { !$0.isClean }.count,
                cleanTempos: StepTally.cleanTempos(of: reps),
                minutes: Int((seconds / 60).rounded()))
        }
    }
}
