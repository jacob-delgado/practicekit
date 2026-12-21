import Foundation

/// A scale as the scale step weighs it (docs/design.md, *Guided step
/// views*): when it passed, when it was last seen, and each run of it
/// played from memory, a cold run.
public struct ScaleHistory: Equatable, Sendable {
    /// One run of a passed scale from memory, judged clean or missed.
    public struct ColdRun: Equatable, Sendable {
        /// When it was played.
        public let at: Date
        /// Whether it was clean.
        public let isClean: Bool

        /// A run played `at`, clean or not.
        public init(at: Date, isClean: Bool) {
            self.at = at
            self.isClean = isClean
        }
    }

    /// The scale, as ``ScaleStep/id``.
    public let scaleID: String
    /// When its gate was passed; nil while it isn't: not yet, or since it
    /// slipped.
    public let passedAt: Date?
    /// When it was last reviewed: played from memory, or before cold runs
    /// were kept, marked reviewed.
    public let reviewedAt: Date?
    /// Its cold runs, oldest first.
    public let coldRuns: [ColdRun]

    /// Each passed scale in `histories`, as ``ScaleStep/id``, with the day
    /// it passed: what the path shows passed, and what a how-to can name
    /// as a shape the person knows.
    public static func passedDays(in histories: [ScaleHistory]) -> [String: Date] {
        Dictionary(
            histories.compactMap { history in history.passedAt.map { (history.scaleID, $0) } },
            uniquingKeysWith: max)
    }

    /// `scaleID`'s history.
    public init(scaleID: String, passedAt: Date?, reviewedAt: Date?, coldRuns: [ColdRun]) {
        self.scaleID = scaleID
        self.passedAt = passedAt
        self.reviewedAt = reviewedAt
        self.coldRuns = coldRuns
    }

    /// How many of a scale's newest runs from memory its checks under
    /// `rules` weigh: the latest since it passed, and the misses in a row
    /// that slip it. No older run changes an answer, so a read of a
    /// scale's runs may stop there.
    public static func runsWeighed(rules: PracticeRules = PracticeRules()) -> Int {
        max(1, rules.missesToRelearn - 1)
    }

    /// Whether it slipped: missed from memory until it went back on the
    /// path, and not passed again since.
    public var hasSlipped: Bool { passedAt == nil && !coldRuns.isEmpty }

    /// When it was last seen, for the weekly turn: reviewed, or passed;
    /// nil while it isn't passed.
    var lastSeen: Date? { passedAt.map { reviewedAt ?? $0 } }

    /// Whether it is passed and its latest run from memory since was
    /// clean: passed again later, Progress's last stage. A run missed is
    /// kept as a review too, so a review alone says nothing of it.
    public var isPassedAgainLater: Bool {
        coldRunsSincePassing.last?.isClean == true
    }

    /// The cold runs since it last passed.
    private var coldRunsSincePassing: [ColdRun] {
        guard let passedAt else { return [] }
        return coldRuns.filter { $0.at >= passedAt }
    }

    /// Whether a miss now would make the rules' misses in a row since it
    /// passed, which put it back on the path.
    public func slipsWithAMiss(rules: PracticeRules = PracticeRules()) -> Bool {
        let before = rules.missesToRelearn - 1
        let last = coldRunsSincePassing.suffix(before)
        return last.count == before && last.allSatisfy { !$0.isClean }
    }

    /// The day its check has been due since, on `date`; nil when none is
    /// due. A miss is checked the rules' days later, until played. Else
    /// each check day after the pass is due until played or until the
    /// next one's day comes (the last's, for a day), so a check that
    /// can't be played on its day isn't lost, and checks never pile up.
    func checkDue(on date: Date, rules: PracticeRules, calendar: Calendar) -> Date? {
        guard let passedAt else { return nil }
        let today = calendar.startOfDay(for: date)
        let played = coldRunsSincePassing
        if let last = played.last, !last.isClean {
            let due = calendar.date(
                byAdding: .day, value: rules.daysToCheckAgainAfterMiss,
                to: calendar.startOfDay(for: last.at))
            return due.flatMap { $0 <= today ? $0 : nil }
        }
        let passedDay = calendar.startOfDay(for: passedAt)
        let days = rules.scaleCheckDays.sorted()
        for (index, offset) in days.enumerated() {
            let next = index + 1 < days.count ? days[index + 1] : offset + 1
            guard let opens = calendar.date(byAdding: .day, value: offset, to: passedDay),
                let closes = calendar.date(byAdding: .day, value: next, to: passedDay),
                opens <= today, today < closes
            else { continue }
            return played.contains { $0.at >= opens } ? nil : opens
        }
        return nil
    }

    /// Whether it is in the weekly turn on `date`: passed, its check days
    /// over, and its last cold run since passing clean, if it has one.
    public func isInWeeklyTurn(
        on date: Date, rules: PracticeRules = PracticeRules(), calendar: Calendar = .current
    ) -> Bool {
        guard let passedAt else { return false }
        if let last = coldRunsSincePassing.last, !last.isClean { return false }
        let lastCheck = rules.scaleCheckDays.max() ?? 0
        guard
            let turn = calendar.date(
                byAdding: .day, value: lastCheck + 1, to: calendar.startOfDay(for: passedAt))
        else { return false }
        return calendar.startOfDay(for: date) >= turn
    }
}

extension ScaleStep {
    /// The part of its gate a cold run plays, and a slip takes off to pass
    /// again: the first, one note per click at 80 BPM, in a mode's shape.
    public var reviewPart: GatePart { gate.first ?? .oneNotePerClick }
}

extension ScalePath {
    /// The passed scale the scale step opens with on `date`, played once
    /// from memory: of those whose check is due, the one due longest, the
    /// path's first on a tie. Nil when none is due.
    public static func check(
        _ histories: [ScaleHistory], on date: Date, rules: PracticeRules = PracticeRules(),
        path: [ScaleStep] = beginner, calendar: Calendar = .current
    ) -> ScaleStep? {
        let due = histories.ofScalesOffered.compactMap { history in
            history.checkDue(on: date, rules: rules, calendar: calendar).map { (history, $0) }
        }
        return
            due.min {
                ($0.1, rank($0.0.scaleID, on: path), $0.0.scaleID)
                    < ($1.1, rank($1.0.scaleID, on: path), $1.0.scaleID)
            }
            .flatMap { ScaleStep(id: $0.0.scaleID) }
    }

    /// The scale that slipped to learn again before any new one: the
    /// path's first, else the one off it first by name.
    static func relearn(_ histories: [ScaleHistory], path: [ScaleStep]) -> ScaleStep? {
        histories.ofScalesOffered.filter(\.hasSlipped)
            .min {
                (rank($0.scaleID, on: path), $0.scaleID) < (rank($1.scaleID, on: path), $1.scaleID)
            }
            .flatMap { ScaleStep(id: $0.scaleID) }
    }

    /// Where `scaleID` comes on `path`: its place, or after every scale on
    /// it.
    static func rank(_ scaleID: String, on path: [ScaleStep]) -> Int {
        path.firstIndex { $0.id == scaleID } ?? path.count
    }
}

extension [ScaleHistory] {
    /// The histories of scales still offered, leaving out an id an earlier
    /// version saved for a position it no longer has: picked first, it
    /// would name no scale and hold up the rest.
    var ofScalesOffered: [ScaleHistory] { filter { ScaleStep(id: $0.scaleID) != nil } }
}
