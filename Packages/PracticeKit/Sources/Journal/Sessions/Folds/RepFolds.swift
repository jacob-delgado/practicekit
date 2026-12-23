import Foundation
import PracticeVocabulary

// The method's rules over a session's stored values (``SessionFacts``):
// what has a speed, what a rep covered, which steps play the song, and
// what was held, played and passed. Every reader of held tempos, cold
// runs and passes calls these, so the rules have one implementation.

/// What a stretch of reps covered of its song, by identity: the whole
/// song, a section, a plain loop or the click alone.
public enum StretchCoverage: Hashable, Sendable {
    /// The whole song.
    case wholeSong
    /// The section with identity `id`.
    case section(SectionID)
    /// A loop over a stretch that isn't a section.
    case loop
    /// The click alone.
    case clickAlone
}

/// Reps played back to back over the same of their song, with the loop
/// the first was played over.
public struct FactsStretch: Equatable, Sendable {
    /// What they covered.
    public let coverage: StretchCoverage
    /// The loop the first was played over.
    public let loop: RepLoop?
    /// The reps, in the order played.
    public var reps: [RepFacts]
}

extension RepFacts {
    /// The speed it was played at, as the method reads it: its stored
    /// speed when above none; nil otherwise, which starts a run in a row
    /// again as a miss does.
    public var speed: Double? {
        guard let songSpeed, songSpeed.isFinite, songSpeed > 0 else { return nil }
        return songSpeed
    }

    /// Its tempo in BPM: its speed read against `songTempo`, or the
    /// metronome's for a rep that kept no speed; nil when not measured,
    /// or with no song tempo to read a speed against.
    public func bpm(on songTempo: SongTempo?) -> Int? {
        guard let songSpeed else { return metronomeBPM }
        return songTempo?.bpm(atSpeed: songSpeed)
    }
}

extension StepFacts {
    /// Whether it plays its session's song: the song, in any of its
    /// steps, or eyes closed.
    public var playsTheSessionsSong: Bool { step.kind.playsTheSessionsSong }

    /// What `rep` covered: what it said, a section kept without its
    /// section being a plain loop; for a rep that didn't say, the step's
    /// part, or the whole song.
    public func covered(_ rep: RepFacts) -> StretchCoverage {
        switch rep.coverage {
        case .song: .wholeSong
        case .section: rep.coveredSection.map(StretchCoverage.section) ?? .loop
        case .loop: .loop
        case .click: .clickAlone
        case nil: part.map(StretchCoverage.section) ?? .wholeSong
        }
    }

    /// Its reps in stretches played back to back over the same of the
    /// song, in order: a run over something else ends one, a plain loop
    /// over another passage too.
    public var stretches: [FactsStretch] {
        Stretches.split(
            reps, coverage: covered, isLoop: { $0 == .loop }, loop: \.loop
        )
        .map { FactsStretch(coverage: $0.coverage, loop: $0.loop, reps: $0.reps) }
    }

    /// Whether it passed: `inARow` clean warm reps in a row, the cold run
    /// aside.
    public func passed(inARow: Int) -> Bool {
        PracticeMethod.holds(reps.lazy.filter { !$0.isColdRun }.map(\.isClean), inARow: inARow)
    }
}

/// The method's held runs: each run of clean warm reps in a row, held at
/// its slowest rep, which one lucky rep would overstate.
public enum HeldRuns {
    /// The tempo each run of `inARow` clean warm reps of `reps`, in the
    /// order played, held: the slowest of its `tempo`s. Cold runs are
    /// left aside; a miss, or a clean rep with no tempo, starts the count
    /// again. None for an `inARow` under 1.
    public static func held<Tempo: Comparable>(
        of reps: [RepFacts], inARow: Int, tempo: (RepFacts) -> Tempo?
    ) -> [Tempo] {
        guard inARow > 0 else { return [] }
        var run: [Tempo] = []
        var held: [Tempo] = []
        for rep in reps where !rep.isColdRun {
            guard rep.isClean, let played = tempo(rep) else {
                run = []
                continue
            }
            run = Array((run + [played]).suffix(inARow))
            if run.count == inARow, let slowest = run.min() {
                held.append(slowest)
            }
        }
        return held
    }
}

/// A speed on a song's line, on a day: the whole song's, or a section's.
public struct LineSpeed: Equatable, Sendable {
    /// The section; nil for the whole song.
    public let section: SectionID?
    /// The day it counts for: its session's.
    public let day: DayNumber
    /// The speed, a share of full speed.
    public let speed: Double
}

extension SessionFacts {
    /// The steps that play its song: none for a session on no song.
    var songSteps: [StepFacts] {
        song == nil ? [] : steps.filter(\.playsTheSessionsSong)
    }

    /// Each speed it held for `inARow` clean warm reps in a row of the
    /// whole song or a section, on its day, stretch by stretch of the
    /// steps that play its song: a plain loop or the click alone holds
    /// none.
    public func heldSpeeds(inARow: Int) -> [LineSpeed] {
        songSteps.flatMap(\.stretches).flatMap { stretch -> [LineSpeed] in
            guard stretch.coverage.makesALine else { return [] }
            return HeldRuns.held(of: stretch.reps, inARow: inARow, tempo: \.speed).map {
                LineSpeed(section: stretch.coverage.section, day: day, speed: $0)
            }
        }
    }

    /// Each clean warm rep's speed over the whole song or a section, on
    /// its day, in the steps that play its song: the day's fastest, which
    /// the held line never shows as its own.
    public var cleanSpeeds: [LineSpeed] {
        songSteps.flatMap(\.stretches).flatMap { stretch -> [LineSpeed] in
            guard stretch.coverage.makesALine else { return [] }
            return stretch.reps.filter { $0.isClean && !$0.isColdRun }.compactMap { rep in
                rep.speed.map { LineSpeed(section: stretch.coverage.section, day: day, speed: $0) }
            }
        }
    }

    /// Each clean rep's speed over the whole song or a section, its cold
    /// run included, on its day, in the steps that play its song: the
    /// day's best, which momentum weighs.
    public var bestSpeeds: [LineSpeed] {
        songSteps.flatMap(\.stretches).flatMap { stretch -> [LineSpeed] in
            guard stretch.coverage.makesALine else { return [] }
            return stretch.reps.filter(\.isClean).compactMap { rep in
                rep.speed.map { LineSpeed(section: stretch.coverage.section, day: day, speed: $0) }
            }
        }
    }

    /// The speed its song was last played at in it: the last rep with a
    /// speed in the steps that play its song, in an eyes-closed step only
    /// when no other has one, as ``PracticeSession/songTempoBPM`` picks
    /// its tempo; nil with none.
    public var lastSpeed: Double? {
        let steps = songSteps
        return Self.lastSpeed(in: steps.filter { $0.step.kind != .eyesClosed })
            ?? Self.lastSpeed(in: steps)
    }

    /// The speed of the last rep of `steps` with one.
    private static func lastSpeed(in steps: [StepFacts]) -> Double? {
        steps.flatMap(\.reps).filter { $0.speed != nil }.max { $0.playedAt < $1.playedAt }?.speed
    }

    /// Its first cold run of the whole song with a speed, in the steps
    /// that play its song: its day's, past midnight too.
    public var wholeSongColdRun: RepFacts? {
        songSteps.lazy.flatMap { step in
            step.reps.lazy.filter {
                $0.isColdRun && step.covered($0) == .wholeSong && $0.speed != nil
            }
        }
        .first
    }

    /// Whether it played a cold run over the whole song, and over a
    /// section or a loop, in the steps that play its song; one to the
    /// click alone is neither.
    public var coldRunsOver: (wholeSong: Bool, aPart: Bool) {
        var over = (wholeSong: false, aPart: false)
        for step in songSteps {
            for rep in step.reps where rep.isColdRun {
                switch step.covered(rep) {
                case .wholeSong: over.wholeSong = true
                case .section, .loop: over.aPart = true
                case .clickAlone: continue
                }
            }
        }
        return over
    }
}

extension StretchCoverage {
    /// Whether it makes a line: the whole song, or a section; a plain
    /// loop or the click alone makes none.
    var makesALine: Bool { self == .wholeSong || section != nil }

    /// The section; nil for anything else.
    public var section: SectionID? {
        if case .section(let id) = self { id } else { nil }
    }
}

/// Splits reps into stretches played back to back over the same.
enum Stretches {
    /// Reps played back to back over the same `coverage`, and the loop
    /// the first was played over.
    struct Stretch<Rep, Coverage> {
        let coverage: Coverage
        let loop: RepLoop?
        var reps: [Rep]
    }

    /// `reps` in stretches over the same `coverage`, in order: a plain
    /// loop (`isLoop`) goes on only over the same passage, or where
    /// either rep kept no loop.
    static func split<Rep, Coverage: Equatable>(
        _ reps: [Rep], coverage: (Rep) -> Coverage, isLoop: (Coverage) -> Bool,
        loop: (Rep) -> RepLoop?
    ) -> [Stretch<Rep, Coverage>] {
        var stretches: [Stretch<Rep, Coverage>] = []
        for rep in reps {
            let covered = coverage(rep)
            if let last = stretches.last, last.coverage == covered,
                !isLoop(covered) || isSame(last.loop, loop(rep))
            {
                stretches[stretches.count - 1].reps.append(rep)
            } else {
                stretches.append(Stretch(coverage: covered, loop: loop(rep), reps: [rep]))
            }
        }
        return stretches
    }

    /// Whether a run over `later` goes on from one over `earlier`: the
    /// same passage, or either kept without its loop.
    private static func isSame(_ earlier: RepLoop?, _ later: RepLoop?) -> Bool {
        guard let earlier, let later else { return true }
        return earlier.isSame(as: later.seconds)
    }
}
