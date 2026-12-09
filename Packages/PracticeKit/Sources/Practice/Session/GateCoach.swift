/// A scale's gate, passed by the coach (docs/design.md, *Scale path*):
/// 5 clean in a row pass the part being played, the first not yet passed,
/// and the next part starts from nothing. A run counts only at its part's
/// tempo or faster, to the click; a miss or a slower run starts the count
/// again. The ear check grades itself.
public struct GateCoach: Equatable, Sendable {
    /// The parts, in order.
    public let gate: [GatePart]
    /// The parts passed so far.
    public private(set) var passed: Set<GatePart>
    /// Clean runs in a row on the part being played.
    public private(set) var streak = 0
    private let rules: PracticeRules

    /// The gate `gate` with `passed` already passed, following `rules`.
    public init(gate: [GatePart], passed: Set<GatePart>, rules: PracticeRules = PracticeRules()) {
        self.gate = gate
        self.passed = passed
        self.rules = rules
    }

    /// The part runs are played for: the first not yet passed that runs
    /// pass. Nil when only the ear check is left, or nothing.
    public var current: GatePart? { gate.first { $0 != .ear && !passed.contains($0) } }

    /// Clean runs in a row that pass a part.
    public var target: Int { rules.cleanToPass }

    /// Whether every part is passed.
    public var isPassed: Bool { Set(gate).isSubset(of: passed) }

    /// Records a run played at `tempoBPM` (nil with the click off), and
    /// returns the part it passed, if it passed one.
    @discardableResult
    public mutating func record(_ rep: Rep, tempoBPM: Int?) -> GatePart? {
        guard let part = current else { return nil }
        let fastEnough = part.passTempoBPM.map { (tempoBPM ?? 0) >= $0 } ?? true
        streak = rep == .clean && fastEnough ? streak + 1 : 0
        guard streak >= rules.cleanToPass else { return nil }
        passed.insert(part)
        streak = 0
        return part
    }
}

extension GateCoach {
    /// How far a part has counted, by what is left: "3 clean in a row, 2
    /// to go", or "5 clean in a row to go" at none yet, since "3 of 5
    /// clean" reads as three good runs out of five.
    public static func count(clean: Int, of target: Int) -> String {
        guard clean > 0 else { return "\(target) clean in a row to go" }
        return "\(clean) clean in a row, \(target - clean) to go"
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
