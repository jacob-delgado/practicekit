import Foundation
import PracticeVocabulary

/// Whether practice on an item is moving (docs/design.md, *Struggling
/// help*: no progress for 5 practice days means drop back and rebuild).
public enum PracticeProgress {
    /// Whether `reps` (clean or not, in order) passed: the method's
    /// ``PracticeMethod/cleanInARow`` clean in a row.
    public static func passed(_ reps: [Bool]) -> Bool {
        PracticeMethod.holds(reps)
    }

    /// Whether an item is stuck: its last `rules.stuckDays` practice days,
    /// oldest first in `passedByDay`, all went without a pass.
    public static func isStuck(passedByDay: [Bool], rules: PracticeRules = PracticeRules()) -> Bool
    {
        passedByDay.count >= rules.stuckDays && !passedByDay.suffix(rules.stuckDays).contains(true)
    }

    /// What an item's tempo says about it.
    public enum TempoVerdict: Equatable, Sendable {
        /// Its best clean tempo went up within `rules.stuckDays` days.
        case moving
        /// It hasn't for `rules.stuckDays` practice days or more: its best
        /// clean tempo is still `atBPM`, the whole song's or, by its id,
        /// a `section`'s.
        case notMoving(atBPM: Int, section: SectionID? = nil)
        /// No day has a tempo, so the pass rule decides instead.
        case unknown
    }

    /// An item's progress by its tempo (docs/design.md, *Today*: "a tempo
    /// has not improved for 5 practice days"). `bestByDay` is each practice
    /// day's best clean tempo, oldest first, nil on a day without one.
    public static func tempo(
        bestByDay: [Int?], rules: PracticeRules = PracticeRules()
    ) -> TempoVerdict {
        guard bestByDay.contains(where: { $0 != nil }) else { return .unknown }
        var best = Int.min
        var daysSince = 0
        for tempo in bestByDay {
            if let tempo, tempo > best {
                best = tempo
                daysSince = 0
            } else {
                daysSince += 1
            }
        }
        return daysSince >= rules.stuckDays ? .notMoving(atBPM: best) : .moving
    }

    /// A song's progress by tempo: the whole song's, each practice day's
    /// best clean run of it, oldest first, nil on a day without one; and
    /// each section's, played on its own, day for day. Either getting
    /// faster is the song moving, as working a section alone is how the
    /// method climbs back to the whole. Not moving, it is stuck at the
    /// whole song's best tempo, or with none, the slowest section's, by
    /// its id: the hardest part, and the same one every time.
    public static func tempo(
        wholeSongByDay: [Int?], sectionsByDay: [SectionID: [Int?]],
        rules: PracticeRules = PracticeRules()
    ) -> TempoVerdict {
        let song = tempo(bestByDay: wholeSongByDay, rules: rules)
        let sections = sectionsByDay.mapValues { tempo(bestByDay: $0, rules: rules) }
        if song == .moving || sections.values.contains(.moving) { return .moving }
        if song != .unknown { return song }
        let stuck = sections.compactMap { id, verdict -> (id: SectionID, bpm: Int)? in
            if case .notMoving(let bpm, _) = verdict { (id, bpm) } else { nil }
        }
        guard let hardest = stuck.min(by: { ($0.bpm, $0.id.text) < ($1.bpm, $1.id.text) }) else {
            return .unknown
        }
        return .notMoving(atBPM: hardest.bpm, section: hardest.id)
    }

    /// One rep, as goals measure it.
    public struct Rep: Sendable {
        /// Whether it was clean.
        public let isClean: Bool
        /// Whether it was the step's first try, before warming up.
        public let isColdRun: Bool
        /// The tempo it was played at: a share of its song's full speed,
        /// or the metronome's.
        public let tempo: RepTempo
        /// The tempo of the song it played, as it stands now, which its
        /// speed reads against; nil for a rep on no song.
        public let songTempo: SongTempo?

        /// A rep, clean or not, cold or not, at `tempo`, on a song at
        /// `songTempo` when it played one.
        public init(isClean: Bool, isColdRun: Bool, tempo: RepTempo, songTempo: SongTempo?) {
            self.isClean = isClean
            self.isColdRun = isColdRun
            self.tempo = tempo
            self.songTempo = songTempo
        }

        /// The tempo it reads as, in BPM (``SongTempo/bpm(atSpeed:)``);
        /// nil when not measured, or on a song with no tempo yet.
        public var tempoBPM: Int? {
            switch tempo {
            case .song(let speed): songTempo?.bpm(atSpeed: speed)
            case .metronome(let bpm): bpm
            case .unmeasured: nil
            }
        }
    }

    /// What a goal with a number aims at, on the item it measures.
    public enum Target: Sendable {
        /// The method's clean runs in a row on `item`, at `tempo` or
        /// faster as the person reads both.
        case tempo(TempoTarget, on: PracticeItem)
        /// `count` clean reps in a row on `item`, after the cold run.
        case streak(count: Int, on: PracticeItem)
        /// `minutes` practiced.
        case minutes(Int)
    }

    /// Reps played back to back in one step on the item it worked on, in
    /// the order played: a run in a row is one of these.
    public struct ItemReps: Sendable {
        /// What the step worked on; nil for a step on no one item.
        public let item: PracticeItem?
        /// Its reps, in the order played.
        public let reps: [Rep]

        /// `reps` on `item`.
        public init(item: PracticeItem?, reps: [Rep]) {
            self.item = item
            self.reps = reps
        }
    }

    /// A day's practice, as its goals measure it (docs/design.md, *Today*:
    /// tempo, clean streak, time goals). A tempo or a streak counts only
    /// its item's reps, back to back as the coach and Progress count them.
    public struct DayTotals: Sendable {
        /// Minutes practiced.
        public let minutes: Int
        private let stretchesByItem: [PracticeItem: [[Rep]]]

        /// The totals of `stretches`, in the order played, and `minutes`.
        public init(steps stretches: [ItemReps], minutes: Int) {
            stretchesByItem = stretches.reduce(into: [:]) { byItem, stretch in
                if let item = stretch.item { byItem[item, default: []].append(stretch.reps) }
            }
            self.minutes = minutes
        }

        /// The most clean reps in a row on `item` reaching `tempo`
        /// (``TempoTarget/isReached(by:on:)``), or at any tempo when nil,
        /// in any one stretch; cold runs are left out.
        public func longestCleanRun(
            on item: PracticeItem, reaching tempo: TempoTarget? = nil
        )
            -> Int
        {
            stretchesByItem[item, default: []].map { reps in
                var run = 0
                var longest = 0
                for rep in reps where !rep.isColdRun {
                    let fastEnough =
                        tempo.map { $0.isReached(by: rep.tempo, on: rep.songTempo) } ?? true
                    run = rep.isClean && fastEnough ? run + 1 : 0
                    longest = max(longest, run)
                }
                return longest
            }.max() ?? 0
        }

        /// Whether the day reached `target`: minutes of any practice; or,
        /// on its item, `cleanToPass` clean in a row at its tempo or
        /// faster, or its count of clean in a row.
        public func isMet(_ target: Target, cleanToPass: Int) -> Bool {
            switch target {
            case .minutes(let target): minutes >= target
            case .tempo(let tempo, let item):
                longestCleanRun(on: item, reaching: tempo) >= cleanToPass
            case .streak(let count, let item): longestCleanRun(on: item) >= count
            }
        }
    }
}

extension PracticeProgress {
    /// Where a pass at a tempo leaves an item on the method's ladder
    /// (docs/design.md, *The method*): a step up once it has passed on
    /// enough separate days, until full speed.
    public struct TempoLadder: Equatable, Sendable {
        /// What to play next time.
        public enum Next: Equatable, Sendable {
            /// The same tempo, to pass it on another day.
            case again
            /// A step up, to `toBPM`.
            case up(toBPM: Int)
            /// Back up to `toBPM`, where it was held on the last earlier
            /// day, faster than a step up from today's pass: a day that
            /// started lower doesn't take the ladder back down.
            case backTo(bpm: Int)
            /// Full speed again: the top of the ladder.
            case fullSpeed

            /// Whether it steps up from today's pass.
            var isUp: Bool { if case .up = self { true } else { false } }
        }

        /// The best tempo an item held on a day before today.
        public struct Day: Equatable, Sendable {
            /// The day, at any time in it.
            public let day: Date
            /// The tempo held, in BPM.
            public let bpm: Int

            /// `bpm` held on `day`.
            public init(day: Date, bpm: Int) {
                self.day = day
                self.bpm = bpm
            }
        }

        /// The tempo passed at, in BPM: the slowest of the clean run that
        /// passed.
        public let passedBPM: Int
        /// How many clean in a row pass.
        private let inARow: Int
        /// The song's own tempo, when known: the top of the ladder.
        public let fullSpeedBPM: Int?
        /// What to play next time.
        public let next: Next
        /// The tempo a step up from the pass, never past full speed.
        private let stepUpBPM: Int
        /// Days still to pass at this tempo before it steps up.
        private let daysStillToPass: Int
        /// The earlier days whose passes step the tempo up, as said after
        /// the tempo: "on Monday", "yesterday and on Saturday"; nil when
        /// none did.
        private let earlierPasses: String?

        /// Where a pass at `passedBPM` today leaves an item whose best tempo
        /// on each earlier day is `earlierDays`, on a song of
        /// `fullSpeedBPM`: up a step once it has passed at that tempo or
        /// faster on the rules' days, never past full speed; back to where
        /// it was left off, the latest earlier day in the recent days
        /// (``heldLately(_:today:calendar:)``), when that is past the step
        /// up. The step is
        /// ``PracticeRules/tempoUp(forFullSpeed:)``, a share of the song's.
        /// The earlier days are named as `calendar` (its time zone and
        /// locale) reads them from `today`.
        public init(
            passedBPM: Int, earlierDays: [Day], fullSpeedBPM: Int?, today: Date,
            calendar: Calendar = .current, rules: PracticeRules = PracticeRules()
        ) {
            self.passedBPM = passedBPM
            self.fullSpeedBPM = fullSpeedBPM
            inARow = PracticeMethod.cleanInARow
            let leftOff = PracticeProgress.heldLately(
                earlierDays.map { ($0.day, $0.bpm) }, today: today, calendar: calendar)
            let passes = earlierDays.filter { $0.bpm >= passedBPM }.map(\.day).sorted()
            let days = passes.count + 1
            let top = fullSpeedBPM ?? .max
            stepUpBPM = min(passedBPM + rules.tempoUp(forFullSpeed: fullSpeedBPM), top)
            daysStillToPass = max(rules.daysToTempoUp - days, 0)
            let stepsUp = passedBPM < top && daysStillToPass == 0
            next =
                if passedBPM >= top {
                    .fullSpeed
                } else if let leftOff, leftOff > stepUpBPM {
                    .backTo(bpm: min(leftOff, top))
                } else if stepsUp {
                    .up(toBPM: stepUpBPM)
                } else {
                    .again
                }
            let named = next.isUp ? passes.suffix(rules.daysToTempoUp - 1) : []
            let locale = calendar.locale ?? .current
            earlierPasses =
                named.isEmpty
                ? nil
                : named.map { Self.name(of: $0, from: today, calendar: calendar) }
                    .formatted(.list(type: .and).locale(locale))
        }

        /// What the pass says of today, and what passing again would do:
        /// "That wasn't luck: 5 in a row at 80 BPM. Pass 80 on another day
        /// and it goes up." A day's pass could be a good day, so it claims
        /// no more.
        public var meaning: String {
            let notLuck = "That wasn't luck: \(inARow) in a row at"
            switch next {
            case .fullSpeed: return "\(notLuck) full speed."
            case .up, .backTo: return "\(notLuck) \(Self.bpm(passedBPM))."
            case .again:
                let when = daysStillToPass == 1 ? "another day" : "\(daysStillToPass) more days"
                return
                    "\(notLuck) \(Self.bpm(passedBPM)). Pass \(passedBPM) on \(when) and it goes up."
            }
        }

        /// The tempo to play next time, and why it steps up: "You also
        /// passed 80 on Monday, so next time: 85 BPM."
        public var nextTime: String {
            switch next {
            case .again: return "Next time: \(Self.bpm(passedBPM)) again."
            case .fullSpeed: return "Next time: \(Self.fullSpeed(fullSpeedBPM ?? passedBPM)) again."
            case .up(let bpm):
                let tempo = bpm == fullSpeedBPM ? Self.fullSpeed(bpm) : Self.bpm(bpm)
                guard let earlierPasses else { return "Next time: \(tempo)." }
                return "You also passed \(passedBPM) \(earlierPasses), so next time: \(tempo)."
            case .backTo(let bpm):
                let tempo = bpm == fullSpeedBPM ? Self.fullSpeed(bpm) : Self.bpm(bpm)
                return "Next time: back to \(tempo), where you left off."
            }
        }

        /// What to do with the rest of the step once it has passed: reach
        /// a step past it, then leave the hands with a clean run at the
        /// tempo passed.
        public var restOfStep: String { restOfStep(steppingOut: nil) }

        /// ``restOfStep``, for a part that lies in other sections: its
        /// clean run, last, is `wayOut`, the way back out through them
        /// ("all of Chorus"), as a teacher steps a student back out of a
        /// spot: "…, then play all of Chorus once at 80." Nil keeps the
        /// part's own clean run.
        public func restOfStep(steppingOut wayOut: String?) -> String {
            let last = wayOut.map { "play \($0) once" } ?? "end with one clean"
            let reach: Int
            switch next {
            case .fullSpeed: return "Loop the hardest bars, then \(last) at full speed."
            case .backTo(let bpm): reach = bpm
            case .again, .up: reach = stepUpBPM
            }
            return
                "Try a few at \(reach) (misses are fine), loop the hardest bars, then \(last) at \(passedBPM)."
        }

        /// "80 BPM", never broken across lines.
        private static func bpm(_ bpm: Int) -> String { "\(bpm)\u{A0}BPM" }

        /// "full speed (92 BPM)".
        private static func fullSpeed(_ bpm: Int) -> String { "full speed (\(Self.bpm(bpm)))" }

        /// `day` as said after a tempo from `today`: "yesterday", "on
        /// Monday" within the week, or "on December 2".
        private static func name(of day: Date, from today: Date, calendar: Calendar) -> String {
            let daysAgo =
                calendar.dateComponents(
                    [.day], from: calendar.startOfDay(for: day), to: calendar.startOfDay(for: today)
                ).day ?? 0
            let style = Date.FormatStyle(
                locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone
            )
            return switch daysAgo {
            case 1: "yesterday"
            case 2...6: "on \(day.formatted(style.weekday(.wide)))"
            default: "on \(day.formatted(style.month(.wide).day()))"
            }
        }
    }
}
