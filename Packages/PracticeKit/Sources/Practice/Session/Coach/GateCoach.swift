import PracticeVocabulary

/// A scale's gate, passed by the coach (docs/design.md, *Scale path*):
/// 5 clean in a row pass the part being played, the first not yet passed,
/// and the next part starts from nothing. A run counts only at its part's
/// tempo or faster, to the click; a slower clean run keeps the count where
/// it is, so starting slower costs nothing, and a miss starts it again.
/// The ear check grades itself.
public struct GateCoach: Equatable, Sendable {
    /// The parts, in order.
    public let gate: [GatePart]
    /// The parts passed so far.
    public private(set) var passed: Set<GatePart>
    /// Clean runs in a row on the part being played.
    public private(set) var streak = 0

    /// The gate `gate` with `passed` already passed.
    public init(gate: [GatePart], passed: Set<GatePart>) {
        self.gate = gate
        self.passed = passed
    }

    /// The part runs are played for: the first not yet passed that runs
    /// pass. Nil when only the ear check is left, or nothing.
    public var current: GatePart? { gate.first { $0 != .ear && !passed.contains($0) } }

    /// Clean runs in a row that pass a part.
    public var target: Int { PracticeMethod.cleanInARow }

    /// Whether every part is passed.
    public var isPassed: Bool { Set(gate).isSubset(of: passed) }

    /// What one run did to the count.
    public enum Counted: Equatable, Sendable {
        /// Clean at the part's tempo or faster: one more in a row.
        case counted
        /// The clean run in a row that passed this part.
        case passed(GatePart)
        /// Clean, but slower than the part's tempo, the BPM it was under
        /// (or with the click off): the count stands as it was.
        case held(underBPM: Int)
        /// A miss: the count starts again.
        case startedAgain
    }

    /// Records a run played at `tempoBPM` (nil with the click off), and
    /// says what it did to the count; nil when no part is played for.
    @discardableResult
    public mutating func record(_ rep: Rep, tempoBPM: Int?) -> Counted? {
        guard let part = current else { return nil }
        guard rep == .clean else {
            streak = 0
            return .startedAgain
        }
        if let slowest = part.passTempoBPM, (tempoBPM ?? 0) < slowest {
            return .held(underBPM: slowest)
        }
        streak += 1
        guard streak >= PracticeMethod.cleanInARow else { return .counted }
        passed.insert(part)
        streak = 0
        return .passed(part)
    }
}

extension GateCoach {
    /// How far a part, or a step, has counted, by what is left: "3 clean
    /// in a row, 2 to go", or "5 clean in a row to go" at none yet, since
    /// "3 of 5 clean" reads as three good runs out of five; at the target
    /// or past it, "5 clean in a row".
    public static func count(clean: Int, of target: Int) -> String {
        guard clean > 0 else { return "\(target) clean in a row to go" }
        guard clean < target else { return "\(clean) clean in a row" }
        return "\(clean) clean in a row, \(target - clean) to go"
    }

    /// Why a clean run held the count rather than adding to it: played at
    /// `bpm` (nil with the click off), under the part's `slowestBPM`, with
    /// `standing` in a row kept.
    public static func held(atBPM bpm: Int?, underBPM slowestBPM: Int, standing: Int) -> String {
        let why =
            bpm.map { "Clean at \($0) BPM: under \(slowestBPM), so it doesn't count." }
            ?? "Clean with the click off: only runs to the click at \(slowestBPM) BPM or faster count."
        switch standing {
        case 0: return why
        case 1: return "\(why) Your 1 in a row stands."
        default: return "\(why) Your \(standing) in a row stand."
        }
    }
}

extension GateCoach {
    /// What VoiceOver hears as a run played at `bpm` (nil with the click
    /// off) is marked, by what it did to the count (`counted`), as the
    /// scale's page shows the count after it: "Clean: 3 clean in a row, 2
    /// to go.", "Miss: 5 clean in a row to go.", the part passed, or why
    /// a slower clean run held the count (``held(atBPM:underBPM:standing:)``).
    public func markSaid(_ counted: Counted, atBPM bpm: Int?) -> String {
        switch counted {
        case .counted: "Clean: \(Self.count(clean: streak, of: target))."
        case .passed: "Clean. Passed: \(target) clean in a row."
        case .held(let slowestBPM): Self.held(atBPM: bpm, underBPM: slowestBPM, standing: streak)
        case .startedAgain: "Miss: \(Self.count(clean: 0, of: target))."
        }
    }
}

extension GatePart {
    /// The slowest click a clean run of this part counts at; nil when any
    /// tempo does. A mode's shape is played at 80 and at 60, so 60.
    public var passTempoBPM: Int? {
        switch self {
        case .oneNotePerClick: 80
        case .twoNotesPerClick, .shape: 60
        case .eyesClosed, .sound, .ear: nil
        }
    }
}
