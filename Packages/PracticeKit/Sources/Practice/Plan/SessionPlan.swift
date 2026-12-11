import Foundation

/// What a step of a guided session is for.
public enum StepKind: String, CaseIterable, Sendable, Codable {
    /// Tune the guitar.
    case tune
    /// Listen to the part before playing it.
    case hearIt
    /// Finger warm-up from the weekly rotation.
    case warmUp
    /// The current scale on the scale path.
    case scale
    /// The song or part being learned.
    case song
    /// One-minute chord changes.
    case chordChanges
    /// Something learned before, played again.
    case review
    /// The item played with eyes closed.
    case eyesClosed
    /// Off the guitar.
    case rest
    /// A short session's single item: five clean in a row.
    case oneItem
}

/// One step of a plan and the minutes it is given.
public struct PlannedStep: Hashable, Sendable, Identifiable {
    /// Its identity, kept as the plan is edited.
    public let id: UUID
    /// What the step is.
    public let step: PracticeStep
    /// Its planned length in whole minutes.
    public internal(set) var minutes: Int

    /// `step` for `minutes`.
    public init(_ step: PracticeStep, minutes: Int, id: UUID = UUID()) {
        self.id = id
        self.step = step
        self.minutes = minutes
    }

    /// The kind of step.
    public var kind: StepKind { step.kind }
}

/// Suggests a session's steps from what the person chose and how long they
/// have (docs/design.md, *Plan templates by length*). The plan is built
/// from exactly what was chosen, with the method's own steps around it:
/// tuning; and with a song, hearing it first, a review and eyes closed.
/// Long sessions are split evenly by breaks into stretches of at most
/// ``PracticeRules/longestStretchMinutes``. The plan is an
/// intention: going over or under is fine and both are recorded.
public enum SessionPlan {
    /// Why no plan could be suggested.
    public enum Failure: Error, Equatable {
        /// Nothing was chosen to work on.
        case nothingChosen
        /// The session is shorter than any plan.
        case tooShort(minimum: Int)
    }

    /// The shortest session: five minutes, still a practice day.
    public static let shortest = 5
    /// Past this many minutes the method advises a long break instead (60
    /// to 90 minutes of practice, then at least 90 off).
    public static let longest = 90
    /// The least time off the guitar between a long day's two sittings.
    public static let sittingGapMinutes = 90
    /// A day past ``longest`` planned as one sitting takes one break this
    /// long, nearest an hour in: by then focus and hands tire and mistakes
    /// creep in, and a real break lets the first hour sink in.
    public static let longBreakMinutes = 20

    /// Whether `plan` takes the long break, as a day past ``longest`` in
    /// one sitting does when breaks are on.
    public static func hasLongBreak(_ plan: [PlannedStep]) -> Bool {
        plan.contains { $0.step == .rest && $0.minutes >= longBreakMinutes }
    }

    /// A length standing alone, as a heading names it: whole hours as
    /// hours ("2-hour"), else minutes ("90-minute"). Set against a whole,
    /// a length stays in minutes, one unit in a line that compares.
    public static func lengthName(minutes: Int) -> String {
        guard minutes >= 60, minutes.isMultiple(of: 60) else { return "\(minutes)-minute" }
        return "\(minutes / 60)-hour"
    }

    /// The minutes of practice in each sitting of `minutes`: all of them up
    /// to ``longest``; past it two sittings, the longer first, with the long
    /// break the method advises between them.
    public static func sittings(of minutes: Int) -> [Int] {
        guard minutes > longest else { return [minutes] }
        return [minutes - minutes / 2, minutes / 2]
    }

    /// Whether the song worked on was already played today, in an earlier
    /// sitting: then it's in the ear, and the plan doesn't open by hearing
    /// it.
    public enum SongToday: Equatable, Sendable {
        /// Not yet today: the plan opens by hearing it.
        case notYetPlayed
        /// In an earlier sitting today.
        case playedEarlier
    }

    /// Whether the guitar was tuned lately with the tuner the app opens
    /// on: then it's in tune already, and the plan doesn't open by tuning
    /// it.
    public enum Tuning: Equatable, Sendable {
        /// Not tuned within the hour: the plan opens by tuning.
        case due
        /// With the tuner the app opened on, within the hour.
        case tunedWithinTheHour

        /// How long a guitar tuned at launch counts as in tune: strings
        /// drift as they warm and are played.
        private static let lastsSeconds: TimeInterval = 60 * 60

        /// As of `now`: tuned when the launch tuner was last finished,
        /// `launchTunedAt`, within the hour; not, later, or never.
        public init(launchTunedAt: Date?, now: Date) {
            let since = launchTunedAt.map { now.timeIntervalSince($0) }
            self =
                since.map { (0...Self.lastsSeconds).contains($0) } == true
                ? .tunedWithinTheHour : .due
        }

        /// The last moment a guitar tuned at `tunedAt` counts as tuned:
        /// past it, tuning is due again.
        public static func lapses(afterTuningAt tunedAt: Date) -> Date {
            tunedAt.addingTimeInterval(lastsSeconds)
        }
    }

    /// The steps for `minutes` of practice on `focus`, its song played
    /// earlier today or not, and the guitar tuned at launch or not. The
    /// review steps take `reviewLengths` in turn, as they take the plan's
    /// review targets (``PlanTargets/reviewTargets(of:)``), and each is
    /// given its length's minutes where its stretch can spare them
    /// (``fitting(_:reviewLength:)``).
    public static func suggest(
        minutes: Int, focus: PracticeFocus, rules: PracticeRules = PracticeRules(),
        songToday: SongToday = .notYetPlayed, tuning: Tuning = .due,
        reviewLengths: [RunThroughLength?] = []
    ) throws(Failure) -> [PlannedStep] {
        guard focus.isChosen else { throw .nothingChosen }
        guard minutes >= shortest else { throw .tooShort(minimum: shortest) }
        let stretch = rules.longestStretchMinutes
        guard minutes > rules.longSessionMinutes, rules.takesBreaks, stretch > 0 else {
            let place = Stretch(index: 0, of: 1)
            let planned = steps(of: focus, songToday, tuning, for: minutes, in: place)
            return fitting(
                allocate(planned, minutes), reviewLength: reviewLengths.first.flatMap { $0 })
        }
        let longBreak =
            minutes > longest ? max(longBreakMinutes, rules.breakMinutes) : rules.breakMinutes
        // The long break's extra minutes are rest, not practice to split.
        let extra = longBreak - rules.breakMinutes
        let breaks = max(1, Int((Double(minutes - extra) / Double(stretch)).rounded(.up)) - 1)
        let practice = minutes - breaks * rules.breakMinutes - extra
        let stretches = breaks + 1
        let lengths = (0..<stretches).map {
            practice / stretches + ($0 < practice % stretches ? 1 : 0)
        }
        let longAfter = breakNearestTheHour(after: lengths, breakMinutes: rules.breakMinutes)
        var plan: [PlannedStep] = []
        var reviews = 0
        for (index, length) in lengths.enumerated() {
            let place = Stretch(index: index, of: stretches)
            let planned = steps(of: focus, songToday, tuning, for: length, in: place)
            var reviewLength: RunThroughLength?
            if planned.contains(.review), !reviewLengths.isEmpty {
                reviewLength = reviewLengths[reviews % reviewLengths.count]
                reviews += 1
            }
            plan += fitting(allocate(planned, length), reviewLength: reviewLength)
            if !place.isLast {
                plan.append(
                    PlannedStep(
                        .rest, minutes: index == longAfter ? longBreak : rules.breakMinutes))
            }
        }
        return plan
    }

    /// The stretch of `lengths` whose break comes nearest an hour in, the
    /// breaks before it `breakMinutes` long.
    private static func breakNearestTheHour(after lengths: [Int], breakMinutes: Int) -> Int {
        let hour = 60
        var elapsed = 0
        var nearest = (index: 0, distance: Int.max)
        for (index, length) in lengths.dropLast().enumerated() {
            elapsed += length
            if abs(elapsed - hour) < nearest.distance {
                nearest = (index, abs(elapsed - hour))
            }
            elapsed += breakMinutes
        }
        return nearest.index
    }

    /// What "Add a Step" offers for `focus`: the method's steps, the drills
    /// as chosen, and with a song its steps; its cold run alone with its
    /// own changes chosen, as a plan then has it.
    public static func steps(for focus: PracticeFocus) -> [PracticeStep] {
        // A scale or chord changes already chosen is offered as chosen, so a
        // plan never mixes the path's scale with the one chosen.
        let scale = focus.drill(.scale) ?? .scale(.nextOnPath)
        var offered: [PracticeStep] = [.tune, .drill(.warmUp), .drill(scale)]
        if let song = focus.song {
            offered.append(.hearIt(song))
            if focus.drill(.changes) == .changes(.fromSong) { offered.append(.coldRun(song)) }
            offered.append(.song(song))
        }
        if let changes = focus.drill(.changes) {
            offered.append(.drill(changes))
        } else if focus.song != nil {
            offered.append(.drill(.changes(.fromSong)))
        }
        if let song = focus.song {
            offered += [.review, .eyesClosed(song)]
        }
        return offered + [.rest]
    }

    // MARK: - Building

    /// How long a stretch is, for its weights.
    private enum Length {
        /// 5 minutes or less: the chosen items only.
        case short
        /// 6 to 10 minutes.
        case brief
        /// More: the full method.
        case full

        init(_ minutes: Int) {
            self = minutes <= 5 ? .short : minutes <= 10 ? .brief : .full
        }
    }

    /// Where a stretch falls in the session.
    private struct Stretch {
        let index: Int
        let count: Int

        init(index: Int, of count: Int) {
            self.index = index
            self.count = count
        }

        var isFirst: Bool { index == 0 }
        var isLast: Bool { index == count - 1 }
        var isMiddle: Bool { !isFirst && !isLast }
    }

    /// One stretch's steps, in the method's order. Tuning and hearing the
    /// song open only the first stretch, tuning only when it is due (the
    /// guitar not tuned within the hour), hearing it only when it wasn't
    /// played earlier today; eyes closed closes only the last. The chosen items
    /// come in each (the warm-up only first, unless it is all that was
    /// chosen), except that with a song a middle stretch gives the scale
    /// and chord changes' time to the song and a review, so the drills
    /// aren't repeated stretch after stretch. The review comes in the
    /// middle stretches, or with none, in the last.
    private static func steps(
        of focus: PracticeFocus, _ songToday: SongToday, _ tuning: Tuning,
        for minutes: Int, in place: Stretch
    )
        -> [PracticeStep]
    {
        let length = Length(minutes)
        let song = focus.song
        let onlyWarmUp = song == nil && focus.drills == [.warmUp]
        let reviews =
            song != nil && length == .full && (place.isMiddle || place.count < 3 && place.isLast)
        var steps: [PracticeStep] = []
        if length != .short, place.isFirst, tuning == .due { steps.append(.tune) }
        if let song, length != .short, place.isFirst, songToday == .notYetPlayed {
            steps.append(.hearIt(song))
        }
        if let warmUp = focus.drill(.warmUp), place.isFirst || onlyWarmUp {
            steps.append(.drill(warmUp))
        }
        steps += drillsAndSong(of: focus, in: place, songToday)
        if reviews { steps.append(.review) }
        if let song, length != .short, place.isLast { steps.append(.eyesClosed(song)) }
        return steps
    }

    /// The scale, the chord changes and the song in `place`: a middle
    /// stretch of a song's day leaves the drills out, and the last of
    /// several gives the scale and the song other jobs: the scale from
    /// memory, then as phrases, and the song put back together, played
    /// through whole after the day's work on it and its parts. A middle
    /// stretch works on the part missed most today, unless the day is on
    /// a part the person chose. The chord
    /// changes come before the song, so it plays changes already drilled. But
    /// drilling the song's own changes would warm up its cold run, due in
    /// the first stretch unless the song was played earlier today, so then
    /// the song's step is split around them: its cold run alone, the
    /// changes, then its reps. Two chords chosen aren't the song's
    /// material, and come before it.
    private static func drillsAndSong(
        of focus: PracticeFocus, in place: Stretch, _ songToday: SongToday
    ) -> [PracticeStep] {
        let song = focus.song
        let drills =
            song == nil || !place.isMiddle
            ? [focus.drill(.scale), focus.drill(.changes)].compactMap { $0 } : []
        guard let song else { return drills.map(PracticeStep.drill) }
        let closes = place.isLast && !place.isFirst
        var steps = drills.map { drill -> PracticeStep in
            guard closes, case .scale(let choice) = drill else { return .drill(drill) }
            return .scaleFromMemory(choice)
        }
        if place.isFirst, songToday == .notYetPlayed,
            let changes = drills.firstIndex(of: .changes(.fromSong))
        {
            steps.insert(.coldRun(song), at: changes)
        }
        if closes { return steps + [.putBackTogether(path: song.path)] }
        if place.isMiddle, case .whole = song { return steps + [.partMissedMost(song)] }
        return steps + [.song(song)]
    }

    /// `steps` given `minutes`: each at least one, the rest by weight,
    /// rounded so they add up exactly (largest remainder, ties to the more
    /// important step). With more steps than minutes, the method's own
    /// steps go first; a chosen item, and a song's cold run alone, never
    /// do. That cold run shares its song's minutes: a third, rounded, at
    /// least one, the rest to the song's reps; every other step's are as
    /// they would be without it.
    private static func allocate(_ planned: [PracticeStep], _ minutes: Int) -> [PlannedStep] {
        var steps = planned
        for kind in [StepKind.hearIt, .eyesClosed, .review, .tune] where steps.count > minutes {
            steps.removeAll { $0.kind == kind }
        }
        guard let coldRun = steps.firstIndex(where: \.isColdRun) else {
            return share(minutes, among: steps)
        }
        var shared = share(minutes, among: steps.filter { !$0.isColdRun })
        // The song outweighs every other step, and the cold run's place
        // leaves a spare minute for it to win, so its step has two or more.
        guard let song = shared.firstIndex(where: { $0.kind == .song }), shared[song].minutes > 1
        else { return shared }
        let coldRunMinutes = (shared[song].minutes + 1) / 3
        shared[song].minutes -= coldRunMinutes
        shared.insert(PlannedStep(steps[coldRun], minutes: coldRunMinutes), at: coldRun)
        return shared
    }

    /// A stretch's `steps` with its review given `reviewLength`'s
    /// minutes, the extra taken from the song's reps beside it, which keep
    /// at least half theirs: the day's work on the song stays the day's
    /// work. A review that can't have them all keeps its own, and plays
    /// one part of its song instead.
    private static func fitting(
        _ steps: [PlannedStep], reviewLength: RunThroughLength?
    ) -> [PlannedStep] {
        guard let reviewLength,
            let review = steps.firstIndex(where: { $0.kind == .review }),
            let song = steps.firstIndex(where: { $0.kind == .song && !$0.step.isColdRun })
        else { return steps }
        let short = reviewLength.minutes - steps[review].minutes
        let songKeeps = (steps[song].minutes + 1) / 2
        guard short > 0, steps[song].minutes - short >= songKeeps else { return steps }
        var fitted = steps
        fitted[song].minutes -= short
        fitted[review].minutes += short
        return fitted
    }

    /// `steps` given `minutes`, as ``allocate(_:_:)`` says, all of them
    /// kept.
    private static func share(_ minutes: Int, among steps: [PracticeStep]) -> [PlannedStep] {
        let length = Length(minutes)
        let weights = steps.map { weight(of: $0.kind, length) }
        let total = weights.reduce(0, +)
        let spare = max(0, minutes - steps.count)
        let exact = weights.map { total > 0 ? Double(spare) * $0 / total : 0 }
        var whole = exact.map { Int($0.rounded(.down)) }
        let order = steps.indices.sorted { left, right in
            let leftRest = exact[left] - Double(whole[left])
            let rightRest = exact[right] - Double(whole[right])
            if leftRest != rightRest { return leftRest > rightRest }
            return priority(steps[left].kind) < priority(steps[right].kind)
        }
        for index in order.prefix(spare - whole.reduce(0, +)) { whole[index] += 1 }
        return zip(steps, whole).map { PlannedStep($0, minutes: $1 + 1) }
    }

    /// Each step's share of the spare minutes by the stretch's length;
    /// a step not listed has 1.
    private static let weights: [Length: [StepKind: Double]] = [
        .short: [.song: 3, .scale: 2, .chordChanges: 2],
        .brief: [.song: 5, .scale: 3, .chordChanges: 3, .warmUp: 2],
        .full: [
            .song: 6, .chordChanges: 4, .review: 4, .warmUp: 3, .scale: 3, .tune: 2,
            .eyesClosed: 2,
        ],
    ]

    private static func weight(of kind: StepKind, _ length: Length) -> Double {
        weights[length]?[kind] ?? 1
    }

    /// Which step a spare minute goes to first.
    private static func priority(_ kind: StepKind) -> Int {
        [
            StepKind.song, .scale, .chordChanges, .warmUp, .review, .eyesClosed, .hearIt, .tune,
            .rest,
        ]
        .firstIndex(of: kind) ?? 99
    }
}
